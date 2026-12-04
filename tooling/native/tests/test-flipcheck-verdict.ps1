# Can a boot that decodes the glass upside down pass? The verdict is sliced out of tooling/native/touch-flip-check.ps1 at run
# time and fed orientation lines in the shape PianoTouch.cpp:2360 prints, because the finger-based axis leg cannot run unattended
# and injection enters after the flip. This is the row that catches "the touch is upside down again" without anyone at the panel.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-flipcheck-verdict.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$src = [IO.File]::ReadAllText('tooling\native\touch-flip-check.ps1')
$h = $src.IndexOf('# --- the flip verdict'); $z = $src.IndexOf('# --- end of the flip verdict ---')
if ($h -lt 0 -or $z -le $h) { throw 'the flip verdict block is no longer marked in touch-flip-check.ps1' }
. ([scriptblock]::Create($src.Substring($h, $z - $h)))
$good = FlipVerdict 'orientation: flip X 0, Y 1 (auto by the build; panel BOE by calibration), position calibrated' 'piano-touch-stage = 7'
if ($good.State -ne 'PASS') { throw ('this unit is mounted Y-reversed, so that line is a pass: ' + $good.Why) }
$down = FlipVerdict 'orientation: flip X 0, Y 0 (auto by the panel; panel CSOT by gpio100)' '7'
if ($down.State -ne 'FAIL' -or $down.Why -notmatch 'lands at the bottom') { throw ('a boot that follows the processor Y has to say what the finger will feel: ' + $down.Why) }
if ($down.Why -notmatch 'gpio100') { throw ('the verdict has to quote the boot own reasoning about which panel it thinks this is: ' + $down.Why) }
$wide = FlipVerdict 'orientation: flip X 1, Y 1 (explicit)' '7'
if ($wide.State -ne 'FAIL' -or $wide.Why -notmatch 'flips X') { throw ('this panel never needs X flipped: ' + $wide.Why) }
$late = FlipVerdict '' 'piano-touch-stage = 3'
if ($late.State -ne 'FAIL' -or $late.Why -notmatch 'never reached the glass') { throw ('a driver that stopped early is a failure, not a note: ' + $late.Why) }
$dead = FlipVerdict '' ''
if ($dead.State -ne 'FAIL' -or $dead.Why -notmatch 'IORegistry') { throw ('no driver at all has to be named: ' + $dead.Why) }
$odd = FlipVerdict 'orientation: reversed Y for this glass' ''
if ($odd.State -ne 'FAIL' -or $odd.Why -notmatch 'not the shape') { throw ('a line whose shape moved has to fail loudly rather than pass: ' + $odd.Why) }
Write-Output 'flip verdict: all checks passed'