# The kernel monitor as a second door out of a parked restart, judged only by what the kernel itself said.
#
# A restart that stops after the processes are killed leaves the kernel alive, the network stack answering, sshd gone, and
# neither fastboot nor adb present (docs/results-2026-12-04-the-console-monitor-goes-silent-in-the-parked-restart-so-the-unattended-door-needs-the-power-key.md).
# Inside that state the only thing that could still restart the board is PianoDwc3's monitor command path, and on
# 2026-12-04 it was seen both alive and mute: the port opened and replayed the live counter threads, the typed line reached
# the kernel, and no handler answered. So the door is worth trying and is not worth assuming, and the difference has to be
# read off the kernel's own words rather than off bytes coming out of the port.
#
# Two traps, both of which have their own fixture in tooling/native/tests/test-monitor-door.ps1. Opening the port replays the
# whole retained boot log, so an older "restarting" from this same boot - which is exactly what a retried pass leaves behind -
# can be read as a door that opened; and a search for the typed line can land inside a counter line ("unknown command: reset
# fastboot", or PianoPower's own "uptime=31423565"). So the probe is a token only we send, and the reply is read from the line
# where our typed command stands on its own line, not from anywhere the words happen to appear.
#
#   . (Join-Path $PSScriptRoot 'monitor-door.ps1')
#   $door = Try-MonitorFastboot -Port COM5
#   if ($door.Verdict -eq 'landed') { ... }
#
# `reset fastboot` writes the PMIC restart reason before restarting (package/PianoDwc3/PianoDwc3.cpp:850), so a kernel that
# takes it lands in ABL fastboot, where a host opens the door without a hand on the power key.

# The kernel's reply to a command it does not know repeats the command back. Sending a token only we send therefore proves
# the handler is alive without depending on the port's echo setting.
function MonitorProbeVerdict([string]$reply, [string]$token) {
  if ([string]::IsNullOrEmpty($reply)) { return 'dead' }
  foreach ($line in ($reply -split "\r?\n")) {
    if ($line -match ('unknown command: ' + [regex]::Escape($token))) { return 'alive' }
  }
  return 'dead'
}

# What came after the line that IS our typed command. The kernel's own replies can begin with the same words ("reset
# fastboot: SDAM write failed"), so the anchor is a whole line rather than a prefix. Empty tail means the port replayed its log and the kernel never
# echoed the line back, which is a mute command path and not a slow one.
function MonitorLineTail([string]$reply, [string]$sent) {
  if ([string]::IsNullOrEmpty($reply)) { return '' }
  $lines = @($reply -split "\r?\n")
  for ($i = $lines.Count - 1; $i -ge 0; $i--) {
    if ($lines[$i].Trim() -eq $sent) { return (($lines | Select-Object -Skip ($i + 1)) -join "`r`n") }
  }
  return ''
}

function MonitorDoorVerdict([string]$tail) {
  if ($tail -match 'SDAM write failed') { return 'refused' }
  if ($tail -match 'unknown command') { return 'refused' }
  if ($tail -match 'restart reason: bootloader') { return 'landed' }
  if ($tail -match 'restarting') { return 'landed' }
  return 'silent'
}

# Two exchanges: prove the command path answers, then ask it for the restart. A mute handler is reported as such rather than
# as a PMIC that refused, because those two need different next steps.
function Try-MonitorFastboot([string]$Port = 'COM5', [int]$WaitSeconds = 12, [string]$OutFile = 'logs\monitor-door.log') {
  $console = Join-Path $PSScriptRoot 'piano-console.ps1'
  $token = 'codexping' + (Get-Date -Format 'HHmmss')
  $probe = ((& $console -Port $Port -Line $token -WaitSeconds $WaitSeconds) | Out-String)
  if ((MonitorProbeVerdict $probe $token) -ne 'alive') {
    return [pscustomobject]@{ Verdict = 'silent'; Probe = 'dead'; Line = ('the monitor port replayed its log but never answered a command (' + $Port + '), so no restart was asked for') }
  }
  $ask = ((& $console -Port $Port -Line 'reset fastboot' -WaitSeconds ($WaitSeconds + 8) -OutFile $OutFile) | Out-String)
  $tail = MonitorLineTail $ask 'reset fastboot'
  $v = MonitorDoorVerdict $tail
  $evidence = (($tail -replace '\s+', ' ').Trim())
  if ($evidence.Length -gt 200) { $evidence = $evidence.Substring(0, 200) }
  $what = switch ($v) {
    'landed' { 'the kernel took reset fastboot, so ABL fastboot is the next state' }
    'refused' { ('the kernel answered and refused: ' + $evidence) }
    'silent' { ('the command path answers the probe but said nothing to the restart, and did not echo it: ' + $evidence) }
    default { $evidence }
  }
  return [pscustomobject]@{ Verdict = $v; Probe = 'alive'; Line = ('monitor ' + $v + ': ' + $what) }
}
