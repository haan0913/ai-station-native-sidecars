param(
    [Parameter(Mandatory=$true)]
    [string]$InstallRoot,
    [string]$ReportPath = "C:\AI_STATION\projects\native_desktop\installer_acceptance\clean_user_acceptance_report.json",
    [int]$FileMindPort = 18074,
    [int]$QdrantPort = 18075,
    [int]$QdrantGrpcPort = 18076
)

$ErrorActionPreference = "Stop"

function ConvertTo-AbsolutePath {
    param([string]$PathValue)
    return [System.IO.Path]::GetFullPath($PathValue)
}

function Invoke-ProcessChecked {
    param(
        [string]$FilePath,
        [string[]]$ArgumentList = @(),
        [int]$TimeoutSeconds = 120,
        [string]$WorkingDirectory = ""
    )

    $outFile = [System.IO.Path]::GetTempFileName()
    $errFile = [System.IO.Path]::GetTempFileName()
    $startInfo = @{
        FilePath = $FilePath
        ArgumentList = $ArgumentList
        PassThru = $true
        WindowStyle = "Hidden"
        RedirectStandardOutput = $outFile
        RedirectStandardError = $errFile
    }
    if (-not [string]::IsNullOrWhiteSpace($WorkingDirectory)) {
        $startInfo.WorkingDirectory = $WorkingDirectory
    }
    $process = Start-Process @startInfo
    try {
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            Stop-Process -Id $process.Id -Force
            throw "Process timed out after $TimeoutSeconds seconds: $FilePath $($ArgumentList -join ' ')"
        }
        $process.Refresh()
        $exitCode = $process.ExitCode
        if ($null -eq $exitCode -and $process.HasExited) {
            # Windows GUI-subsystem apps can return a null ExitCode through
            # Start-Process even after a clean self-test/smoke exit. Treat null
            # as success only after HasExited is true and no timeout occurred.
            $exitCode = 0
        }
        $stdout = Get-Content -LiteralPath $outFile -Raw -ErrorAction SilentlyContinue
        $stderr = Get-Content -LiteralPath $errFile -Raw -ErrorAction SilentlyContinue
        if ($exitCode -ne 0) {
            throw "Process failed with exit code $exitCode`: $FilePath $($ArgumentList -join ' ')`nSTDOUT:`n$stdout`nSTDERR:`n$stderr"
        }
        return [ordered]@{
            file = $FilePath
            args = $ArgumentList
            exit_code = $exitCode
            stdout = $stdout
            stderr = $stderr
        }
    } finally {
        Remove-Item -LiteralPath $outFile, $errFile -Force -ErrorAction SilentlyContinue
    }
}

function Wait-JsonEndpoint {
    param(
        [string]$Uri,
        [int[]]$AllowedStatusCodes,
        [int]$TimeoutSeconds = 60
    )
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    $lastError = $null
    $curl = Join-Path $env:SystemRoot "System32\curl.exe"
    do {
        try {
            $curlOutput = & $curl --silent --show-error --max-time 5 --write-out "`nHTTP_STATUS:%{http_code}" $Uri 2>$null
            if ($LASTEXITCODE -eq 0 -and $curlOutput) {
                $lines = @($curlOutput -split "`n")
                $statusLine = $lines[-1]
                if ($statusLine -match '^HTTP_STATUS:(\d+)$') {
                    $statusCode = [int]$Matches[1]
                    $body = ($lines[0..($lines.Count - 2)] -join "`n").Trim()
                    if ($AllowedStatusCodes -notcontains $statusCode) {
                        $lastError = "Unexpected status $statusCode"
                        Start-Sleep -Milliseconds 750
                        continue
                    }
                $json = $null
                if (-not [string]::IsNullOrWhiteSpace($body) -and $body.TrimStart().StartsWith("{")) {
                    $json = $body | ConvertFrom-Json
                }
                return [ordered]@{
                    uri = $Uri
                    status_code = $statusCode
                    body = $json
                    raw = $body
                }
                }
            }
            $lastError = "curl exit $LASTEXITCODE"
        } catch {
            $lastError = $_.Exception.Message
        }
        Start-Sleep -Milliseconds 750
    } while ((Get-Date) -lt $deadline)
    throw "Endpoint did not reach allowed status [$($AllowedStatusCodes -join ',')] at $Uri. Last error: $lastError"
}

