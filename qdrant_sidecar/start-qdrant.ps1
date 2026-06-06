#requires -Version 5.1
[CmdletBinding()]
param(
    [int]$StartupTimeoutSeconds = 60,
    [switch]$NoWait
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$SidecarRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$QdrantExe = Join-Path $SidecarRoot 'bin\qdrant.exe'
$ConfigPath = Join-Path $SidecarRoot 'config.yaml'
$RunDir = Join-Path $SidecarRoot 'run'
$LogDir = Join-Path $SidecarRoot 'logs'
$PidFile = Join-Path $RunDir 'qdrant.pid'
$ProcessInfoFile = Join-Path $RunDir 'qdrant-process.json'
$ReadyUrl = 'http://127.0.0.1:6333/readyz'

function Test-TcpPort {
    param([string]$HostName, [int]$Port)
    $client = [System.Net.Sockets.TcpClient]::new()
    try {
        $async = $client.BeginConnect($HostName, $Port, $null, $null)
        if (-not $async.AsyncWaitHandle.WaitOne(500, $false)) { return $false }
        $client.EndConnect($async)
        return $true
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

if (-not (Test-Path -LiteralPath $QdrantExe -PathType Leaf)) {
    throw "Native Qdrant executable not found: $QdrantExe"
}
if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
    throw "Native Qdrant config not found: $ConfigPath"
}

New-Item -ItemType Directory -Path $RunDir, $LogDir -Force | Out-Null

if (Test-TcpPort -HostName '127.0.0.1' -Port 6333) {
    Write-Host 'A listener is already present on 127.0.0.1:6333; native Qdrant start skipped to avoid a duplicate listener.'
    exit 0
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$stdoutLog = Join-Path $LogDir "qdrant-$stamp-stdout.log"
$stderrLog = Join-Path $LogDir "qdrant-$stamp-stderr.log"
$arguments = @('--config-path', $ConfigPath, '--disable-telemetry')
$process = Start-Process -FilePath $QdrantExe -ArgumentList $arguments -WorkingDirectory $SidecarRoot -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdoutLog -RedirectStandardError $stderrLog

Set-Content -LiteralPath $PidFile -Value ([string]$process.Id) -Encoding utf8
[ordered]@{
    pid = $process.Id
    executable = $QdrantExe
    config = $ConfigPath
    ready_url = $ReadyUrl
    stdout_log = $stdoutLog
    stderr_log = $stderrLog
    started_at = (Get-Date).ToString('o')
} | ConvertTo-Json | Set-Content -LiteralPath $ProcessInfoFile -Encoding utf8

if ($NoWait) {
    Write-Host "Started native Qdrant sidecar PID $($process.Id); readiness wait skipped."
    exit 0
}

$deadline = (Get-Date).AddSeconds([Math]::Max(1, $StartupTimeoutSeconds))
$lastError = $null
while ((Get-Date) -lt $deadline) {
    if ($process.HasExited) {
        throw "Native Qdrant exited early with code $($process.ExitCode). See $stderrLog"
    }
    try {
        $response = Invoke-WebRequest -Uri $ReadyUrl -UseBasicParsing -TimeoutSec 2
        if ($response.StatusCode -eq 200) {
            Write-Host "Native Qdrant sidecar is ready at $ReadyUrl (PID $($process.Id))."
            exit 0
        }
        $lastError = "HTTP $($response.StatusCode)"
    } catch {
        $lastError = $_.Exception.Message
    }
    Start-Sleep -Seconds 1
}

throw "Native Qdrant did not become ready at $ReadyUrl within $StartupTimeoutSeconds seconds. Last error: $lastError. See $stderrLog"
