param(
  [Parameter(Position = 0, Mandatory = $true)]
  [ValidateSet('ping','status','launch','focus','click','type','stop')]
  [string]$Op,
  [string]$Path,
  [string[]]$Args,
  [string]$Title,
  [int]$X,
  [int]$Y,
  [string]$Text,
  [ValidateSet('sendinput','wmchar','both')]
  [string]$Mode = 'wmchar',
  [int]$TimeoutSeconds = 30
)

$ErrorActionPreference = 'Stop'
$dataDir = Join-Path $env:LOCALAPPDATA 'elevated-desktop-helper'
$statusPath = Join-Path $dataDir 'status.json'
$queueDir = Join-Path $dataDir 'queue'

function Read-HelperStatus {
  $last = $null
  for ($i = 0; $i -lt 6; $i++) {
    try {
      if (Test-Path -LiteralPath $statusPath) {
        $raw = Get-Content -LiteralPath $statusPath -Raw -Encoding UTF8
        if ($raw) {
          return ($raw | ConvertFrom-Json)
        }
      }
    } catch {
      $last = $_
    }
    Start-Sleep -Milliseconds 200
  }
  if ($last) { throw $last }
  throw "missing $statusPath"
}

try {
  $status = Read-HelperStatus
} catch {
  Write-Error "Helper is not running or status.json could not be read ($($_.Exception.Message)). Double-click ElevatedDesktopHelper.exe in Explorer and approve UAC, then retry."
  exit 2
}

if (-not $status.ready) {
  Write-Error ("Helper is not ready: {0} {1}" -f $status.error, $status.message)
  exit 3
}

try {
  $proc = Get-Process -Id ([int]$status.pid) -ErrorAction Stop
} catch {
  Write-Error "Helper status is stale (pid $($status.pid) is gone). Start the helper again."
  exit 2
}

$token = [guid]::NewGuid().ToString('N')
$cmd = @{ op = $Op; id = $token }
switch ($Op) {
  'launch' {
    if (-not $Path) { Write-Error 'launch requires -Path'; exit 1 }
    $cmd.path = $Path
    if ($Args) { $cmd.args = @($Args) }
  }
  'focus' {
    if (-not $Title) { Write-Error 'focus requires -Title'; exit 1 }
    $cmd.title = $Title
  }
  'click' {
    $cmd.x = $X
    $cmd.y = $Y
  }
  'type' {
    $cmd.text = $Text
    if ($Mode) { $cmd.mode = $Mode }
  }
}

New-Item -ItemType Directory -Force -Path $queueDir | Out-Null
$cmdPath = Join-Path $queueDir ("cmd-{0}.json" -f $token)
$resPath = Join-Path $queueDir ("res-{0}.json" -f $token)
($cmd | ConvertTo-Json -Compress -Depth 6) | Set-Content -Path $cmdPath -Encoding UTF8

$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while ((Get-Date) -lt $deadline) {
  if (Test-Path -LiteralPath $resPath) {
    $raw = Get-Content -LiteralPath $resPath -Raw -Encoding UTF8
    Remove-Item -LiteralPath $resPath -Force -ErrorAction SilentlyContinue
    Write-Output $raw
    $obj = $raw | ConvertFrom-Json
    if ($obj.ok) { exit 0 } else { exit 4 }
  }
  Start-Sleep -Milliseconds 150
}

Write-Error "Timed out waiting for helper response ($Op, ${TimeoutSeconds}s)."
exit 5
