# The half of the night that nobody had: the arrival round writes the ESP, proves the boot and asks the unit which fixes it
# carries - and then stops. Everything the owner reported (a choppiness, a mute after a few fullscreen transitions, controls
# that stay invisible until hovered) is graded by the suite, the table by acceptance-summary, and the sound legs by the second
# shift that respects 09:00-22:00. Those three needed a caller, and at 01:00 there is nobody awake to be that caller.
#
#   tooling/native/chain-after-write.ps1 -Tag ul113                     # waits for the arrival round, then runs the pass
#   tooling/native/chain-after-write.ps1 -Tag ul113 -NoRun              # prove the waits, run nothing
#   tooling/native/chain-after-write.ps1 -Tag ul113 -Inject             # and hand the tablet to the injection round after
#   tooling/native/chain-after-write.ps1 -Tag door7-2 -WrittenByRound   # the door hands off after the write, so that round's
#                                                                       # own log is the proof even when it predates this chain
#
# It waits rather than assumes: the write round's own `done` line, newer than this chain's start, is what says a board is
# sitting on the new set. A FAIL in that log stops the chain, because a suite run against a half-written ESP produces a table
# that reads like the set failing.
param([Parameter(Mandatory=$true)][string]$Tag, [string]$Prefix = '', [string]$Board = '192.168.31.98',
      [int]$SshPort = 2222, [string]$Key = 'retained\backups\usb-dev-key\dev2', [int]$MaxHours = 40,
      [string]$Note = '', [switch]$Inject, [switch]$NoRun, [switch]$WrittenByRound,
      [string]$Set = '', [string]$ExpectAbs = '', [string]$ExpectHas = '', [int]$WaitMinutes = 900, [switch]$Audio)
. (Join-Path $PSScriptRoot 'board-up.ps1')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$started = Get-Date
if (-not $Prefix) { $Prefix = $Tag + 'acc' }
if (-not $Note) { $Note = 'written by flash-on-arrival on ' + $Tag }
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
$UKH = '-oUserKnownHostsFile=' + (Join-Path $env:TEMP 'piano-known-hosts')
$SSH = @('-n', '-p', "$SshPort", '-i', $Key, '-o', 'StrictHostKeyChecking=no', $UKH, '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=8')
$log = 'logs\' + $Prefix + '-chain.log'
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Up { (((ssh @SSH ('root@' + $Board) $script:UpMarkerAsk 2>&1) | Out-String) -match $script:UpPattern) }
function Run([string]$script, [string[]]$argv_) {
  if ($NoRun) { L ('NoRun: would run ' + $script + ' ' + ($argv_ -join ' ')); return 0 }
  # L writes and returns, so a caller that captures this function's output would receive the leg's log lines instead of its
  # exit code - which is how `suite exit=` once printed the log line it was meant to be followed by.
  & $PS -NoProfile -ExecutionPolicy Bypass -File $script @argv_ 2>&1 | ForEach-Object { $null = L ('    ' + (($_ -replace '\s+', ' '))) }
  $rc = $LASTEXITCODE
  $null = L ((Split-Path $script -Leaf) + ' exit=' + $rc)
  return $rc
}

$write = 'logs\' + $Tag + '-flash.log'
$deadline = $started.AddHours($MaxHours)
$beats = 0
L ('=== chain after write: waiting for ' + $write + ' to say done for this round, then the acceptance pass on ' + $Prefix)
$proved = $false
while ((Get-Date) -lt $deadline) {
  if (Test-Path $write) {
    $item = Get-Item $write
    if ($WrittenByRound -or ($item.LastWriteTime -gt $started)) {
      $tail = Get-Content $write -Tail 40
      if (@($tail | Where-Object { $_ -match 'FAIL-' }) ) {
        L ('the write round stopped: ' + (($tail | Where-Object { $_ -match 'FAIL-' } | Select-Object -Last 1))); exit 5
      }
      if ($tail -match '(^| )done( |$)') { $proved = $true; break }
      if (($beats % 5) -eq 0) { L ($write + ' is from this round but has no done line yet, so the ESP is not proven (' + (Get-Date -Format 'HH:mm') + ')') }
    } elseif (($beats % 5) -eq 0) {
      L ($write + ' predates this chain (written ' + $item.LastWriteTime + '): that round is not this one')
    }
  } else {
    if (($beats % 5) -eq 0) { L ('no ' + $write + ' yet, so nothing has been written for this chain to grade') }
  }
  $beats++
  Start-Sleep -Seconds 120
}
if (-not $proved) { L ('give up: ' + $write + ' never said done within ' + $MaxHours + ' h'); exit 4 }
L ('the write round proved ' + $Tag + '; waiting for the board to answer ssh')
$up = $false; $beats = 0
while ((Get-Date) -lt $deadline -and -not $up) {
  $up = Up
  if (-not $up) { if (($beats % 10) -eq 0) { L ('board not answering yet (' + (Get-Date -Format 'HH:mm') + ')') }; $beats++; Start-Sleep -Seconds 60 }
}
if (-not $up) { L 'give up: the board never answered ssh'; exit 6 }

$first = Get-ChildItem ('logs\usb-console\' + $Tag + '-first-com.log') -ErrorAction SilentlyContinue | Select-Object -First 1
$suite = @('-Prefix', $Prefix, '-Note', $Note, '-Board', $Board, '-SshPort', "$SshPort", '-Legs', 'all')
if ($first) { $suite += @('-ConsoleLog', $first.FullName) }
if ($Set) {
  # The window suite is the one that owns the installed set's identity: its carriers leg grades the boot line against
  # -ExpectAbs/-ExpectHas and the acceptance table reads the set name, so a chain that only knows the write tag would grade an
  # unnamed set and leave the identity rows empty. It finds the board itself, so it takes neither -Board nor -ConsoleLog.
  $w = @('-Prefix', $Prefix, '-Set', $Set, '-SshPort', "$SshPort", '-WaitMinutes', "$WaitMinutes")
  if ($ExpectAbs) { $w += @('-ExpectAbs', $ExpectAbs) }
  if ($ExpectHas) { $w += @('-ExpectHas', $ExpectHas) }
  if ($Audio) { $w += '-Audio' }
  $rc = Run 'tooling\native\board-window-suite.ps1' $w
}
else {
  $rc = Run 'tooling\native\overnight-suite.ps1' $suite
}
$sumargs = @('-Prefix', $Prefix)
if ($Set) { $sumargs += @('-Set', $Set) }
$record = Run 'tooling\native\acceptance-summary.ps1' $sumargs
L ('record: logs\' + $Prefix + '-acceptance.md (suite exit=' + $rc + ', summary exit=' + $record + ')')

if (-not $NoRun) {
  # The legs that make sound wait for their own window; they are started here and left to it.
  Start-Process $PS -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','tooling\native\daytime-audio-legs.ps1','-Prefix',"$Prefix" -WindowStyle Hidden | Out-Null
  L ('second shift started: tooling/native/daytime-audio-legs.ps1 -Prefix ' + $Prefix)
  if ($Inject) {
    Start-Process $PS -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','tooling\native\chain-ul106.ps1','-WaitTag',"$Prefix" -WindowStyle Hidden | Out-Null
    L ('injection round queued behind ' + $Prefix + '-acceptance.md')
  }
}
L 'chain done'
