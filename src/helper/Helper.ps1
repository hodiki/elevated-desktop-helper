# 提权桌面助手 (elevated-desktop-helper): High or Medium job-external helper.
# Allowlisted ops only: ping, status, launch, focus, click, type, stop.
# Command protocol 1.1. -Mode elevated|medium selects integrity checks, data directory, and banner.
param(
  [ValidateSet('elevated','medium')]
  [string]$Mode = 'elevated'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$script:Mode = $Mode.ToLowerInvariant()
$script:Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:ProductRoot = Join-Path $env:LOCALAPPDATA 'elevated-desktop-helper'
$script:Running = $true
$script:Protocol = '1.1'

if ($script:Mode -eq 'medium') {
  $script:DataDir = Join-Path $script:ProductRoot 'medium'
  $script:Product = 'elevated-desktop-helper-medium'
  $script:DisplayName = '中完整性桌面助手'
} else {
  $script:DataDir = $script:ProductRoot
  $script:Product = 'elevated-desktop-helper'
  $script:DisplayName = '提权桌面助手'
}

$script:QueueDir = Join-Path $script:DataDir 'queue'
$script:StatusPath = Join-Path $script:DataDir 'status.json'
$script:LogPath = Join-Path $script:DataDir 'helper.log'

New-Item -ItemType Directory -Force -Path $script:DataDir, $script:QueueDir | Out-Null

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public class HostNative {
  public const uint MOUSEEVENTF_MOVE = 0x0001;
  public const uint MOUSEEVENTF_LEFTDOWN = 0x0002;
  public const uint MOUSEEVENTF_LEFTUP = 0x0004;
  public const uint MOUSEEVENTF_ABSOLUTE = 0x8000;
  public const uint KEYEVENTF_UNICODE = 0x0004;
  public const uint KEYEVENTF_KEYUP = 0x0002;
  public const uint INPUT_MOUSE = 0;
  public const uint INPUT_KEYBOARD = 1;
  public const int SW_RESTORE = 9;

  [StructLayout(LayoutKind.Sequential)]
  public struct INPUT {
    public uint type;
    public ushort wVk;
    public ushort wScan;
    public uint dwFlags;
    public uint time;
    public IntPtr dwExtraInfo;
    public int dx;
    public int dy;
    public uint mouseData;
    public uint mouseFlags;
    public int pad;
  }

  // Compact custom layout handled in helper methods below via SendInput overloads.

  [DllImport("kernel32.dll")] public static extern IntPtr GetCurrentProcess();
  [DllImport("kernel32.dll", SetLastError=true)] public static extern bool IsProcessInJob(IntPtr process, IntPtr job, out bool result);
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool QueryInformationJobObject(IntPtr job, int infoClass, ref JOBOBJECT_EXTENDED_LIMIT_INFORMATION info, int cb, out int ret);

  public const int JobObjectExtendedLimitInformation = 9;
  public const uint JOB_OBJECT_LIMIT_BREAKAWAY_OK = 0x0800;
  public const uint JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK = 0x1000;
  public const uint JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = 0x2000;

  [StructLayout(LayoutKind.Sequential)]
  public struct JOBOBJECT_BASIC_LIMIT_INFORMATION {
    public long PerProcessUserTimeLimit;
    public long PerJobUserTimeLimit;
    public uint LimitFlags;
    public uint Padding1;
    public UIntPtr MinimumWorkingSetSize;
    public UIntPtr MaximumWorkingSetSize;
    public uint ActiveProcessLimit;
    public uint Padding2;
    public UIntPtr Affinity;
    public uint PriorityClass;
    public uint SchedulingClass;
  }

  [StructLayout(LayoutKind.Sequential)]
  public struct IO_COUNTERS {
    public ulong ReadOperationCount;
    public ulong WriteOperationCount;
    public ulong OtherOperationCount;
    public ulong ReadTransferCount;
    public ulong WriteTransferCount;
    public ulong OtherTransferCount;
  }

  [StructLayout(LayoutKind.Sequential)]
  public struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION {
    public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation;
    public IO_COUNTERS IoInfo;
    public UIntPtr ProcessMemoryLimit;
    public UIntPtr JobMemoryLimit;
    public UIntPtr PeakProcessMemoryUsed;
    public UIntPtr PeakJobMemoryUsed;
  }

  public class JobQueryResult {
    public bool InJob;
    public bool QueryOk;
    public uint LimitFlags;
    public bool KillOnJobClose;
    public bool BreakawayOk;
    public bool SilentBreakawayOk;
    public string Method;
    public int JobHandleCount;
  }

  public static JobQueryResult QueryCurrentJob() {
    var r = new JobQueryResult();
    r.Method = "none";
    bool inJob = false;
    IsProcessInJob(GetCurrentProcess(), IntPtr.Zero, out inJob);
    r.InJob = inJob;
    if (!inJob) {
      r.QueryOk = true;
      r.Method = "not_in_job";
      return r;
    }
    int found = 0;
    uint flagsAcc = 0;
    bool kill = false, brk = false, sbrk = false;
    int size = Marshal.SizeOf(typeof(JOBOBJECT_EXTENDED_LIMIT_INFORMATION));
    for (int i = 4; i <= 0x20000; i += 4) {
      var info = new JOBOBJECT_EXTENDED_LIMIT_INFORMATION();
      int ret = 0;
      if (QueryInformationJobObject(new IntPtr(i), JobObjectExtendedLimitInformation, ref info, size, out ret)) {
        found++;
        uint f = info.BasicLimitInformation.LimitFlags;
        flagsAcc |= f;
        if ((f & JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE) != 0) kill = true;
        if ((f & JOB_OBJECT_LIMIT_BREAKAWAY_OK) != 0) brk = true;
        if ((f & JOB_OBJECT_LIMIT_SILENT_BREAKAWAY_OK) != 0) sbrk = true;
      }
    }
    if (found > 0) {
      r.QueryOk = true;
      r.Method = "handle_scan";
      r.LimitFlags = flagsAcc;
      r.KillOnJobClose = kill;
      r.BreakawayOk = brk;
      r.SilentBreakawayOk = sbrk;
      r.JobHandleCount = found;
      return r;
    }
    r.Method = "unqueried";
    return r;
  }
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint dx, uint dy, uint data, IntPtr extra);
  [DllImport("user32.dll", SetLastError=true)] public static extern uint SendInput(uint n, ref KEYBDINPUTEX p, int size);
  [DllImport("user32.dll")] public static extern bool GetGUIThreadInfo(uint idThread, ref GUITHREADINFO info);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);
  public const uint WM_CHAR = 0x0102;

  [StructLayout(LayoutKind.Sequential)]
  public struct RECT {
    public int Left;
    public int Top;
    public int Right;
    public int Bottom;
  }

  [StructLayout(LayoutKind.Sequential)]
  public struct GUITHREADINFO {
    public int cbSize;
    public int flags;
    public IntPtr hwndActive;
    public IntPtr hwndFocus;
    public IntPtr hwndCapture;
    public IntPtr hwndMenuOwner;
    public IntPtr hwndMoveSize;
    public IntPtr hwndCaret;
    public RECT caret;
  }

  public static uint SendUnicodeChar(char ch, bool keyUp) {
    var inp = new KEYBDINPUTEX();
    inp.type = 1;
    inp.wScan = ch;
    inp.dwFlags = keyUp ? 0x0006u : 0x0004u;
    return SendInput(1, ref inp, Marshal.SizeOf(typeof(KEYBDINPUTEX)));
  }

  public static int SendUnicodeText(string text, out int lastError, out uint lastSent) {
    lastError = 0;
    lastSent = 0;
    int n = 0;
    if (text == null) text = "";
    foreach (char ch in text) {
      lastSent = SendUnicodeChar(ch, false);
      if (lastSent != 1) { lastError = Marshal.GetLastWin32Error(); return n; }
      lastSent = SendUnicodeChar(ch, true);
      if (lastSent != 1) { lastError = Marshal.GetLastWin32Error(); return n; }
      n++;
    }
    return n;
  }

  public static int PostCharsToFocus(string text, out long focusHwnd, out long fgHwnd) {
    focusHwnd = 0;
    fgHwnd = 0;
    if (text == null) text = "";
    IntPtr fg = GetForegroundWindow();
    fgHwnd = fg.ToInt64();
    uint procId = 0;
    uint tid = GetWindowThreadProcessId(fg, out procId);
    var gi = new GUITHREADINFO();
    gi.cbSize = Marshal.SizeOf(typeof(GUITHREADINFO));
    if (!GetGUIThreadInfo(tid, ref gi)) return -1;
    IntPtr target = gi.hwndFocus != IntPtr.Zero ? gi.hwndFocus : fg;
    focusHwnd = target.ToInt64();
    int n = 0;
    foreach (char ch in text) {
      if (!PostMessage(target, WM_CHAR, new IntPtr(ch), IntPtr.Zero)) return n;
      n++;
    }
    return n;
  }
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lp, int nMax);
  [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);
  [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr insertAfter, int X, int Y, int cx, int cy, uint flags);
  [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr hWnd);
  public const uint SWP_NOSIZE = 0x0001;
  public const uint SWP_NOMOVE = 0x0002;
  public const uint SWP_SHOWWINDOW = 0x0040;

  public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

  [StructLayout(LayoutKind.Explicit, Size = 40)]
  public struct KEYBDINPUTEX {
    [FieldOffset(0)] public uint type;
    [FieldOffset(8)] public ushort wVk;
    [FieldOffset(10)] public ushort wScan;
    [FieldOffset(12)] public uint dwFlags;
    [FieldOffset(16)] public uint time;
    [FieldOffset(24)] public IntPtr dwExtraInfo;
  }

  public static IntPtr HwndTopMost { get { return new IntPtr(-1); } }
  public static IntPtr HwndNoTopMost { get { return new IntPtr(-2); } }

  public static bool RaiseWindow(IntPtr hWnd) {
    bool top = SetWindowPos(hWnd, HwndTopMost, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
    bool notTop = SetWindowPos(hWnd, HwndNoTopMost, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
    bool bring = BringWindowToTop(hWnd);
    return top || notTop || bring;
  }

  public static uint SendVk(ushort vk, bool keyUp) {
    var inp = new KEYBDINPUTEX();
    inp.type = 1;
    inp.wVk = vk;
    inp.dwFlags = keyUp ? KEYEVENTF_KEYUP : 0;
    return SendInput(1, ref inp, Marshal.SizeOf(typeof(KEYBDINPUTEX)));
  }
}
"@

function Write-HostLog([string]$Message) {
  $line = '{0} {1}' -f (Get-Date -Format 'o'), $Message
  Add-Content -Path $script:LogPath -Value $line -Encoding UTF8
}

function Get-IntegrityLevel {
  $ident = [Security.Principal.WindowsIdentity]::GetCurrent()
  $il = 'unknown'
  foreach ($g in $ident.Groups) {
    switch ($g.Value) {
      'S-1-16-4096'  { $il = 'Low' }
      'S-1-16-8192'  { $il = 'Medium' }
      'S-1-16-8448'  { $il = 'MediumPlus' }
      'S-1-16-12288' { $il = 'High' }
      'S-1-16-16384' { $il = 'System' }
    }
  }
  if ($il -eq 'unknown') {
    $who = & whoami /groups 2>$null | Out-String
    if ($who -match 'S-1-16-12288') { $il = 'High' }
    elseif ($who -match 'S-1-16-16384') { $il = 'System' }
    elseif ($who -match 'S-1-16-8448') { $il = 'MediumPlus' }
    elseif ($who -match 'S-1-16-8192') { $il = 'Medium' }
    elseif ($who -match 'S-1-16-4096') { $il = 'Low' }
  }
  return $il
}

function Get-JobInfo {
  return [HostNative]::QueryCurrentJob()
}

function Test-InJob {
  return [bool]((Get-JobInfo).InJob)
}

function Get-StatusObject([string]$ErrorCode, [string]$ErrorMessage) {
  $ident = [Security.Principal.WindowsIdentity]::GetCurrent()
  $prin = New-Object Security.Principal.WindowsPrincipal($ident)
  $job = Get-JobInfo
  $obj = [ordered]@{
    product         = $script:Product
    name            = $script:DisplayName
    mode            = $script:Mode
    protocol        = $script:Protocol
    pid             = $PID
    user            = $ident.Name
    integrity       = Get-IntegrityLevel
    isAdmin         = [bool]$prin.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    inJob           = [bool]$job.InJob
    killOnJobClose  = $(if ($job.QueryOk) { [bool]$job.KillOnJobClose } else { $null })
    jobFlags        = $job.LimitFlags
    jobQuery        = $job.Method
    sessionId       = (Get-Process -Id $PID).SessionId
    startedAt       = $script:StartedAt
    updatedAt       = (Get-Date).ToString('o')
    queueDir        = $script:QueueDir
    statusPath      = $script:StatusPath
    root            = $script:Root
    ops             = @('ping','status','launch','focus','click','type','stop')
  }
  if ($ErrorCode) {
    $obj.error = $ErrorCode
    $obj.message = $ErrorMessage
    $obj.ready = $false
  } else {
    $obj.ready = $true
  }
  return $obj
}

function Write-StatusFile([string]$ErrorCode, [string]$ErrorMessage) {
  $json = (Get-StatusObject -ErrorCode $ErrorCode -ErrorMessage $ErrorMessage) | ConvertTo-Json -Depth 4
  $tmp = $script:StatusPath + '.tmp'
  Set-Content -Path $tmp -Value $json -Encoding UTF8
  Move-Item -Force -Path $tmp -Destination $script:StatusPath
}

function ConvertTo-Hashtable($obj) {
  if ($null -eq $obj) { return @{} }
  if ($obj -is [hashtable]) { return $obj }
  $ht = @{}
  foreach ($p in $obj.PSObject.Properties) { $ht[$p.Name] = $p.Value }
  return $ht
}

function Get-CmdValue($cmd, [string]$Name) {
  if ($null -eq $cmd) { return $null }
  if ($cmd -is [hashtable]) {
    foreach ($k in @($Name, $Name.ToLower(), $Name.ToUpper())) {
      if ($cmd.ContainsKey($k)) { return $cmd[$k] }
    }
    return $null
  }
  return $cmd.$Name
}

function Get-WindowByTitle([string]$Title) {
  $script:FoundHwnd = [IntPtr]::Zero
  $script:FoundTitle = ''
  $needle = $Title
  $cb = [HostNative+EnumWindowsProc]{
    param([IntPtr]$hWnd, [IntPtr]$lParam)
    if (-not [HostNative]::IsWindowVisible($hWnd)) { return $true }
    $sb = New-Object System.Text.StringBuilder 512
    [void][HostNative]::GetWindowText($hWnd, $sb, $sb.Capacity)
    $t = $sb.ToString()
    if ($t -and ($t -eq $needle)) {
      $script:FoundHwnd = $hWnd
      $script:FoundTitle = $t
      return $false
    }
    return $true
  }
  [void][HostNative]::EnumWindows($cb, [IntPtr]::Zero)
  return @{ Handle = $script:FoundHwnd; Title = $script:FoundTitle }
}

function Invoke-Focus([string]$Title) {
  $w = Get-WindowByTitle $Title
  if ($w.Handle -eq [IntPtr]::Zero) {
    return @{ ok = $false; error = 'window_not_found'; title = $Title }
  }
  $hwnd = $w.Handle
  if ([HostNative]::IsIconic($hwnd)) {
    [void][HostNative]::ShowWindow($hwnd, 9)
  }
  $raised = [HostNative]::RaiseWindow($hwnd)
  $fg = [HostNative]::GetForegroundWindow()
  $fgPid = 0
  $fgTid = [HostNative]::GetWindowThreadProcessId($fg, [ref]$fgPid)
  $curTid = [HostNative]::GetCurrentThreadId()
  if ($fgTid -ne $curTid) {
    [void][HostNative]::AttachThreadInput($curTid, $fgTid, $true)
  }
  $ok = [HostNative]::SetForegroundWindow($hwnd)
  if ($fgTid -ne $curTid) {
    [void][HostNative]::AttachThreadInput($curTid, $fgTid, $false)
  }
  Start-Sleep -Milliseconds 120
  $now = [HostNative]::GetForegroundWindow()
  $usedAlt = $false
  if ($now -ne $hwnd) {
    $usedAlt = $true
    try {
      [void][HostNative]::SendVk(0x12, $false)
      $ok = [HostNative]::SetForegroundWindow($hwnd)
    } finally {
      [void][HostNative]::SendVk(0x12, $true)
    }
    Start-Sleep -Milliseconds 120
    $now = [HostNative]::GetForegroundWindow()
  }
  $winPid = 0
  [void][HostNative]::GetWindowThreadProcessId($hwnd, [ref]$winPid)
  return @{
    ok = [bool]$ok
    handle = $hwnd.ToInt64()
    title = $w.Title
    pid = $winPid
    foreground = ($now -eq $hwnd)
    raised = [bool]$raised
    altPulse = [bool]$usedAlt
  }
}

function Invoke-Click([int]$X, [int]$Y) {
  if (-not [HostNative]::SetCursorPos($X, $Y)) {
    return @{ ok = $false; error = 'set_cursor_failed'; x = $X; y = $Y }
  }
  Start-Sleep -Milliseconds 30
  [HostNative]::mouse_event(0x0002, 0, 0, 0, [IntPtr]::Zero)
  Start-Sleep -Milliseconds 30
  [HostNative]::mouse_event(0x0004, 0, 0, 0, [IntPtr]::Zero)
  return @{ ok = $true; x = $X; y = $Y }
}

function Invoke-TypeText([string]$Text, [string]$Mode = 'wmchar') {
  if ($null -eq $Text) { $Text = '' }
  if ([string]::IsNullOrWhiteSpace($Mode)) { $Mode = 'wmchar' }
  $Mode = $Mode.ToLowerInvariant()
  if ($Mode -notin @('sendinput','wmchar','both')) { $Mode = 'wmchar' }
  $size = [Runtime.InteropServices.Marshal]::SizeOf([type][HostNative+KEYBDINPUTEX])
  $lastError = 0
  $lastSent = [uint32]0
  $sent = 0
  $posted = 0
  $focusHwnd = [int64]0
  $fgHwnd = [int64]0
  if ($Mode -eq 'sendinput' -or $Mode -eq 'both') {
    $sent = [HostNative]::SendUnicodeText($Text, [ref]$lastError, [ref]$lastSent)
  }
  if ($Mode -eq 'wmchar' -or $Mode -eq 'both') {
    $posted = [HostNative]::PostCharsToFocus($Text, [ref]$focusHwnd, [ref]$fgHwnd)
  }
  if ($Mode -eq 'sendinput') {
    $ok = ($sent -eq $Text.Length)
  } elseif ($Mode -eq 'wmchar') {
    $ok = ($posted -eq $Text.Length)
  } else {
    $ok = ($sent -eq $Text.Length) -or ($posted -eq $Text.Length)
  }
  return @{
    ok = [bool]$ok
    mode = $Mode
    length = $Text.Length
    size = $size
    sendInputSent = $sent
    sendInputLast = $lastSent
    sendInputError = $lastError
    wmCharPosted = $posted
    focusHwnd = $focusHwnd
    fgHwnd = $fgHwnd
  }
}

$script:LaunchBlock = @(
  'cmd.exe','powershell.exe','pwsh.exe','wscript.exe','cscript.exe','mshta.exe',
  'rundll32.exe','regsvr32.exe','reg.exe','msiexec.exe','bitsadmin.exe',
  'certutil.exe','wsl.exe','bash.exe','schtasks.exe','mmcex.exe','mmc.exe',
  'cmdlet.exe'
)

function Invoke-Launch([string]$Path, $Args) {
  if ([string]::IsNullOrWhiteSpace($Path)) {
    return @{ ok = $false; error = 'path_required' }
  }
  $full = [IO.Path]::GetFullPath($Path)
  if (-not $full.EndsWith('.exe', [StringComparison]::OrdinalIgnoreCase)) {
    return @{ ok = $false; error = 'exe_only'; path = $full }
  }
  if (-not (Test-Path -LiteralPath $full)) {
    return @{ ok = $false; error = 'not_found'; path = $full }
  }
  $name = [IO.Path]::GetFileName($full)
  foreach ($b in $script:LaunchBlock) {
    if ($name -eq $b) {
      return @{ ok = $false; error = 'blocked_executable'; path = $full }
    }
  }
  $argList = @()
  if ($Args) {
    if ($Args -is [string]) {
      return @{ ok = $false; error = 'args_must_be_array' }
    }
    foreach ($a in @($Args)) { $argList += [string]$a }
  }
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $full
  $psi.UseShellExecute = $false
  $psi.WorkingDirectory = [IO.Path]::GetDirectoryName($full)
  if ($argList.Count -gt 0) {
    $psi.Arguments = ($argList | ForEach-Object {
      if ($_ -match '[\s"]') { '"' + ($_ -replace '"','\"') + '"' } else { $_ }
    }) -join ' '
  }
  $proc = [Diagnostics.Process]::Start($psi)
  if ($null -eq $proc) {
    return @{ ok = $false; error = 'start_failed'; path = $full }
  }
  Start-Sleep -Milliseconds 200
  $alive = -not $proc.HasExited
  return @{
    ok = $true
    pid = $proc.Id
    path = $full
    alive = $alive
    exitCode = $(if ($alive) { $null } else { $proc.ExitCode })
  }
}

function Invoke-HostCommand($Cmd) {
  $op = [string](Get-CmdValue $Cmd 'op')
  switch ($op) {
    'ping'   { return @{ ok = $true; pong = $true; pid = $PID } }
    'status' { return @{ ok = $true; status = (Get-StatusObject) } }
    'launch' { return (Invoke-Launch -Path ([string](Get-CmdValue $Cmd 'path')) -Args (Get-CmdValue $Cmd 'args')) }
    'focus'  { return (Invoke-Focus -Title ([string](Get-CmdValue $Cmd 'title'))) }
    'click'  { return (Invoke-Click -X ([int](Get-CmdValue $Cmd 'x')) -Y ([int](Get-CmdValue $Cmd 'y'))) }
    'type'   {
      $typeMode = [string](Get-CmdValue $Cmd 'mode')
      if ([string]::IsNullOrWhiteSpace($typeMode)) { $typeMode = 'wmchar' }
      return (Invoke-TypeText -Text ([string](Get-CmdValue $Cmd 'text')) -Mode $typeMode)
    }
    'stop'   {
      $script:Running = $false
      return @{ ok = $true; stopping = $true }
    }
    default { return @{ ok = $false; error = 'unknown_op'; op = $op } }
  }
}

function Remove-StatusFile {
  if (Test-Path -LiteralPath $script:StatusPath) {
    Remove-Item -LiteralPath $script:StatusPath -Force -ErrorAction SilentlyContinue
  }
}

$Host.UI.RawUI.WindowTitle = $script:DisplayName
$script:StartedAt = (Get-Date).ToString('o')

function Write-UserBanner([string]$StatusLine, [string]$ErrorMessage) {
  Write-Host '========================================'
  Write-Host $script:DisplayName
  Write-Host '========================================'
  if ($script:Mode -eq 'medium') {
    Write-Host '这是你自己启动的中完整性（Medium）桌面助手，用来在自动化工具进程之外保持会话，协助操作普通（非管理员）窗口。'
  } else {
    Write-Host '这是你自己启动的提权桌面助手，用来协助操作需要管理员权限的窗口。'
  }
  Write-Host '请保持本窗口开着；不要在这个窗口里打字。'
  Write-Host '关掉本窗口，或向助手发送 stop，就会退出。'
  Write-Host $StatusLine
  if ($ErrorMessage) {
    Write-Host $ErrorMessage
    Write-Host '按 Enter 关闭。'
  }
}

$integrity = Get-IntegrityLevel
$job = Get-JobInfo
$inJob = [bool]$job.InJob
$ident = [Security.Principal.WindowsIdentity]::GetCurrent()
$prin = New-Object Security.Principal.WindowsPrincipal($ident)
$isAdmin = $prin.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if ($script:Mode -eq 'medium') {
  $isMedium = ($integrity -eq 'Medium' -or $integrity -eq 'MediumPlus')
  if ($isAdmin -or -not $isMedium) {
    $msg = "未能以中完整性运行（完整性=$integrity，管理员=$isAdmin）。本助手不应以管理员或高完整性启动，也不应弹出 UAC。请关闭本窗口，在资源管理器中双击 MediumDesktopHelper.exe（一般不会出现 UAC），不要选择「以管理员身份运行」。"
    Write-HostLog $msg
    Write-StatusFile -ErrorCode 'not_medium' -ErrorMessage $msg
    Write-UserBanner -StatusLine '状态：未能启动。' -ErrorMessage $msg
    [void][Console]::ReadLine()
    Remove-StatusFile
    exit 2
  }
} else {
  if (-not $isAdmin -or $integrity -ne 'High') {
    $msg = "未能以管理员高完整性运行（完整性=$integrity，管理员=$isAdmin）。请关闭本窗口，在资源管理器中双击 ElevatedDesktopHelper.exe，并在 UAC 中选择「是」。"
    Write-HostLog $msg
    Write-StatusFile -ErrorCode 'not_elevated' -ErrorMessage $msg
    Write-UserBanner -StatusLine '状态：未能启动。' -ErrorMessage $msg
    [void][Console]::ReadLine()
    Remove-StatusFile
    exit 2
  }
}

if ($job.QueryOk -and $job.KillOnJobClose) {
  $exeHint = $(if ($script:Mode -eq 'medium') { 'MediumDesktopHelper.exe' } else { 'ElevatedDesktopHelper.exe' })
  $msg = "当前进程受到「作业结束时终止」限制，不能作为常驻助手。请不要从自动化工具里拉起，改在资源管理器中双击 $exeHint。"
  Write-HostLog $msg
  Write-StatusFile -ErrorCode 'in_job_kill_on_close' -ErrorMessage $msg
  Write-UserBanner -StatusLine '状态：未能启动。' -ErrorMessage $msg
  [void][Console]::ReadLine()
  Remove-StatusFile
  exit 3
}

Get-ChildItem -Path $script:QueueDir -Filter 'cmd-*.json' -ErrorAction SilentlyContinue | Remove-Item -Force
Write-StatusFile
Write-HostLog ("Ready. pid={0} integrity={1} inJob={2} killOnJobClose={3} jobQuery={4} jobFlags=0x{5:X} queue={6}" -f $PID, $integrity, $inJob, $job.KillOnJobClose, $job.Method, [int]$job.LimitFlags, $script:QueueDir)
if ($script:Mode -eq 'medium') {
  Write-UserBanner -StatusLine ("状态：已就绪，非管理员，完整性 {0}，进程 PID {1}" -f $integrity, $PID) -ErrorMessage ''
} else {
  Write-UserBanner -StatusLine ("状态：已就绪，管理员权限，完整性 {0}，进程 PID {1}" -f $integrity, $PID) -ErrorMessage ''
}

$lastStatus = Get-Date
try {
  while ($script:Running) {
    $files = @(Get-ChildItem -Path $script:QueueDir -Filter 'cmd-*.json' -ErrorAction SilentlyContinue | Sort-Object Name)
    foreach ($f in $files) {
      $token = $f.BaseName
      if ($token.StartsWith('cmd-')) { $token = $token.Substring(4) }
      $resPath = Join-Path $script:QueueDir ("res-{0}.json" -f $token)
      try {
        $raw = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8
        Remove-Item -LiteralPath $f.FullName -Force
        $cmd = ConvertTo-Hashtable ($raw | ConvertFrom-Json)
        if (-not (Get-CmdValue $cmd 'op')) {
          $result = @{ ok = $false; error = 'missing_op' }
        } else {
          $result = Invoke-HostCommand $cmd
        }
      } catch {
        $result = @{ ok = $false; error = 'exception'; message = $_.Exception.Message }
        Write-HostLog ("Command failed: " + $_.Exception.Message)
      }
      $result.token = $token
      $result.at = (Get-Date).ToString('o')
      $opName = '?'
      try { $opName = [string](Get-CmdValue $cmd 'op') } catch { }
      ($result | ConvertTo-Json -Depth 8) | Set-Content -Path $resPath -Encoding UTF8
      Write-HostLog ("op={0} ok={1}" -f $opName, $result.ok)
    }
    if (((Get-Date) - $lastStatus).TotalSeconds -ge 2) {
      Write-StatusFile
      $lastStatus = Get-Date
    }
    Start-Sleep -Milliseconds 200
  }
} finally {
  Write-HostLog 'Stopping.'
  Write-Host ($script:DisplayName + '已退出。')
  Remove-StatusFile
}
