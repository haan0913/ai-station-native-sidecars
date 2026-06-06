#requires -Version 5.1
[CmdletBinding()]
param(
    [int]$TimeoutSeconds = 15,
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$SidecarRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$QdrantExe = Join-Path $SidecarRoot 'bin\qdrant.exe'
$RunDir = Join-Path $SidecarRoot 'run'
$PidFile = Join-Path $RunDir 'qdrant.pid'
$ProcessInfoFile = Join-Path $RunDir 'qdrant-process.json'

if (-not (Test-Path -LiteralPath $PidFile -PathType Leaf)) {
    Write-Host 'No native Qdrant PID file found; nothing to stop.'
    exit 0
}

$pidText = (Get-Content -LiteralPath $PidFile -Raw).Trim()
[int]$PidValue = 0
if (-not [int]::TryParse($pidText, [ref]$PidValue)) {
    throw "Invalid PID file content: $PidFile"
}

$process = Get-Process -Id $PidValue -ErrorAction SilentlyContinue
if ($null -eq $process) {
    Remove-Item -LiteralPath $PidFile -Force
    if (Test-Path -LiteralPath $ProcessInfoFile) { Remove-Item -LiteralPath $ProcessInfoFile -Force }
    Write-Host "Removed stale native Qdrant PID file for PID $PidValue."
    exit 0
}

$expectedExe = (Resolve-Path -LiteralPath $QdrantExe).Path
$actualExe = $null
try { $actualExe = $process.Path } catch { $actualExe = $null }
if ($actualExe -and ((Resolve-Path -LiteralPath $actualExe).Path -ne $expectedExe) -and -not $Force) {
    throw "Refusing to stop PID $PidValue because it is not the app-owned Qdrant sidecar. actual=$actualExe expected=$expectedExe"
}

Stop-Process -Id $PidValue -ErrorAction Stop
$deadline = (Get-Date).AddSeconds([Math]::Max(1, $TimeoutSeconds))
while ((Get-Date) -lt $deadline) {
    $stillRunning = Get-Process -Id $PidValue -ErrorAction SilentlyContinue
    if ($null -eq $stillRunning) { break }
    Start-Sleep -Milliseconds 250
}

$stillRunning = Get-Process -Id $PidValue -ErrorAction SilentlyContinue
if ($null -ne $stillRunning) {
    if (-not $Force) { throw "Native Qdrant PID $PidValue did not exit within $TimeoutSeconds seconds. Re-run with -Force if this is the app-owned sidecar." }
    Stop-Process -Id $PidValue -Force -ErrorAction Stop
}

Remove-Item -LiteralPath $PidFile -Force -ErrorAction SilentlyContinue
if (Test-Path -LiteralPath $ProcessInfoFile) { Remove-Item -LiteralPath $ProcessInfoFile -Force }
Write-Host "Stopped native Qdrant sidecar PID $PidValue."
