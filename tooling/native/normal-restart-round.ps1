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
      [int]$Tries = 1, [int]$UptimeFloor = 0, [int]$SettleLimit = 540, [string]$Log = '',
      [string]$ConsolePort = 'COM5', [switch]$NoMonitorReset, [ValidateSet('reset', 'panic')][string]$OnHang = 'reset', [int]$FailoverFloor = 100, [switch]$Witness)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$FB = 'out\pt33\platform-tools\fastboot.exe'
$SSH = @('-n','-p',"$SshPort",'-i',$KEY,'-o','StrictHostKeyChecking=no',('-oUserKnownHostsFile=' + $env:TEMP + '\piano-known-hosts'),'-o','BatchMode=yes','-o','LogLevel=ERROR','-o','ConnectTimeout=8','-o','ServerAliveInterval=5','-o','ServerAliveCountMax=2')
if (-not $Log) { $Log = 'logs\' + $Tag + '-normal-restart.log' }
$PS = 'C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe'
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $Log -Value $line; $line }
function Board([string]$c) { ((& ssh @SSH ('root@' + $Board) $c 2>&1) | ForEach-Object { "$_" }) -join ' ' }
function Answers { return ((Board 'echo NR_UP') -match 'NR_UP') }
function Parked { return (((& $FB devices 2>&1) | Out-String) -match [regex]::Escape($Serial)) }