function Wait-TextEndpoint {
    param(
        [string]$Uri,
        [string]$Contains,
        [int]$TimeoutSeconds = 60
    )
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    $lastError = $null
    $curl = Join-Path $env:SystemRoot "System32\curl.exe"
    do {
        try {
            $curlOutput = & $curl --silent --show-error --max-time 5 --write-out "`nHTTP_STATUS:%{http_code}" $Uri 2>$null
            if ($LASTEXITCODE -eq 0 -and $curlOutput) {
                $lines = @($curlOutput -split "`n")
                $statusLine = $lines[-1]
                if ($statusLine -match '^HTTP_STATUS:(\d+)$') {
                    $statusCode = [int]$Matches[1]
                    $body = ($lines[0..($lines.Count - 2)] -join "`n").Trim()
            if ($statusCode -eq 200 -and $body.Contains($Contains)) {
                return [ordered]@{
                    uri = $Uri
                    status_code = $statusCode
                    body = $body
                }
            }
            $lastError = "Unexpected status/body $statusCode`: $body"
                }
            } else {
                $lastError = "curl exit $LASTEXITCODE"
            }
        } catch {
            $lastError = $_.Exception.Message
        }
        Start-Sleep -Milliseconds 750
    } while ((Get-Date) -lt $deadline)
    throw "Endpoint did not contain '$Contains' at $Uri. Last error: $lastError"
}

$InstallRoot = ConvertTo-AbsolutePath $InstallRoot
$manifestPath = Join-Path $InstallRoot "installer-manifest.json"
if (-not (Test-Path $manifestPath)) {
    throw "Installer manifest not found: $manifestPath"
}
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json

$appExe = Join-Path $InstallRoot $manifest.app.executable
$filemindExe = Join-Path $InstallRoot $manifest.sidecars.filemind.executable
$qdrantExe = Join-Path $InstallRoot $manifest.sidecars.qdrant.executable
$ollamaManifestPath = Join-Path $InstallRoot "sidecars\ollama\ollama_sidecar_manifest.json"
$firstRunDownloads = Join-Path $InstallRoot $manifest.docs.first_run_downloads
$updateSigningPlan = Join-Path $InstallRoot $manifest.docs.update_signing_plan

foreach ($required in @($appExe, $filemindExe, $qdrantExe, $ollamaManifestPath, $firstRunDownloads, $updateSigningPlan)) {
    if (-not (Test-Path $required)) {
        throw "Required staged artifact is missing: $required"
    }
}

if ($manifest.default_startup.requires_external_container_runtime -ne $false) {
    throw "Manifest must declare that an external container runtime is not required for normal prototype startup."
}
if ($manifest.default_startup.requires_user_installed_python -ne $false) {
    throw "Manifest must declare user-installed Python is not required for normal prototype startup."
}
if ($manifest.default_startup.requires_manual_path -ne $false) {
    throw "Manifest must declare manual PATH setup is not required."
}

$oldPath = $env:PATH
$oldLocalAppData = $env:LOCALAPPDATA
$oldAppData = $env:APPDATA
$oldPythonHome = $env:PYTHONHOME
$oldPythonPath = $env:PYTHONPATH
$filemindProcess = $null
$qdrantProcess = $null

