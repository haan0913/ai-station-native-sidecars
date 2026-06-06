#requires -Version 5.1
[CmdletBinding()]
param(
    [int]$TimeoutSeconds = 2,
    [switch]$Json
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$SidecarRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$QdrantExe = Join-Path $SidecarRoot 'bin\qdrant.exe'
$ConfigPath = Join-Path $SidecarRoot 'config.yaml'
$StoragePath = Join-Path $SidecarRoot 'storage'
$PidFile = Join-Path $SidecarRoot 'run\qdrant.pid'
$ReadyUrl = 'http://127.0.0.1:6333/readyz'

$result = [ordered]@{
    executable_exists = Test-Path -LiteralPath $QdrantExe -PathType Leaf
    config_exists = Test-Path -LiteralPath $ConfigPath -PathType Leaf
    storage_exists = Test-Path -LiteralPath $StoragePath -PathType Container
    pid_file_exists = Test-Path -LiteralPath $PidFile -PathType Leaf
    ready_url = $ReadyUrl
    ready = $false
    status_code = $null
    error = $null
}

try {
    $response = Invoke-WebRequest -Uri $ReadyUrl -UseBasicParsing -TimeoutSec $TimeoutSeconds
    $result.status_code = $response.StatusCode
    $result.ready = ($response.StatusCode -eq 200)
} catch {
    $result.error = $_.Exception.Message
}

if ($Json) {
    $result | ConvertTo-Json -Depth 3
} else {
    $result.GetEnumerator() | ForEach-Object { "{0}: {1}" -f $_.Key, $_.Value }
}

if (-not $result.ready) { exit 1 }