# A park has two routes and from here they look identical unless the ABL bookkeeping is read at the moment of the park: the
# boot guard's bootloader reason (docs/boot-guard.md) and ABL's own slot budget (every macOS boot spends one
# slot-retry-count:a, and at zero ABL marks the slot unbootable and waits for a host). A round that only says 'parked'
# cannot tell them apart, which is how the ul204 rounds spent five tries on a park nobody could attribute.
# Bounded on purpose: `fastboot -s <serial> getvar` waits forever when the device is gone, and a park read is worth less than a
# round that can still finish (measured on 2026-12-09 with the tablet off USB: 12 s in and still `waiting for any device`).
# Bounded on purpose: `fastboot -s <serial> getvar` waits forever once the device is gone (measured 2026-12-09 off USB: still
# `waiting for any device` after 12 s), and a park read is worth less than a round that can still finish. The bound runs the
# call in a job and clears a fastboot.exe the stopped job leaves behind, because Stop-Job does not kill a child process.
function FastbootBounded([string[]]$fbArgs, [int]$limit) {
  $root = (Get-Location).Path
  $t0 = Get-Date
  $j = Start-Job -ArgumentList $root, $FB, $fbArgs -ScriptBlock {
    param($root, $fb, $a)
    Set-Location $root
    (& $fb @a 2>&1) | Out-String
  }
  if (-not (Wait-Job $j -Timeout $limit)) {
    Stop-Job $j
    Get-Process fastboot -ErrorAction SilentlyContinue | Where-Object { $_.StartTime -ge $t0.AddSeconds(-2) } | Stop-Process -Force -ErrorAction SilentlyContinue
    Remove-Job $j -Force
    return "no answer in $limit s"
  }
  $o = (Receive-Job $j | Out-String)
  Remove-Job $j -Force
  return $o
}
function SlotGet([string]$v) {
  $o = FastbootBounded @('-s', $Serial, 'getvar', $v) 10
  $line = (($o -split "`n") | Where-Object { $_ -match ':' } | Select-Object -First 1)
  if ($line) { return $line.Trim() }
  return ($o -replace '\s+', ' ').Trim()
}
function SlotState { return ((@('slot-retry-count:a', 'slot-unbootable:a', 'slot-successful:a') | ForEach-Object { SlotGet $_ }) -join ' / ') }
# The link-local address the round was handed is stale after a restart, and a round that cannot follow it reads a board
# that is back in macOS as "silent after 540s" (ul195accnr try 1 at 08:03:58: the board was up again at 169.254.x while
# this loop kept dialing the address of the boot that had just died).
function FindBoard {
  $seen = ((& D:\python3\python.exe 'tooling/native/find-tablet.py' 2>$null) | Out-String).Trim()
  if ($seen) { return (($seen -split "`r`n")[0]).Trim() }
  return ''
}
$script:follows = 0
# A restart is only real once the board stops answering. Wait-Back answers 'macos' the moment ssh replies, and the moment
# after `shutdown -r now` the old boot is still alive, so a round that measured with it alone read a live board as
# 'back in 0s' and then failed it with 'the boot time did not move' (ul140nr 19:18:56 today, and the same shape in
# try 1 at 19:14:35 where the PASS said 0s while the board was still mid-restart). Grade the edges, not one sample.
function Wait-Down([int]$limit) {
  $t0 = Get-Date
  $end = $t0.AddSeconds($limit)
  while ((Get-Date) -lt $end) {
    if (Parked) { return @('parked', [int]((Get-Date) - $t0).TotalSeconds) }
    if (-not (Answers)) { return @('down', [int]((Get-Date) - $t0).TotalSeconds) }
    Start-Sleep -Seconds 5
  }
  return @('alive', $limit)
}
function Wait-Back {
  $t0 = Get-Date
  $end = $t0.AddSeconds($SettleLimit)
  while ((Get-Date) -lt $end) {
    if (Answers) { return @('macos', [int]((Get-Date) - $t0).TotalSeconds) }
    if (Parked) { return @('parked', [int]((Get-Date) - $t0).TotalSeconds) }
    if ($script:follows -lt 2) {
      $fresh = FindBoard
      if ($fresh -and $fresh -ne $Board) { L ('  board: following it to ' + $fresh + ' (the address moved across the restart)'); $script:Board = $fresh; $script:follows++ }
    }
    Start-Sleep -Seconds 10
  }
  return @('silent', $SettleLimit)
}
# Labeled fields on one line: the guard's own sentence holds semicolons and spaces, so the labels, not the separators, carry the parse.
# Labeled fields on one line: the guard's own sentence holds semicolons and spaces, so the labels, not the separators, carry the
# parse. Each field falls back to a placeholder, so a sysctl that has nothing to say still leaves the shape intact: an empty value
# used to eat the space between two labels, which turned a board that had come back fine into FAIL-1 with no evidence attached.
$PROBE = 'g=$(sysctl -n machdep.piano_boot_guard 2>/dev/null | head -1); s=$(sysctl -n machdep.piano_restart_started 2>/dev/null); ' +
         'b=$(sysctl -n kern.boottime 2>/dev/null | sed -E ''s/[^0-9]*([0-9]+).*/\1/''); k=$(ls /Library/Logs/DiagnosticReports 2>/dev/null | grep -c shutdownStall); ' +
         'echo GUARD ${g:-none} STARTED ${s:-none} UP_AT $(date +%s) BOOT ${b:-0} STALLS ${k:-0}'