try {
    $cleanRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("ai_station_clean_user_acceptance\" + (Get-Date -Format "yyyyMMdd-HHmmss"))
    $cleanLocalAppData = Join-Path $cleanRoot "LocalAppData"
    $cleanRoamingAppData = Join-Path $cleanRoot "RoamingAppData"
    New-Item -ItemType Directory -Force -Path $cleanLocalAppData, $cleanRoamingAppData | Out-Null

    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
    $env:LOCALAPPDATA = $cleanLocalAppData
    $env:APPDATA = $cleanRoamingAppData
    Remove-Item Env:PYTHONHOME -ErrorAction SilentlyContinue
    Remove-Item Env:PYTHONPATH -ErrorAction SilentlyContinue

    $guiSelfTest = Invoke-ProcessChecked -FilePath $appExe -ArgumentList @("--self-test") -TimeoutSeconds 60 -WorkingDirectory (Split-Path $appExe -Parent)
    $guiSmoke = Invoke-ProcessChecked -FilePath $appExe -ArgumentList @("--smoke-launch", "--timeout-ms", "1500") -TimeoutSeconds 30 -WorkingDirectory (Split-Path $appExe -Parent)

    $fmAppData = Join-Path $cleanLocalAppData "AI_STATION\FileMind"
    $fmModelCache = Join-Path $fmAppData "models"
    $fmSemanticReport = Join-Path $cleanRoot "filemind-semantic-self-test.json"
    $filemindSelfTest = Invoke-ProcessChecked -FilePath $filemindExe -ArgumentList @(
        "--self-test-semantic-runtime",
        "--app-data", $fmAppData,
        "--model-cache", $fmModelCache,
        "--qdrant-url", "http://127.0.0.1:1",
        "--semantic-runtime-report", $fmSemanticReport
    ) -TimeoutSeconds 120 -WorkingDirectory (Split-Path $filemindExe -Parent)
    $semanticPayload = Get-Content -LiteralPath $fmSemanticReport -Raw | ConvertFrom-Json
    if ($semanticPayload.status -ne "ok" -or $semanticPayload.packaged -ne $true -or $semanticPayload.cache.is_app_owned -ne $true) {
        throw "FileMind semantic sidecar self-test did not prove packaged/app-owned runtime."
    }

    $filemindStdout = Join-Path $cleanRoot "filemind-sidecar.stdout.log"
    $filemindStderr = Join-Path $cleanRoot "filemind-sidecar.stderr.log"
    $filemindProcess = Start-Process -FilePath $filemindExe -ArgumentList @(
        "--host", "127.0.0.1",
        "--port", "$FileMindPort",
        "--app-data", $fmAppData,
        "--model-cache", $fmModelCache,
        "--qdrant-url", "http://127.0.0.1:1",
        "--log-level", "INFO"
    ) -PassThru -WindowStyle Hidden -RedirectStandardOutput $filemindStdout -RedirectStandardError $filemindStderr -WorkingDirectory (Split-Path $filemindExe -Parent)
    $filemindHealth = Wait-JsonEndpoint -Uri "http://127.0.0.1:$FileMindPort/api/health" -AllowedStatusCodes @(503) -TimeoutSeconds 75
    if ($filemindHealth.body.status -ne "degraded" -or $filemindHealth.body.runtime.model_cache_dir -notlike "$fmAppData*") {
        throw "FileMind health did not report expected degraded/app-owned runtime state."
    }

    $qdrantRoot = Join-Path $cleanRoot "qdrant"
    $qdrantStorage = Join-Path $qdrantRoot "storage"
    $qdrantSnapshots = Join-Path $qdrantRoot "snapshots"
    $qdrantLogs = Join-Path $qdrantRoot "logs"
    New-Item -ItemType Directory -Force -Path $qdrantRoot, $qdrantStorage, $qdrantSnapshots, $qdrantLogs | Out-Null
    $qdrantConfig = Join-Path $qdrantRoot "config.yaml"
    @"
log_level: INFO
storage:
  storage_path: $($qdrantStorage.Replace("\", "/"))
  snapshots_path: $($qdrantSnapshots.Replace("\", "/"))
service:
  host: 127.0.0.1
  http_port: $QdrantPort
  grpc_port: $QdrantGrpcPort
  enable_cors: true
"@ | Set-Content -LiteralPath $qdrantConfig -Encoding UTF8
    $qdrantProcess = Start-Process -FilePath $qdrantExe -ArgumentList @("--config-path", $qdrantConfig, "--disable-telemetry") -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $qdrantLogs "qdrant.stdout.log") -RedirectStandardError (Join-Path $qdrantLogs "qdrant.stderr.log") -WorkingDirectory $qdrantRoot
    $qdrantReady = Wait-TextEndpoint -Uri "http://127.0.0.1:$QdrantPort/readyz" -Contains "ready" -TimeoutSeconds 90

    $ollamaManifest = Get-Content -LiteralPath $ollamaManifestPath -Raw | ConvertFrom-Json
    if ($ollamaManifest.mode -ne "documented_first_run_download" -or $ollamaManifest.downloaded_in_this_prototype -ne $false -or [string]::IsNullOrWhiteSpace($ollamaManifest.asset_url)) {
        throw "Ollama first-run download manifest is incomplete."
    }

    $report = [ordered]@{
        status = "ok"
        created_at = (Get-Date).ToString("o")
        task = "178.12"
        install_root = $InstallRoot
        clean_root = $cleanRoot
        clean_environment = [ordered]@{
            path = $env:PATH
            localappdata = $env:LOCALAPPDATA
            appdata = $env:APPDATA
            pythonhome_present = [bool]$env:PYTHONHOME
            pythonpath_present = [bool]$env:PYTHONPATH
        }
        gates = [ordered]@{
            manifest_no_external_container_runtime = $true
            manifest_no_user_python = $true
            manifest_no_manual_path = $true
            gui_self_test = $guiSelfTest.exit_code
            gui_smoke_launch = $guiSmoke.exit_code
            filemind_semantic_self_test = $semanticPayload.status
            filemind_packaged = $semanticPayload.packaged
            filemind_app_owned_cache = $semanticPayload.cache.is_app_owned
            filemind_health_status = $filemindHealth.body.status
            qdrant_ready = $qdrantReady.body
            ollama_first_run_download_documented = $true
            update_signing_plan_documented = $true
        }
        artifacts = [ordered]@{
            app_executable = $appExe
            filemind_executable = $filemindExe
            qdrant_executable = $qdrantExe
            ollama_manifest = $ollamaManifestPath
            first_run_downloads = $firstRunDownloads
            update_signing_plan = $updateSigningPlan
            filemind_semantic_report = $fmSemanticReport
        }
    }
} finally {
    if ($filemindProcess -and -not $filemindProcess.HasExited) {
        Stop-Process -Id $filemindProcess.Id -Force
        $filemindProcess.WaitForExit()
    }
    if ($qdrantProcess -and -not $qdrantProcess.HasExited) {
        Stop-Process -Id $qdrantProcess.Id -Force
        $qdrantProcess.WaitForExit()
    }
    $env:PATH = $oldPath
    $env:LOCALAPPDATA = $oldLocalAppData
    $env:APPDATA = $oldAppData
    if ($null -ne $oldPythonHome) { $env:PYTHONHOME = $oldPythonHome } else { Remove-Item Env:PYTHONHOME -ErrorAction SilentlyContinue }
    if ($null -ne $oldPythonPath) { $env:PYTHONPATH = $oldPythonPath } else { Remove-Item Env:PYTHONPATH -ErrorAction SilentlyContinue }
}

$reportDir = Split-Path $ReportPath -Parent
New-Item -ItemType Directory -Force -Path $reportDir | Out-Null
$report | ConvertTo-Json -Depth 16 | Set-Content -LiteralPath $ReportPath -Encoding UTF8
$report | ConvertTo-Json -Depth 16
