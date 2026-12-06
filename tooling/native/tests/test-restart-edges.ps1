# Does a restart round wait for the board to actually go down before it grades the restart?
#
# ul140nr (2026-12-06 19:18) asked twice and got one PASS "self-healed in 0s" and one FAIL-2 "the boot time did not
# move". Both came from one harness shape: Wait-Back starts its own clock and returns macos the moment ssh answers, and
# the moment after `shutdown -r now` the old boot is still alive. So the round measured how fast ssh answered instead of
# how long the restart took, and then failed a board that was mid-restart; the board takes about 100-150 s. A round that
# never sees the down edge cannot tell a self-healed restart from a board that was never restarted at all.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-restart-edges.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$nr = [IO.File]::ReadAllText('tooling\native\normal-restart-round.ps1')
if ($nr -notmatch 'function Wait-Down') { throw 'the round has no down edge, so it grades one ssh answer as a restart' }
$i = $nr.IndexOf('issuing /sbin/shutdown -r now')
if ($i -lt 0) { throw 'the round no longer issues the restart it grades' }
$d = $nr.IndexOf('$down = Wait-Down', $i)
if ($d -lt 0) { throw 'the round goes from the restart command straight to a single sample' }
$b = $nr.IndexOf('$back = Wait-Back', $d)
if ($b -lt 0) { throw 'the restart phase never waits for the board to come back' }
if ($nr.IndexOf('FAIL-6') -lt 0) { throw 'a board that never went down is not graded as its own failure' }
if ($nr -notmatch 'secs = \$down\[1\] \+ \$back\[1\]') { throw 'the graded span is not command-to-back, so a fast ssh answer still reads as a self-healed restart' }
if ($nr -notmatch 'post\.boot -gt 0 -and \$post\.boot -le \$pre\.boot') { throw 'PASS no longer requires the board own kern.boottime to have moved' }
Write-Output 'restart edges: all checks passed'
