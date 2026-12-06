# Can a boot that only shows bilibili's bar under the pointer still pass? The row is sliced out of
# tooling/native/acceptance-summary.ps1 at run time and fed flip A/B lines in the shape
# tooling/native/daily-checks.ps1 prints, because no harness can decide the row without a board. The
# three files share exactly three strings, and this pins them so a rename cannot silently un-wire
# the arm (the same failure mode as the ul49 defer arm, which measured nothing and did not say so).
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-flip-arm.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$acc = [IO.File]::ReadAllText('tooling\native\acceptance-summary.ps1')
$dc = [IO.File]::ReadAllText('tooling\native\daily-checks.ps1')
$cop = [IO.File]::ReadAllText('tooling\native\control-on-panel-check.ps1')
if (-not ($cop -match '\[int\]\$FlipLossless = -1')) { throw 'the board leg has no -FlipLossless to hand' }
if (-not ($cop -match 'flip counters at the end: ')) { throw 'the board leg no longer prints the counters the row reads' }
if (([regex]::Matches($cop, 'Restore-Flip')).Count -lt 3) { throw 'every way out of the leg has to put the switch back' }
if ($cop -notmatch 'usb-console.resident') { throw 'the flip counters are read from the unified log, which cannot decode the driver''s %llu values, so the row cannot carry a number' }
if ($cop -notmatch 'grep NativeGopDisplay') { throw 'the flip counter read takes the last line of a query whose predicate also matches the query itself, so it reads the log command instead of the driver' }
if (-not ($cop -match 'sysctl -w machdep.native_gop_flip_lossless')) { throw 'the switch is not being written' }
if ($dc -notmatch '-FlipLossless \$arm\[1\]') { throw 'daily-checks no longer runs the two arms' }
if ($dc -notmatch 'L \(''flip A/B \('' \+ \$arm\[0\] \+ ''\): ''') { throw 'the daily line changed shape, and the row reads it by that shape' }
if ($dc -notmatch 'flips='' \+ \$fc\.Groups\[1\]\.Value') { throw 'the arm has to carry the driver''s own flip count, or the A/B cannot be shown to have landed' }
if ($acc -notlike '*flip A/B \((flipped|copied)\)*') { throw 'the row no longer looks for both arms by that shape' }
$h = $acc.IndexOf('# --- the flip arm verdict'); $z = $acc.IndexOf('# --- end of the flip arm verdict ---')
if ($h -lt 0 -or $z -le $h) { throw 'the flip arm verdict is no longer marked in acceptance-summary.ps1' }
. ([scriptblock]::Create($acc.Substring($h, $z - $h)))
$both = @('12:00:01 | flip A/B (flipped): PASS | flip mode: 4520 swaps flipped', '12:04:01 | flip A/B (copied): PASS | flip mode: 0 swaps flipped')
if ((FlipArm $both).State -ne 'PASS') { throw 'a bar that shows on both paths is the pass this row is for' }
$flipped = @('12:00:01 | flip A/B (flipped): FAIL | flip mode: 4520 swaps flipped', '12:04:01 | flip A/B (copied): PASS | flip mode: 0 swaps flipped')
$v = FlipArm $flipped
if ($v.State -ne 'FAIL' -or $v.Why -notmatch 'while PianoDpu is flipping') { throw ('the arm that loses the bar has to name the flip path: ' + $v.Why) }
$copied = @('12:00:01 | flip A/B (flipped): PASS | x', '12:04:01 | flip A/B (copied): FAIL | x')
if ((FlipArm $copied).Why -notmatch 'the copier is the one losing it') { throw 'the other arm has to name the copier instead' }
$one = @('12:00:01 | flip A/B (flipped): PASS | x')
if ((FlipArm $one).State -ne 'missing') { throw 'one arm is not an A/B, and has to be reported as missing rather than passed' }
$none = FlipArm @()
if ($none.State -ne 'missing' -or $none.Why -notmatch 'only 0 did') { throw 'a pass with no arms at all has to say so: ' + $none.Why }
$other = @('12:00:01 | flip A/B (flipped): UNKNOWN | flip arm: FAIL - machdep.native_gop_flip_lossless is not there', '12:04:01 | flip A/B (copied): UNKNOWN | x')
if ((FlipArm $other).State -ne 'FAIL') { throw 'a boot without the switch must not read as an evidence row' }
Write-Output 'flip arm: all checks passed'