# One clean userspace restart, graded, with no hand on the tablet: the acceptance leg "a normal restart heals itself".
#
# Why this exists as its own tool: every other round either cold-boots (power cycle) or hard-resets (holding the key), and both of
# those leave the boot guard's restart reason alone. A restart asked for from macOS is the one path that can park the board in ABL
# fastboot on its own: the guard holds SDAM 0x48 at 0x04 (bootloader) until its 180 s health point, and every macOS boot spends one
# ABL slot retry (docs/results-2026-12-04-both-witness-channels-close-at-shutdown-start-and-the-park-has-two-routes.md). The rounds
# that reported "came back fine" had rescued themselves with `fastboot --set-active=a`, which is why the park stayed invisible.
# Here the rescue is a FAIL, not a pass: the guard's word before the restart, the seconds to come back and the way the board came
# back all go in the log. -UptimeFloor is the control experiment (restart only once the board is that old), which separates the
# 180 s route from the slot-budget route.
#
#   tooling/native/normal-restart-round.ps1 -Tag nr1                 # one restart, grade it
#   tooling/native/normal-restart-round.ps1 -Tag nr2 -Tries 4        # four in a row, stop at the first park
#   tooling/native/normal-restart-round.ps1 -Tag nr3 -UptimeFloor 300
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Serial = '7ccdd855', [string]$Tag = 'nr',
      [int]$Tries = 1, [int]$UptimeFloor = 0, [int]$SettleLimit = 540, [string]$Log = '')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$FB = 'out\pt33\platform-tools\fastboot.exe'
$SSH = @('-n','-p',"$SshPort",'-i',$KEY,'-o','StrictHostKeyChecking=no',('-oUserKnownHostsFile=' + $env:TEMP + '\piano-known-hosts'),'-o','BatchMode=yes','-o','LogLevel=ERROR','-o','ConnectTimeout=8','-o','ServerAliveInterval=5','-o','ServerAliveCountMax=2')
if (-not $Log) { $Log = 'logs\' + $Tag + '-normal-restart.log' }
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $Log -Value $line; $line }
function Board([string]$c) { ((& ssh @SSH ('root@' + $Board) $c 2>&1) | ForEach-Object { "$_" }) -join ' ' }
function Answers { return ((Board 'echo NR_UP') -match 'NR_UP') }
function Parked { return (((& $FB devices 2>&1) | Out-String) -match [regex]::Escape($Serial)) }
function Wait-Back {
  $t0 = Get-Date
  $end = $t0.AddSeconds($SettleLimit)
  while ((Get-Date) -lt $end) {
    if (Answers) { return @('macos', [int]((Get-Date) - $t0).TotalSeconds) }
    if (Parked) { return @('parked', [int]((Get-Date) - $t0).TotalSeconds) }
    Start-Sleep -Seconds 10
  }
  return @('silent', $SettleLimit)
}
# Labeled fields on one line: the guard's own sentence holds semicolons and spaces, so the labels, not the separators, carry the parse.
$STATE = 'echo GUARD $(sysctl -n machdep.piano_boot_guard) STARTED $(sysctl -n machdep.piano_restart_started) ' +
         'UP_AT $(date +%s) $(sysctl -n kern.boottime | sed -E ''s/[^0-9]*([0-9]+).*/\1/'') ' +   # ssh on Windows eats ", so the remote program stays in single quotes
         'STALLS $(ls /Library/Logs/DiagnosticReports 2>/dev/null | grep -c shutdownStall)'
function Parse([string]$s) {
  if ($s -notmatch 'GUARD (.+?) STARTED (\S+) UP_AT (\d+) (\d+) STALLS (\d+)') { return $null }
  return @{ guard = $Matches[1]; started = $Matches[2]; now = [int64]$Matches[3]; boot = [int64]$Matches[4]; stalls = [int]$Matches[5] }
}
L ("=== normal restart: $Tries tries, uptime floor $UptimeFloor s, settle limit $SettleLimit s")
$pass = 0; $parked = 0; $failed = 0
for ($n = 1; $n -le $Tries; $n++) {
  if (-not (Answers)) { L "try $n : board not reachable, waiting"; if ((Wait-Back)[0] -ne 'macos') { L "try $n : FAIL-0 unreachable"; $failed++; continue } }
  $pre = Parse (Board $STATE)
  if (-not $pre) { L ('FAIL-0 the state line did not parse: ' + (Board $STATE)); $failed++; break }
  $old = [int](($pre.now - $pre.boot) / 60)
  L ("try $n : guard=[" + $pre.guard + '] started=' + $pre.started + " uptime=${old}m stalls=" + $pre.stalls)
  while ($UptimeFloor -gt 0 -and ($pre.now - $pre.boot) -lt $UptimeFloor) {
    $wait = [Math]::Min([int]($UptimeFloor - ($pre.now - $pre.boot)) + 3, 120)
    L ("  uptime floor: ${old}m of " + [int]($UptimeFloor / 60) + 'm, waiting ' + $wait + ' s')
    Start-Sleep -Seconds $wait
    $pre = Parse (Board $STATE)
    if (-not $pre) { break }
    $old = [int](($pre.now - $pre.boot) / 60)
  }
  if (-not $pre) { L "try $n : FAIL-0 lost the board at the uptime floor"; $failed++; break }
  $t0 = Get-Date
  L ('  issuing /sbin/shutdown -r now: ' + ((Board '/sbin/shutdown -r now') -replace '\s+', ' '))
  $back = Wait-Back
  $state = $back[0]; $secs = $back[1]
  $rescued = 'no'
  if ($state -eq 'parked') {
    $parked++
    L "  came back PARKED in ABL fastboot after ${secs}s, guard before the restart was [" + $pre.guard + ']'
    L ('  rescue: ' + (((& $FB -s $Serial --set-active=a 2>&1) | Out-String) -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1).Trim())
    & $FB -s $Serial reboot 2>&1 | Out-Null
    $again = Wait-Back
    $state = $again[0]; $rescued = 'yes'
    L ("  after the rescue: $state after " + $again[1] + 's')
  }
  if ($state -ne 'macos') { L "try $n : FAIL-1 came back as $state (guard before: [" + $pre.guard + '])'; $failed++; break }
  $post = Parse (Board $STATE)
  if (-not $post) { L "try $n : FAIL-1 the board answers but its state line did not parse"; $failed++; break }
  if ($post.boot -le $pre.boot) { L 'FAIL-2 the boot time did not move: the board never went through a restart'; $failed++; break }
  if ($rescued -eq 'yes') { L ("try $n : PARKED-RESCUED (a host opened the door), ${secs}s to park; grade FAIL for self-healing"); continue }
  $pass++
  L ("try $n : PASS self-healed in ${secs}s, shutdown stalls +$($post.stalls - $pre.stalls), guard after: [" + $post.guard + ']')
}
L ("tally: pass=$pass parked=$parked fail=$failed of $Tries")
if ($failed -gt 0) { exit 1 }
if ($parked -gt 0) { exit 2 }
exit 0
