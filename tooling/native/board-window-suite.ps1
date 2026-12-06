# Spend one board window without a hand on it: wait for the expected set to be running, then run the legs in the order the
# acceptance list needs, and keep going when a leg fails (a failed leg is evidence, not a reason to stop the window).
# It expects `tooling/native/flash-on-arrival.ps1` to be the thing that writes the ESP; this script only ever waits for a board
# that answers ssh and says the boot arguments it was asked to say, so it cannot grade a set that is not installed.
#   tooling/native/board-window-suite.ps1 -Prefix ul133acc -Set ul133-failoverreset -ExpectAbs 'piano-reset-to,piano-restart-failover-panic'
param([Parameter(Mandatory=$true)][string]$Prefix, [string]$Set = '', [string]$ExpectAbs = '', [string]$ExpectHas = '',
      [int]$SshPort = 2222, [int]$WaitMinutes = 300, [switch]$SkipRestart, [switch]$SkipAcceptance, [switch]$Audio)
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
$KEY = Join-Path $D 'retained\backups\usb-dev-key\dev2'
$UKH = '-oUserKnownHostsFile=' + (Join-Path $env:TEMP 'piano-known-hosts')
$log = Join-Path $D ('logs\' + $Prefix + '-chain.log')
function L([string]$m) { $line = (Get-Date -Format 'MM-dd HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Encoding ascii -Value $line; $line }
function Board {
  $seen = ((& D:\python3\python.exe 'tooling\native\find-tablet.py' 2>$null) | Out-String).Trim()
  if ($seen) { return (($seen -split "`r?`n")[0]).Trim() }
  return ''
}
function Ask([string]$b, [string]$cmd) {
  $SSH = @('-n', '-p', "$SshPort", '-i', $KEY, '-o', 'StrictHostKeyChecking=no', $UKH, '-o', 'BatchMode=yes', '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=6')
  return ((& ssh @SSH ('root@' + $b) $cmd 2>&1) | Out-String)
}
function Leg([string]$name, [string]$file, [string[]]$argv_) {
  L ('--- leg ' + $name + ': ' + $file + ' ' + ($argv_ -join ' '))
  $out = (& $PS -NoProfile -ExecutionPolicy Bypass -File (Join-Path $D ('tooling\native\' + $file)) @argv_ 2>&1) | Out-String
  $code = $LASTEXITCODE
  foreach ($line in (($out -split "`r?`n") | Where-Object { $_.Trim() })) { L ('    | ' + $line.Trim()) }
  L ('--- leg ' + $name + ' exit ' + $code)
  return $code
}
L ('=== chain ' + $Prefix + ' for set ' + $Set + ', waiting up to ' + $WaitMinutes + ' min for the board')
$want = @($ExpectAbs -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$have = @($ExpectHas -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$deadline = (Get-Date).AddMinutes($WaitMinutes)
$board = ''
while ((Get-Date) -lt $deadline) {
  $b = Board
  if ($b) {
    # Both halves matter: the arguments the kernel was handed and the reason word the boot guard is keeping.
    # `piano-boot-guard: ... (kept: piano-reset-to)` is a direct witness that the old line is still installed, even where the
    # argument itself would be hidden in the ADT tail.
    $args_ = (Ask $b 'sysctl -n kern.bootargs machdep.piano_boot_guard').Trim()
    if ($args_) {
      $bad = @($want | Where-Object { $args_ -match [regex]::Escape($_) })
      $missing = @($have | Where-Object { $args_ -notmatch [regex]::Escape($_) })
      if (-not $bad -and -not $missing) { $board = $b; L ('board ' + $b + ' answers with the expected arguments (' + $args_.Length + ' B)'); break }
      L ('board ' + $b + ' is not the set this chain grades (still carrying ' + ($bad -join ',') + '; missing ' + ($missing -join ',') + ')')
    } else { L ('a board at ' + $b + ' does not answer ssh port ' + $SshPort) }
  }
  Start-Sleep -Seconds 45
}
if (-not $board) { L 'no board carrying the expected set arrived inside the window; nothing was run'; exit 1 }
(& D:\python3\python.exe 'tooling\k273\live-args-match.py' 2>&1 | Out-String) -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 12 | ForEach-Object { L ('  args: ' + $_.Trim()) }
if (-not $SkipRestart) {
  # The leg every acceptance line is waiting behind: a restart asked for from a detached launchd job, timed stage by stage.
  Leg 'restart' 'restart-timeline-round.ps1' @('-Name', ($Prefix + 'rst'), '-SshPort', "$SshPort")
  $b2 = Board; if ($b2) { $board = $b2 } else { L 'the board did not answer after the restart leg; the remaining legs are skipped'; exit 3 }
}
if (-not $SkipAcceptance) {
  Leg 'acceptance' 'acceptance-rounds.ps1' @('-Prefix', $Prefix, '-Note', $(if ($Set) { $Set } else { $Prefix }))
}
# Daily items, in the order that costs the least when one of them needs the owner in front of the glass.
Leg 'gpu' 'gpu-load-probe.ps1' @('-Seconds', '60', '-Board', $board, '-SshPort', "$SshPort", '-Run', '/System/Library/CoreServices/ScreenSaverEngine.app', '-OutJson', (Join-Path $D ('logs\' + $Prefix + '-gpu.json')))
Leg 'overlay' 'overlay-controls-check.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Tag', ($Prefix + 'ovl'), '-Fullscreen', '-GlassOff')
Leg 'fullscreen-audio' 'fullscreen-audio-round.ps1' @('-Board', $board, '-SshPort', "$SshPort", '-Tag', ($Prefix + 'churn'))
if ($Audio) { Leg 'audio' 'daytime-audio-legs.ps1' @('-Prefix', $Prefix, '-Anytime') }
Leg 'touch-axis' 'touch-axis-probe.ps1' @('-Board', $board, '-Judge', '-Axis', 'ud', '-Tag', $Prefix, '-Seconds', '70', '-Note', $(if ($Set) { $Set } else { $Prefix }))
Leg 'touch-axis-lr' 'touch-axis-probe.ps1' @('-Board', $board, '-Judge', '-Axis', 'lr', '-Tag', ($Prefix + 'lr'), '-Seconds', '70', '-Note', $(if ($Set) { $Set } else { $Prefix }))
Leg 'summary' 'acceptance-summary.ps1' @('-Prefix', $Prefix, '-Set', $Set)
L ('=== chain ' + $Prefix + ' done; legs graded above, summary in logs\' + $Prefix + '-summary.md')
exit 0
