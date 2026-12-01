# Watch the pointer from the tablet's own side until a touch stops reaching it, and keep the driver's newest words from that moment.
#
# The failure this is for: touch works, then stops, and only an owner's finger can tell. The driver reads frames at 120/s while the
# controller announces them and at a few a second at rest, so the serial log says whether the controller went quiet or the driver
# stopped decoding; the cursor says whether anything reached macOS. This keeps both, on one clock.
#
#   tooling/native/touch-monitor.ps1 -Seconds 180 -Serial logs\usb-console\ul45-cyc-com.log
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [int]$Seconds = 180, [string]$Serial = '',
      [string]$Out = '', [int]$StaleSeconds = 15)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
if (-not $Out) { $Out = 'logs\touch-monitor-' + (Get-Date -Format 'MMdd-HHmmss') + '.log' }
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $Out -Value $line; $line }
function Board([string]$c) { ((& ssh -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) -join ' ') }
function Newest([string]$pattern) {
  if (-not $Serial -or -not (Test-Path $Serial)) { return 'no serial log given' }
  $m = Get-Content $Serial -Tail 400 -ErrorAction SilentlyContinue | Select-String -Pattern $pattern | Select-Object -Last 1
  if (-not $m) { return 'none in the last 400 lines' }
  $s = $m.Line.Trim(); if ($s.Length -gt 300) { $s = $s.Substring(0, 300) }
  return $s
}
L ('monitoring the pointer for ' + $Seconds + ' s, stale at ' + $StaleSeconds + ' s without movement')
$px = -1e9; $py = -1e9; $still = 0; $moved = 0; $declared = $false
$end = (Get-Date).AddSeconds($Seconds)
while ((Get-Date) -lt $end) {
  $t = Board '/usr/local/bin/piano-pointer once'
  if ($t -match 'cursor (-?[0-9.]+) (-?[0-9.]+) buttons left=(\d)') {
    $x = [double]$Matches[1]; $y = [double]$Matches[2]; $b = [int]$Matches[3]
    $dx = [Math]::Abs($x - $px); $dy = [Math]::Abs($y - $py)
    if ($px -lt -1e8 -or $dx -ge 1 -or $dy -ge 1) { $moved++; $still = 0 } else { $still += 2 }
    $px = $x; $py = $y
    L ('pos ' + $x + ' ' + $y + ' left=' + $b)
    if (-not $declared -and $still -ge $StaleSeconds) {
      $declared = $true
      L ('STALE: the pointer has not moved for ' + $StaleSeconds + ' s; reads: ' + (Newest 'PianoTouch: frames at'))
      L ('STALE serial: ' + (Newest 'PianoTouch: idle:'))
      L ('STALE wake path: ' + (Newest 'display: the controller'))
    }
  } else {
    L ('no reading: ' + $t.Substring(0, [Math]::Min(120, $t.Length)))
  }
  Start-Sleep -Seconds 2
}
L ('done: ' + $moved + ' samples with movement out of the polls above')