function Parse([string]$s) {
  if ($s -notmatch 'GUARD (.+?) STARTED (\S+) UP_AT (\d+) BOOT (\S+) STALLS (\d+)') { return $null }
  $g = $Matches[1]; $sd = $Matches[2]; $now = [int64]$Matches[3]; $bs = $Matches[4]; $ka = [int]$Matches[5]
  $bt = [int64]0
  if ($bs -match '^\d+$') { $bt = [int64]$bs }
  return @{ guard = $g; started = $sd; now = $now; boot = $bt; stalls = $ka }
}
# Three looks twelve seconds apart, with the unread line printed: a restart round should not spend its tries on a state line that
# was simply hard to read, and the board is the only witness to what it actually said.
function Probe {
  for ($t = 0; $t -lt 3; $t++) {
    $raw = Board $PROBE
    $p = Parse $raw
    if ($p) { return $p }
    L ('  probe ' + ($t + 1) + ' did not parse: [' + $(if ($raw.Length -gt 240) { $raw.Substring(0, 240) } else { $raw }) + ']')
    Start-Sleep -Seconds 12
  }
  return $null
}
L ("=== normal restart: $Tries tries, uptime floor $UptimeFloor s, settle limit $SettleLimit s, failover floor $FailoverFloor s")
$pass = 0; $parked = 0; $failed = 0; $hung = 0; $failover = 0
for ($n = 1; $n -le $Tries; $n++) {
  if (-not (Answers)) { L "try $n : board not reachable, waiting"; if ((Wait-Back)[0] -ne 'macos') { L "try $n : FAIL-0 unreachable"; $failed++; continue } }
  $pre = Probe
  if (-not $pre) { L 'FAIL-0 the state line did not parse; the raw probe is above'; $failed++; break }
  $old = [int](($pre.now - $pre.boot) / 60)
  L ("try $n : guard=[" + $pre.guard + '] started=' + $pre.started + " uptime=${old}m stalls=" + $pre.stalls)
  while ($UptimeFloor -gt 0 -and ($pre.now - $pre.boot) -lt $UptimeFloor) {
    $wait = [Math]::Min([int]($UptimeFloor - ($pre.now - $pre.boot)) + 3, 120)
    L ("  uptime floor: ${old}m of " + [int]($UptimeFloor / 60) + 'm, waiting ' + $wait + ' s')
    Start-Sleep -Seconds $wait
    $pre = Probe
    if (-not $pre) { break }
    $old = [int](($pre.now - $pre.boot) / 60)
  }
  if (-not $pre) { L "try $n : FAIL-0 lost the board at the uptime floor"; $failed++; break }
  $t0 = Get-Date
  L ('  issuing /sbin/shutdown -r now: ' + ((Board '/sbin/shutdown -r now') -replace '\s+', ' '))
  $down = Wait-Down 150
  if ($down[0] -eq 'alive') {
    $failed++
    L ("try $n : FAIL-6 the restart was accepted but the board was still answering after $($down[1])s: it never went down, so nothing restarted and nothing flushed")
    & (Join-Path $PSScriptRoot 'piano-console.ps1') -Port $ConsolePort -Line $OnHang -WaitSeconds 8 `
      -OutFile ('logs\' + $Tag + '-alive-' + $n + '.txt') | Out-Null
    $again = Wait-Back
    L ('  after the monitor reset: ' + $again[0] + ' after ' + $again[1] + 's')
    continue
  }
  if ($down[0] -eq 'parked') { $state = 'parked'; $secs = $down[1] }
  else {
    $back = Wait-Back
    $state = $back[0]; $secs = $down[1] + $back[1]
    L ('  down after ' + $down[1] + 's, back ' + $state + ' after ' + $secs + 's from the command')
  }
  $rescued = 'no'
  if ($state -eq 'parked') {
    $parked++
    L ('  came back PARKED in ABL fastboot after ' + $secs + 's, guard before the restart was [' + $pre.guard + ']')
    L ('  abl at the park: ' + (SlotState))
    L ('  rescue: ' + ((FastbootBounded @('-s', $Serial, '--set-active=a') 60) -split "`n" | Where-Object { $_.Trim() } | Select-Object -First 1).Trim())
    L ('  rescue reboot: ' + ((FastbootBounded @('-s', $Serial, 'reboot') 60) -replace '\s+', ' ').Trim())
    L ('  abl after the rescue: ' + (SlotState))
    ((& $FB -s $Serial getvar all 2>&1) | Out-String) | Set-Content -Path ('logs\' + $Tag + '-abl-state-' + $n + '.txt')
    $again = Wait-Back
    $state = $again[0]; $rescued = 'yes'
    L ("  after the rescue: $state after " + $again[1] + 's')
  }
  if ($state -eq 'silent' -and $OnHang -ne 'nothing' -and -not $NoMonitorReset) {
    # The restart was asked for and never happened: the board sits with its kernel alive and its userspace gone. The USB monitor
    # answers, and its `reset` reaches PE_halt_restart directly, which is the one route that demonstrably restarts from this state.
    # The grade does not change — the board still failed to restart on its own — this only frees the board for the next try.
    # `panic` is the diagnostic form: a panic prints every thread, which is the only way to see what the restart is waiting on, and
    # the panic path ends in the same PSCI SYSTEM_RESET, so it frees the board as well. `reset` only frees it.
    $line = if ($OnHang -eq 'panic') { 'panic' } else { 'reset' }
    $wait = if ($OnHang -eq 'panic') { 30 } else { 5 }
    L "  the restart never completed: asking the USB monitor for $line so the round can go on"
    & (Join-Path $PSScriptRoot 'piano-console.ps1') -Port $ConsolePort -Line $line -WaitSeconds $wait `
      -OutFile ('logs\' + $Tag + '-hang-' + $line + '.txt') | Out-Null
    Start-Sleep -Seconds 8
    $again = Wait-Back
    L ("  after the monitor reset: $($again[0]) after " + $again[1] + 's')
    if ($again[0] -ne 'macos') { L "try $n : FAIL-1 not even the monitor's reset brought the board back"; $failed++; break }
    $hung++
    L "try $n : FAIL-3 the restart never completed on its own; a monitor reset restarted the board"
    continue
  }
  if ($state -ne 'macos') { L "try $n : FAIL-1 came back as $state (guard before: [" + $pre.guard + '])'; $failed++; break }
  Start-Sleep -Seconds 6
  $post = Probe
  if (-not $post) { L "try $n : FAIL-1 the board answers but its state line did not parse; the raw probe is above"; $failed++; continue }
  if ($post.boot -gt 0 -and $post.boot -le $pre.boot) { L 'FAIL-2 the boot time did not move: the board never went through a restart'; $failed++; break }
  if ($rescued -eq 'yes') { L ("try $n : PARKED-RESCUED (a host opened the door), ${secs}s to park; grade FAIL for self-healing"); continue }
  # k27 0079's failover resets the tablet when the restart stops on its own way, so a board that comes back at or past the deadline
  # was not restarted by its own sequence: it never reached PE_halt_restart and never flushed the disks. Honest grade: self-healed,
  # but by the deadline, not by the restart - kept out of pass so the tally says what actually happened.
  if ($secs -ge $FailoverFloor) {
    $failover++
    L ("try $n : FAIL-4 back after ${secs}s, at or past the piano-restart-failover deadline: the restart stopped and 0079 reset the tablet")
    if ($Witness) {
      # The ring that holds 0079's "last stage completed" line is overwritten as the new boot prints, so the witness runs while it is
      # still fresh: RAM boot of our own UEFI, oem dump, decode, back to the installed set. Nothing written, nothing pressed.
      & $PS -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'console-witness.ps1') -Tag ($Tag + 'w' + $n) -FromMacos -Board $Board -SshPort $SshPort 2>&1 |
        ForEach-Object { L ('  witness | ' + (($_ -replace '\s+', ' '))) }
      $wrc = $LASTEXITCODE
      L ("  console-witness exit=$wrc, its quotes are in logs\" + $Tag + 'w' + $n + '-witness.log')
      $again = Wait-Back
      L ("  back after the witness: $($again[0]) after " + $again[1] + 's')
      if ($again[0] -ne 'macos') { L "try $n : FAIL-5 lost the board after the witness round"; $failed++; break }
    }
    continue
  }
  $pass++
  L ("try $n : PASS self-healed in ${secs}s, shutdown stalls +$($post.stalls - $pre.stalls), guard after: [" + $post.guard + ']')
}
L ("tally: pass=$pass parked=$parked restart-hangs=$hung failover=$failover fail=$failed of $Tries")
if ($failover -gt 0) { exit 3 }
if ($failed -gt 0) { exit 1 }
if ($parked -gt 0) { exit 2 }
exit 0
