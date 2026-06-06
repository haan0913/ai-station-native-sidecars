param(
    [string]$SourceOllamaExe = "",
    [string]$WorkRoot = "",
    [int]$Port = 11435,
    [string]$HostAddress = "127.0.0.1",
    [string]$ReportPath = "C:\AI_STATION\projects\native_desktop\ollama_sidecar_spike\ollama_sidecar_spike_report.json",
    [switch]$CopyInstallDirectory,
    [switch]$KeepRuntimeCopy,
    [switch]$SkipReleaseMetadata
)

$ErrorActionPreference = "Stop"

function ConvertTo-AbsolutePath {
    param([string]$PathValue)
    return [System.IO.Path]::GetFullPath($PathValue)
}

function Test-LocalPortFree {
    param(
        [string]$Address,
        [int]$PortToTest
    )
    $listener = $null
    try {
        $ip = [System.Net.IPAddress]::Parse($Address)
        $listener = [System.Net.Sockets.TcpListener]::new($ip, $PortToTest)
        $listener.Start()
        return $true
    } catch {
        return $false
    } finally {
        if ($listener) {
            $listener.Stop()
        }
    }
}

function Get-FreeLocalPort {
    param(
        [string]$Address,
        [int]$StartPort
    )
    for ($candidate = $StartPort; $candidate -lt ($StartPort + 100); $candidate++) {
        if (Test-LocalPortFree -Address $Address -PortToTest $candidate) {
            return $candidate
        }
    }
    throw "No free local port found starting at $StartPort"
}

function Invoke-JsonGet {
    param(
        [string]$Uri,
        [int]$TimeoutSec = 5
    )
    return Invoke-RestMethod -Uri $Uri -Method Get -TimeoutSec $TimeoutSec
}

