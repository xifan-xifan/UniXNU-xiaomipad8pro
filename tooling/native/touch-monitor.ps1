# Watch the pointer from the tablet's own side until a touch stops reaching it, and keep the driver's newest words from that moment.
#
# The failure this is for: touch works, then stops, and only an owner's finger can tell. The driver reads frames at 120/s while the
# controller announces them and at a few a second at rest, so the serial log says whether the controller went quiet or the driver
# stopped decoding; the cursor says whether anything reached macOS. This keeps both, on one clock.
#
#   tooling/native/touch-monitor.ps1 -Seconds 180 -Serial logs\usb-console\ul45-cyc-com.log
#   tooling/native/touch-monitor.ps1 -Seconds 900 -Background          # outlives the shell that started it; poll the log it prints
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [int]$Seconds = 180, [string]$Serial = '',
      [string]$Out = '', [int]$StaleSeconds = 15, [switch]$Background)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$rel = 'logs\touch-monitor-' + (Get-Date -Format 'MMdd-HHmmss') + '.log'
if (-not $Out) { $Out = $rel }
if ($Background) {
  # A monitor started by a round has to outlive the shell that started it: a foreground watch died with its own exec call twice, and
  # then nothing was watching during the window the owner was asked to touch in. The detached one prints its log path and returns.
  $arglist = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'touch-monitor.ps1'),
               '-Board', $Board, '-SshPort', $SshPort, '-Seconds', $Seconds, '-Serial', $Serial,
               '-Out', $Out, '-StaleSeconds', $StaleSeconds)
  $p = Start-Process -FilePath 'powershell.exe' -ArgumentList $arglist -WindowStyle Hidden -PassThru
  ('detached pid ' + $p.Id + ', log ' + $Out)
  exit 0
}
# ssh wants a file it may write; NUL is not one on Windows, and a relative NUL created a file of that name in the checkout (which
# makes every recursive search under it fail with "the function is incorrect").
$KH = 'logs\usb-console\.known-hosts'
if (-not (Test-Path (Split-Path -Parent $KH))) { New-Item -ItemType Directory -Path (Split-Path -Parent $KH) | Out-Null }
if (-not (Test-Path $KH)) { New-Item -ItemType File -Path $KH | Out-Null }
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $Out -Value $line; $line }
function Board([string]$c) { ((& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$KH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) -join ' ') }
function Newest([string]$pattern) {
  if (-not $Serial -or -not (Test-Path $Serial)) { return 'no serial log given' }
  $m = Get-Content $Serial -Tail 400 -ErrorAction SilentlyContinue | Select-String -Pattern $pattern | Select-Object -Last 1
  if (-not $m) { return 'none in the last 400 lines' }
  $s = $m.Line.Trim(); if ($s.Length -gt 300) { $s = $s.Substring(0, 300) }
  return $s
}
L ('monitoring the pointer for ' + $Seconds + ' s, stale at ' + $StaleSeconds + ' s without movement')
$px = -1e9; $py = -1e9; $lastMove = Get-Date; $moved = 0; $declared = $false
$end = (Get-Date).AddSeconds($Seconds)
while ((Get-Date) -lt $end) {
  $t = Board '/usr/local/bin/piano-pointer once'
  if ($t -match 'cursor (-?[0-9.]+) (-?[0-9.]+) buttons left=(\d)') {
    $x = [double]$Matches[1]; $y = [double]$Matches[2]; $b = [int]$Matches[3]
    $dx = [Math]::Abs($x - $px); $dy = [Math]::Abs($y - $py)
    if ($px -lt -1e8 -or $dx -ge 1 -or $dy -ge 1) { $moved++; $lastMove = Get-Date }
    $px = $x; $py = $y
    L ('pos ' + $x + ' ' + $y + ' left=' + $b)
    # A read costs a whole ssh round trip, so counting two seconds per poll understated the wait by the size of the round trip
    # itself; the clock says how long the cursor really has not moved.
    $still = [math]::Round(((Get-Date) - $lastMove).TotalSeconds, 1)
    if (-not $declared -and $still -ge $StaleSeconds) {
      $declared = $true
      L ('STALE: the pointer has not moved for ' + $still + ' s; reads: ' + (Newest 'PianoTouch: frames at'))
      L ('STALE serial: ' + (Newest 'PianoTouch: idle:'))
      L ('STALE wake path: ' + (Newest 'display: the controller'))
    }
  } else {
    L ('no reading: ' + $t.Substring(0, [Math]::Min(120, $t.Length)))
  }
  Start-Sleep -Seconds 2
}
L ('done: ' + $moved + ' samples with movement out of the polls above')
