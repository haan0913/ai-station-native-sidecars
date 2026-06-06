param(
    [string]$SourceRoot = "C:\AI_STATION",
    [string]$Python = "C:\Users\amirk\AppData\Local\Programs\Python\Python312\python.exe",
    [string]$WorkRoot = "",
    [int]$Port = 18073,
    [string]$QdrantUrl = "http://127.0.0.1:1",
    [switch]$SkipDependencyInstall,
    [switch]$SkipServerVerify,
    [string]$ReportPath = "C:\AI_STATION\projects\native_desktop\filemind_semantic_runtime_spike\filemind_semantic_runtime_spike_report.json"
)

$ErrorActionPreference = "Stop"

function ConvertTo-AbsolutePath {
    param([string]$PathValue)
    return [System.IO.Path]::GetFullPath($PathValue)
}

function Get-DirectorySizeMb {
    param([string]$PathValue)
    if (-not (Test-Path $PathValue)) {
        return 0
    }
    $sum = (Get-ChildItem -LiteralPath $PathValue -Recurse -File | Measure-Object Length -Sum).Sum
    return [math]::Round(($sum / 1MB), 2)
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
    $WorkRoot = Join-Path ([System.IO.Path]::GetTempPath()) "ai_station_filemind_semantic_runtime_spike\$stamp"
}
$WorkRoot = ConvertTo-AbsolutePath $WorkRoot
$builder = Join-Path $WorkRoot "builder-venv"
$dist = Join-Path $WorkRoot "dist"
$build = Join-Path $WorkRoot "build"
$spec = Join-Path $WorkRoot "spec"
$appData = Join-Path $WorkRoot "app-data"
$modelCache = Join-Path $appData "models"
$semanticReport = Join-Path $WorkRoot "semantic-runtime-self-test.json"
$processStdout = Join-Path $WorkRoot "sidecar-stdout.log"
$processStderr = Join-Path $WorkRoot "sidecar-stderr.log"

New-Item -ItemType Directory -Force -Path $WorkRoot, $dist, $build, $spec, $appData, $modelCache | Out-Null

if (-not (Test-Path (Join-Path $builder "Scripts\python.exe"))) {
    & $Python -m venv --system-site-packages $builder
}
$builderPython = Join-Path $builder "Scripts\python.exe"

if (-not $SkipDependencyInstall) {
    & $builderPython -m pip install --upgrade pip
    & $builderPython -m pip install "pyinstaller>=6.0" "pyinstaller-hooks-contrib>=2025.0" "qdrant-client>=1.10.0" "rank-bm25>=0.2.2"
}

$env:PYTHONPATH = $SourceRoot
$entrypoint = Join-Path $SourceRoot "filemind\sidecar.py"
$pyInstallerArgs = @(
    "-m", "PyInstaller",
    "--noconfirm",
    "--clean",
    "--onedir",
    "--name", "filemind-api-sidecar-semantic",
    "--paths", $SourceRoot,
    "--distpath", $dist,
    "--workpath", $build,
    "--specpath", $spec,
    "--collect-submodules", "fastapi",
    "--collect-submodules", "starlette",
    "--collect-submodules", "uvicorn",
    "--collect-submodules", "pydantic",
    "--collect-submodules", "sentence_transformers",
    "--collect-submodules", "transformers",
    "--hidden-import", "filemind.api",
    "--hidden-import", "filemind.config",
    "--hidden-import", "filemind.search",
    "--hidden-import", "filemind.catalog",
    "--hidden-import", "filemind.vector_store",
    "--hidden-import", "filemind.bm25_index",
    "--hidden-import", "filemind.embedder",
    "--hidden-import", "filemind.semantic_runtime",
    "--hidden-import", "qdrant_client",
    "--hidden-import", "qdrant_client.models",
    "--hidden-import", "rank_bm25",
    "--hidden-import", "torch",
    "--hidden-import", "sentence_transformers",
    "--hidden-import", "transformers",
    "--exclude-module", "gradio",
    $entrypoint
)
& $builderPython @pyInstallerArgs

$exe = Join-Path $dist "filemind-api-sidecar-semantic\filemind-api-sidecar-semantic.exe"
if (-not (Test-Path $exe)) {
    throw "Packaged semantic sidecar executable was not created: $exe"
}

