# Pin the park grader against the boot the console already recorded, and against the wiring that reads it. The point is
# not the string matching: an unattended round that cannot tell a parked board from a slow boot sits out its whole healthy
# window blind, and then reports every later leg as "board unreachable" for a reason nobody can act on.
$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'restart-evidence.ps1')
$fail = 0
function Check($name, $got, $want) {
  if ($got -ne $want) { Write-Output ('  FAIL ' + $name + ': got ' + $got + ', want ' + $want); $script:fail++ }
  else { Write-Output ('  ok   ' + $name + ' = ' + $got) }
}
function Lines([string[]]$a) { return [string]::Join([char]10, $a) }
# ul113acc-cold1, 2026-12-05 02:15:07 to 02:16:13, quoted out of logs/usb-console/ul113acc-cold1-com.log. Each line is a
# step launchd wrote, so a fixture that leaves one out says what the grader does without that step.
$began  = 'com.apple.xpc.launchd|2026-12-04 10:15:07.617055 (shutdown) <Notice>: shutdown DOMAIN_DEACTIVATE -> WRITE_DISABLED'
$stall  = 'com.apple.xpc.launchd|2026-12-04 10:16:13.571519 (shutdown) <Notice>: shutdown WAITING_ON_SHUTDOWN_STALL_REPORT -> TIMEOUT'
$torn   = 'com.apple.xpc.launchd|2026-12-04 10:16:13.573959 (system) <Notice>: Userspace teardown took: 71007 ms'
$flags  = 'com.apple.xpc.launchd|2026-12-04 10:16:13.573963 (system) <Notice>: Will be calling reboot(2) with flags: 0x0'
$quiesce= 'launchd quiesce complete'
$opt0   = 'reboot: pid 1 launchd opt 0 error 0'
$idle   = 'PianoPower: [965s] ps: 94 %, on power, charging, 4382 mV, 219 mA'
$handler = 'piano-psci-halt: PE_halt_restart(1) at 96512 ms: PSCI SYSTEM_RESET (0x84000009) through smc, the restart reason as it stands'
$p = Grade-Restart (Lines @($began, $stall, $torn, $flags, $quiesce, $opt0, $idle))
Check 'the parked boot' $p.State 'PARK'
Check 'the teardown it measured' $p.TeardownMs '71007'
Check 'the handler outranks the park' (Grade-Restart (Lines @($began, $stall, $torn, $flags, $opt0, $handler))).State 'RESET'
Check 'the stall alone is not a park' (Grade-Restart (Lines @($began, $stall))).State 'STALL'
Check 'a teardown in flight' (Grade-Restart $began).State 'TEARING-DOWN'
Check 'a shutdown that never landed' (Grade-Restart $idle).State 'NOT-STARTED'
Check 'a console that said nothing' (Grade-Restart '').State 'BLIND'
# k27 0069 prints this line at boot: it says the handler exists, not that a restart began.
Check 'the boot banner is not a restart' (Grade-Restart 'piano-psci-halt: on: a restart is PSCI SYSTEM_RESET, a power-off PSCI SYSTEM_OFF, through smc').State 'NOT-STARTED'

