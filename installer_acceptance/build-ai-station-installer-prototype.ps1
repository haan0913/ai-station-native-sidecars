param(
    [string]$SourceRoot = "C:\AI_STATION",
    [string]$WorkRoot = "",
    [string]$Configuration = "Release",
    [string]$RuntimeIdentifier = "win-x64",
    [switch]$SkipAcceptance,
    [string]$ReportPath = "C:\AI_STATION\projects\native_desktop\installer_acceptance\ai_station_installer_prototype_report.json"
)

$ErrorActionPreference = "Stop"

function ConvertTo-AbsolutePath {
    param([string]$PathValue)
    return [System.IO.Path]::GetFullPath($PathValue)
}

function Copy-DirectoryContents {
    param(
        [string]$Source,
        [string]$Destination
    )
    if (-not (Test-Path $Source)) {
        throw "Source directory not found: $Source"
    }
    if (Test-Path $Destination) {
        Remove-Item -LiteralPath $Destination -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path $Destination | Out-Null
    Copy-Item -Path (Join-Path $Source "*") -Destination $Destination -Recurse -Force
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
if ([string]::IsNullOrWhiteSpace($WorkRoot)) {
    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $WorkRoot = Join-Path ([System.IO.Path]::GetTempPath()) "ai_station_installer_prototype\$stamp"
}
$WorkRoot = ConvertTo-AbsolutePath $WorkRoot

$prototypeRoot = Join-Path $WorkRoot "AI_STATION_Desktop_Prototype"
$appDir = Join-Path $prototypeRoot "app"
$sidecarsDir = Join-Path $prototypeRoot "sidecars"
$docsDir = Join-Path $prototypeRoot "docs"
$acceptanceDir = Join-Path $prototypeRoot "acceptance"
$reportsDir = Join-Path $prototypeRoot "reports"

New-Item -ItemType Directory -Force -Path $prototypeRoot, $appDir, $sidecarsDir, $docsDir, $acceptanceDir, $reportsDir | Out-Null

$desktopProject = Join-Path $SourceRoot "apps\ai_station_desktop\AIStation.Desktop.csproj"
if (-not (Test-Path $desktopProject)) {
    throw "Desktop project not found: $desktopProject"
}

& dotnet publish $desktopProject -c $Configuration -r $RuntimeIdentifier --self-contained true -p:PublishSingleFile=false -o $appDir
if ($LASTEXITCODE -ne 0) {
    throw "dotnet publish failed with exit code $LASTEXITCODE"
}
$appExe = Join-Path $appDir "AIStation.Desktop.exe"
if (-not (Test-Path $appExe)) {
    throw "Published desktop executable not found: $appExe"
}

$semanticReportPath = Join-Path $SourceRoot "projects\native_desktop\filemind_semantic_runtime_spike\filemind_semantic_runtime_spike_report.json"
if (-not (Test-Path $semanticReportPath)) {
    $semanticBuild = Join-Path $SourceRoot "projects\native_desktop\filemind_semantic_runtime_spike\build-filemind-semantic-runtime.ps1"
    & powershell -NoProfile -ExecutionPolicy Bypass -File $semanticBuild
    if ($LASTEXITCODE -ne 0) {
        throw "FileMind semantic sidecar build failed with exit code $LASTEXITCODE"
    }
}
$semanticReport = Get-Content -LiteralPath $semanticReportPath -Raw | ConvertFrom-Json
if ($semanticReport.status -ne "ok") {
    throw "FileMind semantic runtime report is not ok: $semanticReportPath"
}
$filemindDist = [string]$semanticReport.packaging.dist_dir
$filemindStage = Join-Path $sidecarsDir "filemind"
Copy-DirectoryContents -Source $filemindDist -Destination $filemindStage
$filemindExe = Join-Path $filemindStage "filemind-api-sidecar-semantic.exe"
if (-not (Test-Path $filemindExe)) {
    throw "Staged FileMind semantic sidecar executable not found: $filemindExe"
}

$qdrantSource = Join-Path $SourceRoot "projects\native_desktop\qdrant_sidecar_spike\bin\qdrant.exe"
if (-not (Test-Path $qdrantSource)) {
    throw "Native Qdrant sidecar executable not found: $qdrantSource"
}
$qdrantStage = Join-Path $sidecarsDir "qdrant"
New-Item -ItemType Directory -Force -Path $qdrantStage | Out-Null
Copy-Item -LiteralPath $qdrantSource -Destination (Join-Path $qdrantStage "qdrant.exe") -Force

$ollamaReportPath = Join-Path $SourceRoot "projects\native_desktop\ollama_sidecar_spike\ollama_sidecar_spike_report.json"
$ollamaStage = Join-Path $sidecarsDir "ollama"
New-Item -ItemType Directory -Force -Path $ollamaStage | Out-Null
$ollamaMetadata = $null
if (Test-Path $ollamaReportPath) {
    $ollamaReport = Get-Content -LiteralPath $ollamaReportPath -Raw | ConvertFrom-Json
    $ollamaMetadata = $ollamaReport.official_release_metadata
}
$ollamaInstall = [ordered]@{
    mode = "documented_first_run_download"
    downloaded_in_this_prototype = $false
    reason = "The official standalone Windows archive is multi-GB; this prototype records exact asset metadata and keeps download user-visible."
    release_tag = $ollamaMetadata.release_tag
    asset_name = $ollamaMetadata.asset_name
    asset_url = $ollamaMetadata.asset_url
    digest = $ollamaMetadata.digest
    asset_size_bytes = $ollamaMetadata.asset_size_bytes
}
$ollamaInstall | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $ollamaStage "ollama_sidecar_manifest.json") -Encoding UTF8

$firstRunDownloads = @"
# First-run downloads

The prototype stages native Qdrant and the FileMind semantic sidecar locally.

Ollama remains a documented first-run download for this prototype:

- Mode: documented first-run download, not hidden startup download.
- Asset: $($ollamaInstall.asset_name)
- Release: $($ollamaInstall.release_tag)
- URL: $($ollamaInstall.asset_url)
- Digest: $($ollamaInstall.digest)

The FileMind embedding model is also a first-run setup item. The semantic
runtime self-test reports `setup_required` when the app-owned Hugging Face cache
is empty, and it must not download model blobs during installer smoke tests.
"@
$firstRunDownloads | Set-Content -LiteralPath (Join-Path $docsDir "FIRST_RUN_DOWNLOADS.md") -Encoding UTF8

$updateSigningPlan = @"
# Update and signing plan

Task: 178.12 installer prototype.

## Signing

1. Sign `AIStation.Desktop.exe` and native sidecar executables with an
   organization code-signing certificate before external distribution.
2. Verify Authenticode signatures during installer build and before update
   promotion.
3. Keep unsigned local prototypes marked internal-only.

## Updates

1. Publish versioned installer manifests with SHA-256 hashes for the GUI,
   FileMind sidecar, Qdrant sidecar, and Ollama standalone archive.
2. Download sidecar updates only after an explicit user-visible update prompt.
3. Stage updates into a new app-owned version directory, health-check them, then
   atomically switch the active version pointer.
4. Keep the previous version until the new version passes the local health gate
   so rollback is one click.

## Cutover rule

Normal desktop startup is native-only for the Qdrant sidecar. If the sidecar
needs rollback, use the native snapshot/config rollback evidence from the
cutover contract rather than a container fallback.
"@
$updateSigningPlan | Set-Content -LiteralPath (Join-Path $docsDir "UPDATE_SIGNING_PLAN.md") -Encoding UTF8

Copy-Item -LiteralPath (Join-Path $SourceRoot "projects\native_desktop\installer_acceptance\run-clean-user-acceptance.ps1") -Destination (Join-Path $acceptanceDir "run-clean-user-acceptance.ps1") -Force

$manifest = [ordered]@{
    product = "AI_STATION Desktop Prototype"
    task = "178.12"
    created_at = (Get-Date).ToString("o")
    install_root = $prototypeRoot
    app = [ordered]@{
        executable = "app/AIStation.Desktop.exe"
        publish_mode = "dotnet-self-contained"
        runtime_identifier = $RuntimeIdentifier
    }
    sidecars = [ordered]@{
        filemind = [ordered]@{
            executable = "sidecars/filemind/filemind-api-sidecar-semantic.exe"
            source_report = $semanticReportPath
            packaged_semantic_runtime = $true
        }
        qdrant = [ordered]@{
            executable = "sidecars/qdrant/qdrant.exe"
            source = $qdrantSource
        }
        ollama = $ollamaInstall
    }
    default_startup = [ordered]@{
        requires_external_container_runtime = $false
        requires_user_installed_python = $false
        requires_manual_path = $false
        native_qdrant_cutover = $true
    }
    docs = [ordered]@{
        first_run_downloads = "docs/FIRST_RUN_DOWNLOADS.md"
        update_signing_plan = "docs/UPDATE_SIGNING_PLAN.md"
    }
}
$manifestPath = Join-Path $prototypeRoot "installer-manifest.json"
$manifest | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

$acceptanceReportPath = Join-Path $SourceRoot "projects\native_desktop\installer_acceptance\clean_user_acceptance_report.json"
$acceptanceResult = $null
if (-not $SkipAcceptance) {
    $acceptanceScript = Join-Path $acceptanceDir "run-clean-user-acceptance.ps1"
    & powershell -NoProfile -ExecutionPolicy Bypass -File $acceptanceScript -InstallRoot $prototypeRoot -ReportPath $acceptanceReportPath
    if ($LASTEXITCODE -ne 0) {
        throw "Clean-user acceptance failed with exit code $LASTEXITCODE"
    }
    $acceptanceResult = Get-Content -LiteralPath $acceptanceReportPath -Raw | ConvertFrom-Json
}

$report = [ordered]@{
    status = if ($SkipAcceptance) { "built" } else { "ok" }
    created_at = (Get-Date).ToString("o")
    task = "178.12"
    work_root = $WorkRoot
    prototype_root = $prototypeRoot
    manifest = $manifestPath
    sizes_mb = [ordered]@{
        prototype = Get-DirectorySizeMb $prototypeRoot
        app = Get-DirectorySizeMb $appDir
        filemind_sidecar = Get-DirectorySizeMb $filemindStage
        qdrant_sidecar = Get-DirectorySizeMb $qdrantStage
    }
    staged = [ordered]@{
        app_executable = $appExe
        filemind_executable = $filemindExe
        qdrant_executable = Join-Path $qdrantStage "qdrant.exe"
        ollama_manifest = Join-Path $ollamaStage "ollama_sidecar_manifest.json"
    }
    acceptance = $acceptanceResult
}

$reportDir = Split-Path $ReportPath -Parent
New-Item -ItemType Directory -Force -Path $reportDir | Out-Null
$report | ConvertTo-Json -Depth 16 | Set-Content -LiteralPath $ReportPath -Encoding UTF8
$report | ConvertTo-Json -Depth 16