$selfTestArgs = @(
    "--self-test-semantic-runtime",
    "--host", "127.0.0.1",
    "--port", "$Port",
    "--app-data", $appData,
    "--model-cache", $modelCache,
    "--qdrant-url", $QdrantUrl,
    "--semantic-runtime-report", $semanticReport,
    "--log-level", "INFO"
)
& $exe @selfTestArgs
if ($LASTEXITCODE -ne 0) {
    throw "Packaged semantic runtime self-test failed with exit code $LASTEXITCODE"
}
if (-not (Test-Path $semanticReport)) {
    throw "Semantic runtime self-test report was not created: $semanticReport"
}
$semanticPayload = Get-Content -LiteralPath $semanticReport -Raw | ConvertFrom-Json
if ($semanticPayload.status -ne "ok") {
    throw "Semantic runtime self-test status was not ok: $($semanticPayload.status)"
}
if (-not $semanticPayload.packaged) {
    throw "Semantic runtime self-test did not run from a packaged executable."
}
if (-not $semanticPayload.cache.is_app_owned) {
    throw "Semantic runtime self-test did not use app-owned model caches."
}
foreach ($packageName in @("torch", "sentence-transformers", "transformers", "qdrant-client", "rank-bm25")) {
    if ($semanticPayload.dependencies.$packageName -eq "missing") {
        throw "Semantic runtime dependency missing from packaged self-test: $packageName"
    }
}
if ($semanticPayload.probes.torch.status -ne "ok") {
    throw "Packaged Torch probe failed."
}
if ($semanticPayload.probes.sentence_transformers.status -ne "ok") {
    throw "Packaged sentence-transformers probe failed."
}
if ($semanticPayload.probes.transformers.status -ne "ok") {
    throw "Packaged transformers probe failed."
}

$serverVerification = [ordered]@{
    skipped = [bool]$SkipServerVerify
    health_url = "http://127.0.0.1:$Port/api/health"
    http_status = $null
    response = $null
    stdout = $processStdout
    stderr = $processStderr
}

if (-not $SkipServerVerify) {
    $serverArgs = @(
        "--host", "127.0.0.1",
        "--port", "$Port",
        "--app-data", $appData,
        "--model-cache", $modelCache,
        "--qdrant-url", $QdrantUrl,
        "--log-level", "INFO"
    )
    $process = Start-Process -FilePath $exe -ArgumentList $serverArgs -PassThru -WindowStyle Hidden -RedirectStandardOutput $processStdout -RedirectStandardError $processStderr
    try {
        $deadline = (Get-Date).AddSeconds(60)
        do {
            Start-Sleep -Milliseconds 750
            $curlOutput = & curl.exe --silent --show-error --max-time 5 --write-out "`nHTTP_STATUS:%{http_code}" $serverVerification.health_url 2>$null
            if ($LASTEXITCODE -eq 0 -and $curlOutput) {
                $lines = @($curlOutput -split "`n")
                $statusLine = $lines[-1]
                if ($statusLine -match '^HTTP_STATUS:(\d+)$') {
                    $serverVerification.http_status = [int]$Matches[1]
                    $body = ($lines[0..($lines.Count - 2)] -join "`n").Trim()
                    if ($body) {
                        $serverVerification.response = $body | ConvertFrom-Json
                    }
                    break
                }
            }
        } while ((Get-Date) -lt $deadline)

        if ($null -eq $serverVerification.http_status) {
            throw "Packaged semantic sidecar did not respond at $($serverVerification.health_url)"
        }
        if ($serverVerification.http_status -notin @(200, 503)) {
            throw "Unexpected semantic sidecar health HTTP status: $($serverVerification.http_status)"
        }
        if (-not $serverVerification.response.runtime) {
            throw "Semantic sidecar health response did not include runtime path metadata."
        }
        $runtimeModelCache = [string]$serverVerification.response.runtime.model_cache_dir
        if (-not $runtimeModelCache.StartsWith($appData, [System.StringComparison]::OrdinalIgnoreCase)) {
            throw "Semantic sidecar health did not report the configured app-owned model cache. model_cache_dir=$runtimeModelCache appData=$appData"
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
    task = "178.13"
    source_root = $SourceRoot
    work_root = $WorkRoot
    python = $Python
    builder_python = $builderPython
    packaging = [ordered]@{
        tool = "PyInstaller"
        mode = "onedir"
        executable = $exe
        dist_dir = (Split-Path $exe -Parent)
        dist_size_mb = Get-DirectorySizeMb (Split-Path $exe -Parent)
        semantic_dependencies = @("torch", "sentence-transformers", "transformers", "qdrant-client", "rank-bm25")
        excluded_modules = @("gradio")
    }
    app_owned_paths = [ordered]@{
        app_data = $appData
        model_cache = $modelCache
        index = (Join-Path $appData "index")
    }
    semantic_runtime_self_test = $semanticPayload
    server_verification = $serverVerification
    installer_note = "The full semantic runtime can be bundled as an app-owned sidecar. The first installer may still document a first-run model download/setup step; this spike intentionally does not download model blobs."
}

$reportDir = Split-Path $ReportPath -Parent
New-Item -ItemType Directory -Force -Path $reportDir | Out-Null
$report | ConvertTo-Json -Depth 16 | Set-Content -Path $ReportPath -Encoding UTF8
$report | ConvertTo-Json -Depth 16