$cbr = [IO.File]::ReadAllText((Join-Path (Split-Path $PSScriptRoot -Parent) 'cold-boot-round.ps1'))
if ($cbr -notmatch 'restart-evidence\.ps1') { Write-Output '  FAIL the cold-boot round no longer reads the restart evidence'; $fail++ }
else { Write-Output '  ok   the cold-boot round grades the restart it triggered' }
if ($cbr -notmatch 'exit 3') { Write-Output '  FAIL a parked round still waits out its healthy window'; $fail++ }
else { Write-Output '  ok   a parked round ends at once' }
$suite = [IO.File]::ReadAllText((Join-Path (Split-Path $PSScriptRoot -Parent) 'overnight-suite.ps1'))
if ($suite -notmatch 'rc -eq 3') { Write-Output '  FAIL the suite keeps running legs against a parked board'; $fail++ }
else { Write-Output '  ok   the suite stops its legs on a park' }
if ($cbr -notmatch 'Get-Content \$log -Tail 3000') { Write-Output '  FAIL the restart evidence is read out of the whole capture again'; $fail++ }
else { Write-Output '  ok   the evidence is read from the capture tail' }
# The stall is the thing to fix, so the round has to be able to ask for the restart with the user session already gone,
# and the two chains above it have to be able to ask for that without editing the scripts.
if ($cbr -notmatch '\[switch\]\$Quiet') { Write-Output '  FAIL a cold-boot round cannot close the user session before the restart'; $fail++ }
else { Write-Output '  ok   a cold-boot round can go quiet first' }
if ($cbr -notmatch 'pkill -TERM -u piano') { Write-Output '  FAIL the quiet round closes the session with something other than a signal the teardown can be judged by'; $fail++ }
else { Write-Output '  ok   the quiet round asks the session to leave and still goes through shutdown' }
if (-not ([regex]::Matches($cbr, [regex]::Escape('$Quiet'))).Count) { Write-Output '  FAIL -Quiet is bound but never used'; $fail++ }
$quietline = ($cbr -split "`n" | Where-Object { $_ -match 'pkill -TERM -u piano' } | Select-Object -First 1)
$switchline = ($cbr -split "`n" | Where-Object { $_ -match 'switch\(\$Mode\)' } | Select-Object -First 1)
if (-not $quietline -or -not $switchline) { Write-Output '  FAIL the quiet step or the trigger is gone, so their order cannot be graded'; $fail++ }
else {
  $qi = $cbr.IndexOf('pkill -TERM -u piano'); $si = $cbr.IndexOf("switch(`$Mode)")
  if ($qi -gt $si) { Write-Output '  FAIL the session is closed after the restart is asked for, which is after the stall already happened'; $fail++ }
  else { Write-Output '  ok   the session is closed before the restart is asked for' }
}
$suiteQ = [IO.File]::ReadAllText((Join-Path (Split-Path $PSScriptRoot -Parent) 'overnight-suite.ps1'))
if ($suiteQ -notmatch 'QuietColds' -or $suiteQ -notmatch '-Quiet') { Write-Output '  FAIL the suite cannot ask its cold legs to go quiet'; $fail++ }
else { Write-Output '  ok   the suite can ask its cold legs to go quiet' }
$resume = [IO.File]::ReadAllText((Join-Path (Split-Path $PSScriptRoot -Parent) 'resume-and-accept.ps1'))
if ($resume -notmatch 'QuietColds') { Write-Output '  FAIL the resume chain drops the quiet switch, so the morning run would repeat the stalled teardown'; $fail++ }
else { Write-Output '  ok   the resume chain forwards the quiet switch' }
# Two launchers, one request: the ssh-launched shutdown has now stalled twice (`shutdown -r now` on ul2, 2026-11-28, and
# `/sbin/shutdown -r +1` tonight), and the console-shell form is the one that reset within 25 s that same morning. The round
# has to be able to ask over the console without anyone editing it, and the wait for the stall window belongs to both.
if ($cbr -notmatch "'shell'") { Write-Output '  FAIL the round cannot ask for a restart over the USB console shell'; $fail++ }
else { Write-Output '  ok   the round can ask for a restart over the USB console shell' }
if ($cbr -notmatch "/sbin/shutdown -r \+1 round-") { Write-Output '  FAIL the console-shell form does not name its round, so a replay of the retained boot log could be read as this restart'; $fail++ }
else { Write-Output '  ok   the console-shell form names its round' }
if ($cbr -notmatch "Mode -in @\('shutdown','shell','detached'\)") { Write-Output '  FAIL a launcher is not given the stall window the ssh form gets'; $fail++ }
else { Write-Output '  ok   every launchd-side launcher is read after the stall window' }
# A detached request is the one launcher that is not inside the session shutdown tears down, so its label has to be one
# launchd accepts and the request has to reach launchd with its own argument rather than through a quoting layer.
if ($cbr -notmatch "com\.unixnu\.restart\.") { Write-Output '  FAIL the detached label is not a dotted launchd label'; $fail++ }
else { Write-Output '  ok   the detached label is a dotted launchd label' }
if ($cbr -notmatch '-- /sbin/shutdown -r \+1 round-') { Write-Output '  FAIL the detached request does not carry its round name to launchd'; $fail++ }
else { Write-Output '  ok   the detached request carries its round name to launchd' }
if ($cbr -notmatch 'launchctl list ') { Write-Output '  FAIL nobody checks that launchd took the job, so a refused submit reads as a requested restart'; $fail++ }
else { Write-Output '  ok   launchd is asked whether it took the job' }
$suiteModes = [IO.File]::ReadAllText((Join-Path (Split-Path $PSScriptRoot -Parent) 'overnight-suite.ps1'))
if ($suiteModes -notmatch 'ColdModes' -or $suiteModes -notmatch '-split') { Write-Output '  FAIL the cold doors are fixed in the file, so a measured door cannot be chosen without editing the suite'; $fail++ }
else { Write-Output '  ok   the cold doors are chosen and split per run' }
if ($suiteModes.IndexOf("'shutdown','detached'") -lt 0) { Write-Output '  FAIL an unknown door name would reach the tablet instead of stopping the run'; $fail++ }
else { Write-Output '  ok   an unknown door name stops the run before the tablet' }
# The budget ul115 exists to arm: an argument in the ADT tail past the 1023-byte kern.bootargs clip arms nothing, so the
# kernel's own line is the only proof. A bite is the safety net rather than the restart that was asked for, and a round that
# reads it as a clean restart would let the acceptance pass report a door it never used.
$armLine = 'piano-restart-failover: armed for the reboot_kernel restart: the tablet resets on its own if it is still here at 120 s'
$hold    = 'piano-restart-failover: watchdog held from the restart''s start, petted only as its stages advance'
$overrun = 'piano-restart-budget: the reboot_kernel restart begun at 96512 ms is 130000 ms past its 120 s budget; last stage completed: notify process exit'
$bite    = 'piano-restart-budget: the watchdog is not petted any more, so its 32 s bite ends this restart'
$echo    = 'piano-restart-failover: a restart that is still here 120 s later resets on its own (0: off)'
Check 'a budget the watchdog ended' (Grade-Restart (Lines @($began, $stall, $torn, $flags, $opt0, $armLine, $hold, $overrun, $bite))).State 'BITTEN'
Check 'the bite outranks the park it ends' (Grade-Restart (Lines @($opt0, $bite))).State 'BITTEN'
Check 'the handler still outranks the bite' (Grade-Restart (Lines @($opt0, $bite, $handler))).State 'RESET'
# ul224-cold1, 2026-12-11 03:10:37: the trigger file carries the halt line the board itself printed, and a grader that cannot
# read it calls a board that was back in twenty seconds a restart that was never asked for, and then sits out its
# whole healthy window waiting for a boot that already happened.
$consoleRestart = 'piano-halt: console-restart'
Check 'the console reset is a reset' (Grade-Restart (Lines @('reset', 'restarting', $consoleRestart))).State 'CONSOLE-RESET'
Check 'the PSCI handler still outranks the console reset' (Grade-Restart (Lines @($consoleRestart, $handler))).State 'RESET'

