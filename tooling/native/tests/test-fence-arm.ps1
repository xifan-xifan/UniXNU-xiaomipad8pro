# The fence arm is the one A/B on the flip path that needs no reflash, and it is only worth running if a boot without the
# OID says so: an arm that quietly runs twice with the same setting is the choppiness measured twice, which is the ul49 defer
# arm all over again. These pins keep the two files that share the strings agreeing, and keep the refusals louder than the
# numbers.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-fence-arm.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$leg = [IO.File]::ReadAllText('tooling/native/fullscreen-leg.ps1')
$daily = [IO.File]::ReadAllText('tooling/native/daily-checks.ps1')
$acc = [IO.File]::ReadAllText('tooling/native/acceptance-summary.ps1')
$suite = [IO.File]::ReadAllText('tooling/native/overnight-suite.ps1')

if ($leg -notmatch '\[switch\]\$FenceAB') { throw 'the leg no longer offers the fence pair' }
if ($leg -notmatch '\[int\]\$FenceMode = -1') { throw 'the leg lost its do-not-touch default, so a plain churn would move a kernel knob' }
foreach ($arm in @('fencelegacy', 'fencedeadline')) {
  if (([regex]::Matches($leg, "'" + $arm + "'")).Count -lt 2) { throw ($arm + ' is not carried through both the run and the summary of the pair') }
}
if ($leg -notmatch 'machdep\.native_gop_fence_deadline') { throw 'the leg no longer names the knob it turns' }
if (-not $leg.Contains('fence arm refused')) { throw 'a boot without the OID is no longer refused, and two identical profiles would pass as an A/B' }
if (-not $leg.Contains('reads back')) { throw 'the arm no longer proves the kernel took the value' }
if (-not $leg.Contains('fence arm: putting back')) { throw 'the leg can leave the machine on the arm it last measured' }
$legText = $leg -replace "`r`n", "`n"
$start = $legText.IndexOf('if ($FenceAB)')
$stop = $legText.IndexOf("`n  exit 0", $start)
if ($start -lt 0 -or $stop -le $start) { throw 'the fence pair block cannot be found, so its contents cannot be checked' }
$ab = $legText.Substring($start, $stop - $start)
if (-not $ab.Contains('FenceMode = $arm[1]')) { throw 'the pair no longer hands each arm its own fence setting' }
if ($ab -match "'-FenceAB'") { throw 'the pair re-passes -FenceAB, which would recurse instead of running two arms' }

if ($daily -notmatch 'fullscreen-leg\.ps1[^\r\n]*-FenceAB') { throw 'the daily round no longer runs the fence pair' }
if ($daily -notmatch 'if \(\$FenceAB\)') { throw 'the fence pair is no longer behind its own switch' }
if (-not $daily.Contains("fence A/B: UNKNOWN")) { throw 'a fence round that printed nothing is no longer distinguishable from a round that measured something' }
if ($acc -notmatch 'the churn with the fence wait legacy and deadline-based') { throw 'the acceptance table lost the fence row' }
if (-not $acc.Contains("'fence arm refused'")) { throw 'the table would read a refused arm as evidence' }
if ($suite -notmatch "'-FenceAB'") { throw 'the nightly suite never asks for the fence pair, so the row could only ever be missing' }
Write-Output 'fence arm: all checks passed'
