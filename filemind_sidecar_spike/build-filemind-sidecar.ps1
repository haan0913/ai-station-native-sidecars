param(
    [string]$SourceRoot = "C:\AI_STATION",
    [string]$Python = "C:\Users\amirk\AppData\Local\Programs\Python\Python312\python.exe",
    [string]$WorkRoot = "",
    [int]$Port = 18072,
    [string]$QdrantUrl = "http://127.0.0.1:1",
    [switch]$SkipDependencyInstall,
    [switch]$SkipVerify,
    [string]$ReportPath = "C:\AI_STATION\projects\native_desktop\filemind_sidecar_spike\filemind_sidecar_spike_report.json"
)

$ErrorActionPreference = "Stop"

function ConvertTo-AbsolutePath {
    param([string]$PathValue)
    return [System.IO.Path]::GetFullPath($PathValue)
}

$SourceRoot = ConvertTo-AbsolutePath $SourceRoot
if (-not (Test-Path $Python)) {
    throw "Python not found: $Python"
}
if (-not (Test-Path (Join-Path $SourceRoot "filemind\sidecar.py"))) {
    throw "FileMind sidecar entrypoint not found under SourceRoot: $SourceRoot"
}

if ([string]::IsNullOrWhiteSpace($WorkRoot)) {
    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $WorkRoot = Join-Path ([System.IO.Path]::GetTempPath()) "ai_station_filemind_sidecar_spike\$stamp"
}
$WorkRoot = ConvertTo-AbsolutePath $WorkRoot
$builder = Join-Path $WorkRoot "builder-venv"
$dist = Join-Path $WorkRoot "dist"
$build = Join-Path $WorkRoot "build"
$spec = Join-Path $WorkRoot "spec"
$appData = Join-Path $WorkRoot "app-data"
$processStdout = Join-Path $WorkRoot "sidecar-stdout.log"
$processStderr = Join-Path $WorkRoot "sidecar-stderr.log"

New-Item -ItemType Directory -Force -Path $WorkRoot, $dist, $build, $spec, $appData | Out-Null

if (-not (Test-Path (Join-Path $builder "Scripts\python.exe"))) {
    & $Python -m venv --system-site-packages $builder
}
$builderPython = Join-Path $builder "Scripts\python.exe"

if (-not $SkipDependencyInstall) {
    & $builderPython -m pip install --upgrade pip
    & $builderPython -m pip install "pyinstaller>=6.0" "qdrant-client>=1.10.0" "rank-bm25>=0.2.2"
}

$env:PYTHONPATH = $SourceRoot
$entrypoint = Join-Path $SourceRoot "filemind\sidecar.py"
$pyInstallerArgs = @(
    "-m", "PyInstaller",
    "--noconfirm",
    "--clean",
    "--onedir",
    "--name", "filemind-api-sidecar",
    "--paths", $SourceRoot,
    "--distpath", $dist,
    "--workpath", $build,
    "--specpath", $spec,
    "--collect-submodules", "fastapi",
    "--collect-submodules", "starlette",
    "--collect-submodules", "uvicorn",
    "--collect-submodules", "pydantic",
    "--hidden-import", "filemind.api",
    "--hidden-import", "filemind.config",
    "--hidden-import", "filemind.search",
    "--hidden-import", "filemind.catalog",
    "--hidden-import", "filemind.vector_store",
    "--hidden-import", "filemind.bm25_index",
    "--hidden-import", "qdrant_client",
    "--hidden-import", "qdrant_client.models",
    "--exclude-module", "torch",
    "--exclude-module", "sentence_transformers",
    "--exclude-module", "transformers",
    "--exclude-module", "torchvision",
    "--exclude-module", "torchaudio",
    "--exclude-module", "FlagEmbedding",
    "--exclude-module", "accelerate",
    "--exclude-module", "peft",
    "--exclude-module", "datasets",
    "--exclude-module", "gradio",
    "--exclude-module", "pandas",
    "--exclude-module", "pyarrow",
    "--exclude-module", "scipy",
    $entrypoint
)
& $builderPython @pyInstallerArgs

$exe = Join-Path $dist "filemind-api-sidecar\filemind-api-sidecar.exe"
if (-not (Test-Path $exe)) {
    throw "Packaged sidecar executable was not created: $exe"
}

