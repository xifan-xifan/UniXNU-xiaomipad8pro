# The owner's silence is a moving picture with no sound, which on its own only proves the page stopped asking. The row that
# decides otherwise reads a line the driver writes, so this pins the three places that string lives - liveSummary's format in
# package/PianoAudio/AudioDsp.cpp, the shape the rounds log, and the regexes in tooling/native/acceptance-summary.ps1 - and then
# grades the row on lines fed by hand, because no harness can produce a real silence without a board.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-guard-verdict.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$acc = [IO.File]::ReadAllText('tooling\native\acceptance-summary.ps1')
$kext = [IO.File]::ReadAllText('package\PianoAudio\AudioDsp.cpp')
$round = [IO.File]::ReadAllText('tooling\native\fullscreen-audio-round.ps1')
if ($kext -notmatch '"; guard %s%[^\"]*quiet holds %u') { throw 'liveSummary no longer writes the guard state the row reads' }
if ($kext -notmatch 'charger blips held %u') { throw 'the count of held charger blips is gone from the line' }
if ($round -notmatch "L \('live text: '") { throw 'the round no longer logs the line under the name the row grabs' }
$h = $acc.IndexOf('# --- the guard verdict verdict ---'); $z = $acc.IndexOf('# --- end of the guard verdict verdict ---')
if ($h -lt 0 -or $z -le $h) { throw 'the guard verdict is no longer marked in acceptance-summary.ps1' }
. ([scriptblock]::Create($acc.Substring($h, $z - $h)))

$v = GuardVerdict @()
if ($v.State -ne 'missing' -or $v.Why -notmatch '0 line') { throw ('no reads has to be missing: ' + $v.Why) }
$v = GuardVerdict @('12:00:01 | live text: level 9: speaker on (3 starts); frames offered 1, taken 1, dropped 0')
if ($v.State -ne 'missing' -or $v.Why -notmatch 'predates') { throw ('an old build has to say it predates the line: ' + $v.Why) }
$v = GuardVerdict @('12:00:01 | live text: level 9: speaker on; guard run, quiet holds 2')
if ($v.State -ne 'PASS' -or $v.Why -notmatch '1 time') { throw ('a running guard is the evidence: ' + $v.Why) }
$v = GuardVerdict @('12:00:01 | live text: speaker on; guard off: the charger domain restarted or went down, quiet holds 3')
if ($v.State -ne 'FAIL' -or $v.Why -notmatch 'charger domain restarted') { throw ('an off guard has to name its reason: ' + $v.Why) }
$v = GuardVerdict @('12:00:01 | live text: speaker on; guard wait, quiet holds 4', '12:04:01 | live text: speaker on; guard run, quiet holds 5, charger blips held 2')
if ($v.State -ne 'PASS' -or $v.Why -notmatch 'holding through 2') { throw ('a held charger blip has to show in the pass: ' + $v.Why) }
$v = GuardVerdict @('12:00:01 | live text: speaker on; guard none, quiet holds 0')
if ($v.State -ne 'missing' -or $v.Why -notmatch 'no guard at all') { throw ('guard none cannot name a side: ' + $v.Why) }
Write-Output 'guard verdict: all checks passed'
