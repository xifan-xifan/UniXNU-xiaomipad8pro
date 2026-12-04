# A monitor door has to be read off the kernel's own reply, and the retained log the port replays on open is full of
# sentences that look like one: an older "restarting", an older "restart reason: bootloader", PianoPower's "uptime=..." and an
# older "unknown command: reset fastboot" all sit in it - and a retried pass leaves exactly those behind in the same boot. A
# verdict taken from the whole capture would then call a mute command path a door that opened. These fixtures pin the token
# probe, the line-anchored tail, the four verdicts, and that the resume pass tries the door before it says a hand is needed.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-monitor-door.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
. (Join-Path (Get-Location) 'tooling/native/monitor-door.ps1')

$token = 'codexping1234'
$replay = @(
  'PianoDwc3: port 0 opened (DTR/RTS 3)',
  'PianoPower: buck: seq=18830 gen=2 link=1',
  'restarting',
  'restart reason: bootloader (ABL fastboot after this reset)',
  'unknown command: reset fastboot (help lists them)',
  'PianoPower: buck-reobserve: PianoBuckReobserveV6 seq=18851 uptime=31423565 tried=0',
  'PianoA830: R3b ACKS at-us=31445344377 a1=1'
) -join "`r`n"

# The port answered with its log and our line went in; the kernel never replied. That is a mute command path.
$probeDead = $replay + "`r`n" + $token + "`r`nPianoPower: buck: seq=18852 gen=2`r`n"
if ((MonitorProbeVerdict $probeDead $token) -ne 'dead') { throw 'a reply that only replays the log reads as a live command path' }
if ((MonitorLineTail $probeDead $token) -notmatch 'seq=18852') { throw 'the tail no longer starts after our own typed line' }

# A handler that answers proves itself with our token, which nothing in a replay could contain.
$probeAlive = $probeDead + ('unknown command: ' + $token + " (help lists them)`r`n")
if ((MonitorProbeVerdict $probeAlive $token) -ne 'alive') { throw 'the token reply is not read as proof that the handler is alive' }

# The trap the whole file exists for: the restart markers are all in the replay and nothing fresh came back.
if ((MonitorDoorVerdict (MonitorLineTail $replay 'reset fastboot')) -ne 'silent') { throw 'the retained replay is being read as a door that opened' }

$taken = $replay + "`r`nreset fastboot`r`nrestart reason: bootloader (ABL fastboot after this reset)`r`nrestarting`r`n"
if ((MonitorDoorVerdict (MonitorLineTail $taken 'reset fastboot')) -ne 'landed') { throw 'a restart the kernel took is not called landed' }

$sdam = $replay + "`r`nreset fastboot`r`nreset fastboot: SDAM write failed (2); not restarting`r`n"
if ((MonitorDoorVerdict (MonitorLineTail $sdam 'reset fastboot')) -ne 'refused') { throw 'a refused PMIC write has to be its own verdict, not a silent port' }

# The kernel repeats our command inside its own reply, so the tail must anchor on the line, not on the words.
$unknown = 'reset fastboot' + "`r`n" + 'unknown command: reset fastboot (help lists them)' + "`r`n"
if ((MonitorDoorVerdict (MonitorLineTail $unknown 'reset fastboot')) -ne 'refused') { throw 'an unknown verb is a handler that is alive and does not know the command' }
if ((MonitorLineTail $replay 'reset fastboot') -ne '') { throw 'a replay line that merely contains the command cannot anchor the tail' }
$echoed = $replay + "`r`nreset fastboot`r`nPianoPower: buck: seq=18853 gen=2`r`n"
if ((MonitorLineTail $echoed 'reset fastboot') -notmatch 'seq=18853') { throw 'the tail no longer starts after our own line' }
if ((MonitorLineTail '' 'reset fastboot') -ne '') { throw 'an empty capture has to give an empty tail' }

$resume = [IO.File]::ReadAllText('tooling/native/resume-and-accept.ps1')
if ($resume -notmatch 'monitor-door\.ps1') { throw 'the resume pass no longer carries the monitor door' }
if ($resume -notmatch 'Try-MonitorFastboot -Port \$MonitorPort') { throw 'the resume pass no longer asks the monitor before it gives up' }
$doorAt = $resume.IndexOf('Try-MonitorFastboot'); $giveUpAt = $resume.IndexOf('exit 5')
if ($doorAt -lt 0 -or $giveUpAt -lt 0 -or $doorAt -gt $giveUpAt) { throw 'the door is tried after the pass has already given up' }
if (-not $resume.Contains("if (`$s -eq 'off')")) { throw 'the door is no longer behind the state where nothing answered, so a healthy board would be restarted by it' }
Write-Output 'monitor door: all checks passed'