$verification = [ordered]@{
    skipped = [bool]$SkipVerify
    health_url = "http://127.0.0.1:$Port/api/health"
    http_status = $null
    response = $null
    app_data = $appData
    log_file = Join-Path $appData "logs\filemind-api-sidecar.log"
    stdout = $processStdout
    stderr = $processStderr
}

if (-not $SkipVerify) {
    $args = @(
        "--host", "127.0.0.1",
        "--port", "$Port",
        "--app-data", $appData,
        "--qdrant-url", $QdrantUrl,
        "--log-level", "INFO"
    )
    $process = Start-Process -FilePath $exe -ArgumentList $args -PassThru -WindowStyle Hidden -RedirectStandardOutput $processStdout -RedirectStandardError $processStderr
    try {
        $deadline = (Get-Date).AddSeconds(45)
        do {
            Start-Sleep -Milliseconds 750
            $curlOutput = & curl.exe --silent --show-error --max-time 5 --write-out "`nHTTP_STATUS:%{http_code}" $verification.health_url 2>$null
            if ($LASTEXITCODE -eq 0 -and $curlOutput) {
                $lines = @($curlOutput -split "`n")
                $statusLine = $lines[-1]
                if ($statusLine -match '^HTTP_STATUS:(\d+)$') {
                    $verification.http_status = [int]$Matches[1]
                    $body = ($lines[0..($lines.Count - 2)] -join "`n").Trim()
                    if ($body) {
                        $verification.response = $body | ConvertFrom-Json
                    }
                    break
                }
            }
        } while ((Get-Date) -lt $deadline)

        if ($null -eq $verification.http_status) {
            throw "Sidecar did not respond at $($verification.health_url)"
        }
        if ($verification.http_status -notin @(200, 503)) {
            throw "Unexpected sidecar health HTTP status: $($verification.http_status)"
        }
        if (-not (Test-Path $verification.log_file)) {
            throw "Expected sidecar app-owned log file was not created: $($verification.log_file)"
        }
        if (-not $verification.response.runtime) {
            throw "Sidecar health response did not include runtime path metadata."
        }
        $runtimeIndexDir = [string]$verification.response.runtime.index_dir
        if (-not $runtimeIndexDir.StartsWith($appData, [System.StringComparison]::OrdinalIgnoreCase)) {
            throw "Sidecar health did not report the configured app-data index path. index_dir=$runtimeIndexDir appData=$appData"
        }
    } finally {
        if ($process -and -not $process.HasExited) {
            Stop-Process -Id $process.Id -Force
            $process.WaitForExit()
        }
    }
}

$report = [ordered]@{
    status = "ok"
    created_at = (Get-Date).ToString("o")
    source_root = $SourceRoot
    work_root = $WorkRoot
    python = $Python
    builder_python = $builderPython
    packaging = [ordered]@{
        tool = "PyInstaller"
        mode = "onedir"
        executable = $exe
        dist_dir = (Split-Path $exe -Parent)
        dist_size_mb = [math]::Round(((Get-ChildItem (Split-Path $exe -Parent) -Recurse -File | Measure-Object Length -Sum).Sum / 1MB), 2)
        excluded_modules = @("torch", "sentence_transformers", "transformers", "torchvision", "torchaudio", "FlagEmbedding", "accelerate", "peft", "datasets", "gradio", "pandas", "pyarrow", "scipy")
        rationale = "Task 178.8 spike packages the FileMind API sidecar and verifies startup/health/app-data logging without forcing the heavy embedding stack into this first desktop executable."
    }
    verification = $verification
    unresolved_blockers = @(
        "Full semantic indexing bundle still needs a separate locked-runtime decision for torch/sentence-transformers/model cache size.",
        "Nuitka standalone was not attempted because PyInstaller one-dir met this subtask's startup and /api/health acceptance gate.",
        "Installer integration and code signing remain later Task 178 work; this script emits a reproducible sidecar executable but does not install it."
    )
}

$reportDir = Split-Path $ReportPath -Parent
New-Item -ItemType Directory -Force -Path $reportDir | Out-Null
$report | ConvertTo-Json -Depth 12 | Set-Content -Path $ReportPath -Encoding UTF8
$report | ConvertTo-Json -Depth 12
