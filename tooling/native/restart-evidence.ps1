# Read what the boot console says about a restart that was asked for, so an unattended round can tell three different
# silences apart. Written after ul113acc-cold1 (2026-12-05 02:15-02:16), where `/sbin/shutdown -r +1` tore userspace down,
# stalled, and left the board alive with no userspace for the rest of the night: the console had the answer the whole time.
#
# The three silences, in the order the console writes them:
#   shutdown DOMAIN_DEACTIVATE -> WRITE_DISABLED            launchd began the teardown
#   WAITING_ON_SHUTDOWN_STALL_REPORT -> TIMEOUT             something in userspace would not exit (60 s stall report)
#   Userspace teardown took: 71007 ms                       how long it took, which is the measurement the fix is judged by
#   Will be calling reboot(2) with flags: 0x0               launchd's fallback asks for a reboot it did not name
#   reboot: pid 1 launchd opt 0 error 0                     the call returned 0: a sync, not a restart -> the board parks
#   piano-psci-halt: PE_halt_restart(1) ... PSCI SYSTEM_RESET   the restart reached the platform handler (k27 0069): this resets
#
# A round that sees the opt-0 line and no handler line cannot become a boot, so it should say PARK and stop rather than
# sit out its healthy window and let every later leg read "board unreachable".
# The restart budget of k27 0080-0083 prints its own story, and two of its lines matter here. The arm line is the proof that
# *this* restart got a watchdog: the boot echo only says the argument was parsed (ul113 printed the echo and still parked at
# 02:15 without a single arm line, which is why the round has to read the restart's own lines rather than the boot's). A bite
# is the safety net, not the door: the board comes back on its own, but the restart itself never finished, so it cannot be
# graded as the clean restart the acceptance pass asks for.
function Grade-Restart([string]$text) {
  $t = if ($text) { $text } else { '' }
  $ms = [regex]::Match($t, 'Userspace teardown took: (\d+) ms').Groups[1].Value
  $reset = ($t -match 'piano-psci-halt: PE_halt_restart\(')
  $opt0 = ($t -match 'reboot: pid 1 launchd opt 0')
  $stall = ($t -match 'WAITING_ON_SHUTDOWN_STALL_REPORT -> TIMEOUT')
  $armed = ($t -match 'piano-restart-failover: (armed for the|a restart that is still here)')
  $bitten = ($t -match 'piano-restart-failover: PSCI SYSTEM_RESET|32 s bite ends this restart')
  $began = ($t -match 'shutdown DOMAIN_DEACTIVATE|System shutdown message')
  $console = ($t -match 'piano-halt: console-restart')   # the USB console asks for its own halt, with no launchd teardown in front of it
  $why = ''
  $state = ''
  if (-not $t.Trim()) {
    $state = 'BLIND'; $why = 'the console said nothing at all, so no claim about this restart is possible'
  } elseif ($reset) {
    $state = 'RESET'; $why = 'the restart reached the platform handler, which is the line that precedes PSCI SYSTEM_RESET'
  } elseif ($bitten) {
    $state = 'BITTEN'; $why = 'the budgeted restart did not finish and the watchdog ended it: the board comes back on its own, but this is the safety net rather than the restart that was asked for'
  } elseif ($console) {
    $state = 'CONSOLE-RESET'; $why = 'the USB console asked for it and the board took it through its own halt path (piano-halt: console-restart): a hard reset, with no userspace teardown to grade'
  } elseif ($opt0) {
    $state = 'PARK'; $why = 'launchd forced reboot(2) with opts 0 and it returned 0: a sync, not a restart, so the board stays alive without userspace until someone power-cycles it'
  } elseif ($stall) {
    $state = 'STALL'; $why = 'userspace would not tear down and launchd timed out, but neither the fallback reboot nor the handler has been seen yet'
  } elseif ($began) {
    $state = 'TEARING-DOWN'; $why = 'launchd began the teardown and has not reached the reboot step in the lines read'
  } else {
    $state = 'NOT-STARTED'; $why = 'the console has no shutdown line at all, so the restart was never asked of the board'
  }
  return [pscustomobject]@{ State = $state; Why = $why; TeardownMs = $ms; Armed = [bool]$armed }
}