function Get-DirectorySizeBytes {
    param([string]$PathValue)
    if (-not (Test-Path -LiteralPath $PathValue)) {
        return 0
    }
    $sum = (Get-ChildItem -LiteralPath $PathValue -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
    if ($null -eq $sum) {
        return 0
    }
    return [int64]$sum
}

function Get-RelativePathCompat {
    param(
        [string]$BasePath,
        [string]$TargetPath
    )
    $baseFullPath = ConvertTo-AbsolutePath $BasePath
    $targetFullPath = ConvertTo-AbsolutePath $TargetPath
    if (-not $baseFullPath.EndsWith([System.IO.Path]::DirectorySeparatorChar)) {
        $baseFullPath = $baseFullPath + [System.IO.Path]::DirectorySeparatorChar
    }
    $baseUri = [System.Uri]::new($baseFullPath)
    $targetUri = [System.Uri]::new($targetFullPath)
    $relativeUri = $baseUri.MakeRelativeUri($targetUri)
    return [System.Uri]::UnescapeDataString($relativeUri.ToString()).Replace('/', [System.IO.Path]::DirectorySeparatorChar)
}

function Get-RelativeFileInventory {
    param(
        [string]$Root,
        [int]$Limit = 20
    )
    if (-not (Test-Path -LiteralPath $Root)) {
        return @()
    }
    return @(
        Get-ChildItem -LiteralPath $Root -Recurse -File -Force -ErrorAction SilentlyContinue |
            Sort-Object Length -Descending |
            Select-Object -First $Limit |
            ForEach-Object {
                [ordered]@{
                    relative_path = Get-RelativePathCompat -BasePath $Root -TargetPath $_.FullName
                    bytes = [int64]$_.Length
                    last_write_time = $_.LastWriteTime.ToString("o")
                }
            }
    )
}

function Get-LatestOllamaWindowsAsset {
    $release = Invoke-RestMethod `
        -Uri "https://api.github.com/repos/ollama/ollama/releases/latest" `
        -Headers @{ "User-Agent" = "AI_STATION-Ollama-Sidecar-Spike" } `
        -TimeoutSec 30
    $asset = @($release.assets | Where-Object { $_.name -eq "ollama-windows-amd64.zip" } | Select-Object -First 1)
    if (-not $asset) {
        throw "Latest Ollama release did not expose ollama-windows-amd64.zip"
    }
    return [ordered]@{
        release_tag = [string]$release.tag_name
        release_url = [string]$release.html_url
        asset_name = [string]$asset.name
        asset_url = [string]$asset.browser_download_url
        asset_size_bytes = [int64]$asset.size
        asset_size_gb = [math]::Round(([double]$asset.size / 1GB), 2)
        digest = [string]$asset.digest
        updated_at = [string]$asset.updated_at
        downloaded = $false
        rationale = "Metadata-only check. This proof does not download the large runtime archive; installer packaging can use this exact asset URL/digest in a later clean-machine gate."
    }
}

if ([string]::IsNullOrWhiteSpace($SourceOllamaExe)) {
    $defaultExe = Join-Path $env:LOCALAPPDATA "Programs\Ollama\ollama.exe"
    if (Test-Path -LiteralPath $defaultExe) {
        $SourceOllamaExe = $defaultExe
    } else {
        $command = Get-Command ollama -ErrorAction SilentlyContinue
        if ($command) {
            $SourceOllamaExe = $command.Source
        }
    }
}

if ([string]::IsNullOrWhiteSpace($SourceOllamaExe) -or -not (Test-Path -LiteralPath $SourceOllamaExe)) {
    throw "Could not find a local Ollama executable. Supply -SourceOllamaExe or install/stage Ollama first."
}

$SourceOllamaExe = ConvertTo-AbsolutePath $SourceOllamaExe
$sourceInstallDir = Split-Path $SourceOllamaExe -Parent

if ([string]::IsNullOrWhiteSpace($WorkRoot)) {
    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $WorkRoot = Join-Path ([System.IO.Path]::GetTempPath()) "ai_station_ollama_sidecar_spike\$stamp"
}
$WorkRoot = ConvertTo-AbsolutePath $WorkRoot

$runtimeRoot = Join-Path $WorkRoot "runtime\ollama"
$appData = Join-Path $WorkRoot "app-data"
$modelsDir = Join-Path $appData "models\ollama"
$logsDir = Join-Path $appData "logs\ollama"
$stdoutLog = Join-Path $logsDir "stdout.log"
$stderrLog = Join-Path $logsDir "stderr.log"

New-Item -ItemType Directory -Force -Path $runtimeRoot, $modelsDir, $logsDir | Out-Null

$sourceHash = Get-FileHash -LiteralPath $SourceOllamaExe -Algorithm SHA256

if ($CopyInstallDirectory) {
    Get-ChildItem -LiteralPath $sourceInstallDir -Force | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $runtimeRoot -Recurse -Force
    }
} else {
    Copy-Item -LiteralPath $SourceOllamaExe -Destination (Join-Path $runtimeRoot "ollama.exe") -Force
}

$sidecarExe = Join-Path $runtimeRoot "ollama.exe"
if (-not (Test-Path -LiteralPath $sidecarExe)) {
    throw "App-owned Ollama executable copy was not created: $sidecarExe"
}
$sidecarHash = Get-FileHash -LiteralPath $sidecarExe -Algorithm SHA256
if ($sourceHash.Hash -ne $sidecarHash.Hash) {
    throw "Copied Ollama executable hash mismatch."
}

$selectedPort = Get-FreeLocalPort -Address $HostAddress -StartPort $Port
$baseUrl = "http://$HostAddress`:$selectedPort"

$releaseMetadata = $null
if (-not $SkipReleaseMetadata) {
    $releaseMetadata = Get-LatestOllamaWindowsAsset
}

$oldHost = $env:OLLAMA_HOST
$oldModels = $env:OLLAMA_MODELS
$oldNoHistory = $env:OLLAMA_NOHISTORY

$env:OLLAMA_HOST = "$HostAddress`:$selectedPort"
$env:OLLAMA_MODELS = $modelsDir
$env:OLLAMA_NOHISTORY = "1"

$process = $null
$verification = [ordered]@{
    status = "not_started"
    host = $HostAddress
    port = $selectedPort
    base_url = $baseUrl
    version_url = "$baseUrl/api/version"
    tags_url = "$baseUrl/api/tags"
    process_id = $null
    version = $null
    model_count = $null
    tags_response = $null
    model_files_created_count = $null
    model_files_created = @()
    process_exited_after_stop = $false
    port_free_after_stop = $false
    stdout_log = $stdoutLog
    stderr_log = $stderrLog
}

try {
    $process = Start-Process `
        -FilePath $sidecarExe `
        -ArgumentList @("serve") `
        -WorkingDirectory $runtimeRoot `
        -PassThru `
        -WindowStyle Hidden `
        -RedirectStandardOutput $stdoutLog `
        -RedirectStandardError $stderrLog

    $verification.status = "starting"
    $verification.process_id = $process.Id

    $deadline = (Get-Date).AddSeconds(45)
    $version = $null
    do {
        Start-Sleep -Milliseconds 500
        try {
            $version = Invoke-JsonGet -Uri $verification.version_url -TimeoutSec 2
            break
        } catch {
            if ($process.HasExited) {
                throw "Ollama sidecar exited before readiness. ExitCode=$($process.ExitCode)"
            }
        }
    } while ((Get-Date) -lt $deadline)

    if (-not $version) {
        throw "Ollama sidecar did not respond at $($verification.version_url)"
    }

    $tags = Invoke-JsonGet -Uri $verification.tags_url -TimeoutSec 5
    $modelFiles = @(
        Get-ChildItem -LiteralPath $modelsDir -Recurse -File -Force -ErrorAction SilentlyContinue |
            ForEach-Object { Get-RelativePathCompat -BasePath $modelsDir -TargetPath $_.FullName }
    )

    $verification.status = "ok"
    $verification.version = [string]$version.version
    $verification.tags_response = $tags
    $verification.model_count = @($tags.models).Count
    $verification.model_files_created_count = $modelFiles.Count
    $verification.model_files_created = $modelFiles

    if ($verification.model_count -ne 0) {
        throw "Expected isolated app-owned model store to be empty, but /api/tags returned $($verification.model_count) models."
    }
    if ($verification.model_files_created_count -ne 0) {
        throw "Expected no model files in isolated app-owned model store, but found $($verification.model_files_created_count)."
    }
} finally {
    if ($process -and -not $process.HasExited) {
        Stop-Process -Id $process.Id -Force
        $process.WaitForExit()
    }
    if ($process) {
        $verification.process_exited_after_stop = [bool]$process.HasExited
    }
    Start-Sleep -Milliseconds 500
    $verification.port_free_after_stop = Test-LocalPortFree -Address $HostAddress -PortToTest $selectedPort

    $env:OLLAMA_HOST = $oldHost
    $env:OLLAMA_MODELS = $oldModels
    $env:OLLAMA_NOHISTORY = $oldNoHistory
}

if (-not $verification.process_exited_after_stop) {
    throw "Ollama sidecar process did not exit after stop."
}
if (-not $verification.port_free_after_stop) {
    throw "Ollama sidecar port $selectedPort was not free after stop."
}

$runtimeSizeBytes = Get-DirectorySizeBytes -PathValue $runtimeRoot

$report = [ordered]@{
    status = "ok"
    created_at = (Get-Date).ToString("o")
    task = "178.ollama-sidecar"
    work_root = $WorkRoot
    runtime_root = $runtimeRoot
    app_data = $appData
    models_dir = $modelsDir
    source = [ordered]@{
        source_ollama_exe = $SourceOllamaExe
        source_install_dir = $sourceInstallDir
        source_exe_sha256 = $sourceHash.Hash
        copy_mode = $(if ($CopyInstallDirectory) { "install_directory" } else { "single_executable" })
    }
    official_release_metadata = $releaseMetadata
    sidecar = [ordered]@{
        executable = $sidecarExe
        executable_sha256 = $sidecarHash.Hash
        starts_from_app_owned_runtime_root = $sidecarExe.StartsWith($runtimeRoot, [System.StringComparison]::OrdinalIgnoreCase)
        runtime_size_bytes = $runtimeSizeBytes
        runtime_size_mb = [math]::Round(([double]$runtimeSizeBytes / 1MB), 2)
        largest_runtime_files = Get-RelativeFileInventory -Root $runtimeRoot -Limit 20
    }
    verification = $verification
    safety = [ordered]@{
        no_model_downloads = $true
        no_generate_or_chat_calls = $true
        no_paid_or_cloud_calls = $true
        isolated_ollama_models = $modelsDir
        live_user_model_store_used = $false
        protected_ai_station_model_paths_touched = $false
        duplicate_listener_avoidance = "Selected first free local port starting at $Port; did not bind to production 11434 unless caller requested and it was free."
        cleanup = $(if ($KeepRuntimeCopy) { "runtime copy kept for audit" } else { "runtime copy removed after proof; logs/report retained" })
    }
    acceptance = [ordered]@{
        app_owned_binary_launch = $true
        api_version_probe = $true
        api_tags_probe = $true
        empty_app_owned_model_store = ($verification.model_count -eq 0 -and $verification.model_files_created_count -eq 0)
        stop_cleanup = ($verification.process_exited_after_stop -and $verification.port_free_after_stop)
        official_standalone_package_identified = ($null -ne $releaseMetadata)
    }
    boundaries = @(
        "This proof validates app-owned sidecar launch, local API readiness, isolated model storage, no hidden model download, and cleanup on this machine.",
        "It does not download the latest multi-GB official standalone archive by default.",
        "It does not run model inference because Task 178.11/this gate explicitly avoided model downloads and protected model data.",
        "Clean-machine installer acceptance remains Task 178.12."
    )
}

if (-not $KeepRuntimeCopy -and (Test-Path -LiteralPath $runtimeRoot)) {
    Remove-Item -LiteralPath $runtimeRoot -Recurse -Force
}

$reportDir = Split-Path $ReportPath -Parent
New-Item -ItemType Directory -Force -Path $reportDir | Out-Null
$report | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $ReportPath -Encoding UTF8
$report | ConvertTo-Json -Depth 12