Check 'an armed budget is reported' (Grade-Restart (Lines @($began, $armLine))).Armed $true
Check 'the boot echo is the budget being read' (Grade-Restart $echo).Armed $true
Check 'a budget the kernel never read is unarmed' (Grade-Restart (Lines @($began, $opt0))).Armed $false
# The trigger has to land inside a window the round's own capture owns: COM5 has one owner, and ul224-cold1 (2026-12-11)
# reset the board while its capture was still failing to open the port, then graded a 20-second reboot as never asked for.
if ($cbr -notmatch 'ports=\(\[1-9\]\)') { Write-Output '  FAIL the cold round triggers without waiting for its capture to own COM5'; $fail++ }
else { Write-Output '  ok   the cold round waits for its capture to own COM5 before the trigger' }

if ($cbr -notmatch 'restart budget: ') { Write-Output '  FAIL the cold round never says whether the budget reached the kernel'; $fail++ }
else { Write-Output '  ok   the cold round says whether the budget reached the kernel' }
if ($cbr -notmatch 'piano-restart-failover: \(armed for the|a restart that is still here') { Write-Output '  FAIL the cold round does not look for the kernel''s own budget line'; $fail++ }
else { Write-Output '  ok   the cold round looks for the kernel''s own budget line' }
# m1211c1, m1211c2, m1211c3 (2026-12-11 13:06, 13:12, 13:33), quoted from logs/usb-console/m1211c2-com.log: the opt-0 line,
# then the capture losing COM5, then a fresh boot banner twenty seconds later, and no PE_halt_restart anywhere in the file,
# because the CDC-ACM console is stopped before PSCI SYSTEM_RESET. A grader that only knows the handler line called all three
# clean cold boots parks, and the acceptance pass reported a restart fault that never happened.
$closed  = '### 13:12:17.734 CLOSED COM5'
$gone    = '### 13:12:17.806 open failed COM5 : port COM5 does not exist'
$reopen  = '### 13:12:41.328 OPEN COM5'
$banner  = "PianoDwc3: piano kernel console on USB (piano-usb=2); the retained boot log follows. Type 'help'."
$reason  = 'reset-reason: previous boot invalid (unknown reset cause)'
Check 'a boot banner after the ask is a restart' (Grade-Restart (Lines @($began, $torn, $flags, $opt0, $closed, $gone, $reopen, $banner, $reason))).State 'RESTARTED'
Check 'the lost port alone is not a park' (Grade-Restart (Lines @($began, $torn, $flags, $opt0, $closed, $gone))).State 'RESETTING'
Check 'a park keeps its port and keeps printing' (Grade-Restart (Lines @($began, $stall, $torn, $flags, $opt0, $idle))).State 'PARK'
Check 'an earlier boot does not vouch for this restart' (Grade-Restart (Lines @($banner, $reason, $began, $torn, $flags, $opt0, $idle))).State 'PARK'
Check 'the handler still outranks the boot banner' (Grade-Restart (Lines @($opt0, $closed, $handler, $gone, $reopen, $banner))).State 'RESET'
Check 'the bite still outranks the boot banner' (Grade-Restart (Lines @($opt0, $bite, $closed, $gone, $reopen, $banner))).State 'BITTEN'
Check 'the console reset still outranks the boot banner' (Grade-Restart (Lines @($consoleRestart, $closed, $gone, $reopen, $banner))).State 'CONSOLE-RESET'
# The park wait counted lines out of a window capped at 3000 lines, and the boot after a reset replays the retained log into
# it, so a restarting board and a parked one both looked frozen. It counts bytes in the file now.
$cb = [IO.File]::ReadAllText((Join-Path (Split-Path $PSScriptRoot -Parent) 'cold-boot-round.ps1'))
if ($cb -match 'parkLines2 = @\(\(Get-Content \$log -Tail 3000') { Write-Output '  FAIL the park wait still counts lines out of the capped tail window'; $fail++ }
else { Write-Output '  ok   the park wait measures the capture itself, so a replayed boot log cannot look frozen' }

# The shell door is the one mode that must not use the round's COM5: that port is PianoDwc3's kernel monitor, whose command
# table has no shutdown, and m1212c3 (2026-12-12 02:33:06) waited its whole healthy window on a restart that had been typed
# there. The root shell is the user pipe, and piano-shell.ps1 is the tool that finds it.
$shellDoor = [regex]::Match($cb, "(?s)'shell'\s+\{.*?\r?\n  \}").Value
# The comment in that branch names the monitor port it no longer uses, so grade the code the branch runs.
$shellCall = (($shellDoor -split [char]10 | Where-Object { $_.Trim() -notmatch '^#' }) -join [char]10)
if ($shellCall -notmatch 'piano-shell\.ps1' -or $shellCall -match 'piano-console\.ps1') { Write-Output '  FAIL the shell door still types the shutdown at the kernel monitor'; $fail++ }
else { Write-Output '  ok   the shell door asks the user-pipe root shell' }
if ($fail) { throw ('restart evidence: ' + $fail + ' check(s) failed') }
Write-Output 'restart evidence: all checks passed'
