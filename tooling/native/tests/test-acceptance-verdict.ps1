# Does the acceptance record say what it means? The verdict block is sliced out of tooling/native/acceptance-summary.ps1 at
# run time and fed rows in the format the summary actually writes, so a gate that reads the STATE column rather than the whole
# line - the old scan called a PASS row open because its evidence said "no missing frames" - is pinned here.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-acceptance-verdict.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$src = [IO.File]::ReadAllText('tooling\native\acceptance-summary.ps1')
$h = $src.IndexOf('# --- the acceptance verdict'); $z = $src.IndexOf('# --- end of the acceptance verdict ---')
if ($h -lt 0 -or $z -le $h) { throw 'the acceptance verdict block is no longer marked in acceptance-summary.ps1' }
. ([scriptblock]::Create($src.Substring($h, $z - $h)))
$green = @(AcceptanceVerdict @('| cold boot 1 | PASS | cold-boot-round: PASS |', '| legs that ended non-zero | none | (none) |', '| the glass arm | evidence | two profiles |'))
if ($green.Open -ne 0 -or $green.Line -notmatch '^ACCEPTANCE: PASS \(2 green rows, 1 measurement rows\)') { throw ('green rows must add up: ' + $green.Line) }
$wordOnly = AcceptanceVerdict @('| presented cadence while animating | PASS | piano-frametime: no missing frames at all |')
if ($wordOnly.Open -ne 0) { throw ('a PASS row whose evidence merely contains the word missing is not open: ' + $wordOnly.Line) }
$one = AcceptanceVerdict @('| cold boot 1 | FAIL | round rescued its own slot |', '| touch axes | PASS | ud right, lr right |')
if ($one.Open -ne 1 -or $one.Line -notmatch 'cold boot 1=FAIL') { throw ('a FAIL row must be named: ' + $one.Line) }
$states = AcceptanceVerdict @('| a | not run | - |', '| b | see quotes | exit=1 |', '| c | weak (boottime only) | - |')
if ($states.Open -ne 3) { throw ('not run, see quotes and weak are all open: ' + $states.Line) }
$many = @(); foreach ($i in 1..12) { $many += ('| row ' + $i + ' | missing | (none) |') }
$trunc = AcceptanceVerdict $many
if ($trunc.Open -ne 12 -or $trunc.Line -notmatch '\+4 more') { throw ('a long open list has to be named and shortened: ' + $trunc.Line) }
Write-Output 'acceptance verdict: all checks passed'
