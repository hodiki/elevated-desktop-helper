param(
  [Parameter(Position = 0, Mandatory = $true)]
  [ValidateSet('ping','status','launch','focus','click','type','stop')]
  [string]$Op,
  [ValidateSet('elevated','medium','auto')]
  [string]$Target = 'auto',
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
$productRoot = Join-Path $env:LOCALAPPDATA 'elevated-desktop-helper'
$targetMeta = @{
  elevated = @{
    Key = 'elevated'
    StatusPath = (Join-Path $productRoot 'status.json')
    Product = 'elevated-desktop-helper'
    Exe = 'ElevatedDesktopHelper.exe'
    Hint = 'Double-click ElevatedDesktopHelper.exe in Explorer and approve UAC, then retry. Do not Start-Process the helper from a tool.'
  }
  medium = @{
    Key = 'medium'
    StatusPath = (Join-Path $productRoot 'medium\status.json')
    Product = 'elevated-desktop-helper-medium'
    Exe = 'MediumDesktopHelper.exe'
    Hint = 'Double-click MediumDesktopHelper.exe in Explorer (no UAC expected), then retry. Do not Start-Process the helper from a tool.'
  }
}

function Read-HelperStatusFile([string]$StatusPath) {
  $last = $null
  for ($i = 0; $i -lt 6; $i++) {
    try {
      if (Test-Path -LiteralPath $StatusPath) {
        $raw = Get-Content -LiteralPath $StatusPath -Raw -Encoding UTF8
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
  throw "missing $StatusPath"
}

function Test-HelperReady($Meta) {
  $info = @{ Key = $Meta.Key; Ready = $false; Status = $null; Error = $null }
  try {
    $status = Read-HelperStatusFile $Meta.StatusPath
    $info.Status = $status
  } catch {
    $info.Error = $_.Exception.Message
    return $info
  }
  if ($status.product -and ($status.product -ne $Meta.Product)) {
    $info.Error = "unexpected product '$($status.product)' (expected $($Meta.Product))"
    return $info
  }
  if (-not $status.ready) {
    $info.Error = ("not ready: {0} {1}" -f $status.error, $status.message)
    return $info
  }
  try {
    $null = Get-Process -Id ([int]$status.pid) -ErrorAction Stop
  } catch {
    $info.Error = "stale status (pid $($status.pid) is gone)"
    return $info
  }
  $info.Ready = $true
  return $info
}

$selected = $null
if ($Target -eq 'auto') {
  $elev = Test-HelperReady $targetMeta.elevated
  $med = Test-HelperReady $targetMeta.medium
  if ($elev.Ready -and $med.Ready) {
    Write-Error "Both helpers appear ready (elevated pid $($elev.Status.pid), medium pid $($med.Status.pid)). Never run both at once. Stop one of them, or pass -Target elevated|medium."
    exit 6
  }
  if ($elev.Ready) { $selected = $elev }
  elseif ($med.Ready) { $selected = $med }
  else {
    Write-Error @"
Helper is not running or status.json could not be read.
  elevated: $($elev.Error)
  medium: $($med.Error)
Start one helper yourself: double-click ElevatedDesktopHelper.exe (approve UAC) or MediumDesktopHelper.exe (no UAC expected). Do not Start-Process either launcher from a tool. To send to a specific helper, pass -Target elevated|medium.
"@
    exit 2
  }
} else {
  $selected = Test-HelperReady $targetMeta[$Target]
  if (-not $selected.Ready) {
    $hint = $targetMeta[$Target].Hint
    Write-Error "Helper '$Target' is not running or not ready ($($selected.Error)). $hint"
    if ($selected.Status -and -not $selected.Status.ready) { exit 3 }
    exit 2
  }
}

$status = $selected.Status
$queueDir = $null
if ($status.queueDir) { $queueDir = [string]$status.queueDir }
if (-not $queueDir) {
  $queueDir = Join-Path (Split-Path -Parent $targetMeta[$selected.Key].StatusPath) 'queue'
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

Write-Error "Timed out waiting for helper response ($Op, target=$($selected.Key), ${TimeoutSeconds}s)."
exit 5
