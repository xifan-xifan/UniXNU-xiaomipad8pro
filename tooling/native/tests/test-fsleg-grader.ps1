# Does the fullscreen leg grade an animation the way it claims? Nothing here is a copy of the leg's parsing: the block is
# sliced out of tooling/native/fullscreen-leg.ps1 at run time and fed two profiles in the harness's own words, one clean and
# one with the panel showing nothing for two whole 100 ms. A clean round must pass, a blanked one must fail and say so.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-fsleg-grader.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
$leg = Get-Content -Raw 'tooling\native\fullscreen-leg.ps1'
$i = $leg.IndexOf('# The animation, in the instrument''s own words.')
$j = $leg.IndexOf('$pageFull = @(')
if ($i -lt 0 -or $j -le $i) { throw 'the animation block is no longer where this test expects it in fullscreen-leg.ps1' }
$block = $leg.Substring($i, $j - $i)
$read = '$anim = ((Board ("cat /Users/Shared/" + $Tag + "-fs.txt") 2>&1) -join "`n")'
if (-not $block.Contains($read)) { throw 'the block no longer reads the harness log through Board(), so this test no longer tests it' }
$block = $block.Replace($read, '$anim = $fixtureText')

# Exactly what tooling/native/piano-fs-loop.m prints (the clean row was taken on the build Mac at 60 Hz, med 6).
$fixtureText = @"
fs: toggle 1 issued at 4204
fs: transition enter 412 ms frames 49 of 50
fs: profile enter 100ms min 5 med 6: 6 6 7 6 5 6 6 7 5 6 7 5 7 5 6 7 5 7 6 5
"@
$script:lines = @(); $verdict = 'PASS'
function L([string]$m) { $script:lines += $m }
. ([scriptblock]::Create($block))
if ($verdict -ne 'PASS') { throw ('a steady churn must not be called choppy, got ' + $verdict) }
if (-not (@($script:lines | Where-Object { $_ -match 'stall-buckets 0 of 20' }).Count)) { throw ('a clean profile must read zero stall buckets: ' + ($script:lines -join ' | ')) }
if (@($script:lines | Where-Object { $_ -match 'whole 100 ms' }).Count) { throw 'a clean profile must not be reported as blanking the panel' }

$fixtureText = @"
fs: transition exit 1180 ms frames 21 of 142
fs: profile exit 100ms min 0 med 6: 6 6 0 0 3 6 6 6 6 6 6 6 6 6 6 6 6 6 6 6
"@
$script:lines = @(); $verdict = 'PASS'
. ([scriptblock]::Create($block))
if ($verdict -ne 'FAIL') { throw ('a transition in which the panel showed nothing for 200 ms must fail, got ' + $verdict) }
if (-not (@($script:lines | Where-Object { $_ -match 'stall-buckets 2 of 20' }).Count)) { throw ('two buckets under half the median must be counted: ' + ($script:lines -join ' | ')) }
if (-not (@($script:lines | Where-Object { $_ -match 'profile exit ' }).Count)) { throw ('every profile line must name the transition it belongs to: ' + ($script:lines -join ' | ')) }
if (-not (@($script:lines | Where-Object { $_ -match 'exit 1180 ms 21/142 frames' }).Count)) { throw 'the frames the panel got must be read next to the frames it was owed' }
# The sound rule, sliced the same way. A stop that lands before the harness has written anything, or after it has printed
# fs: done, belongs to another player's teardown; only a stop in the middle of a live churn is the owner's bug. This is the
# rule that called the ul96fsglass round a failure at t+4 s while its harness file was still empty.
$ak = $leg.IndexOf('# --- the audio rule')
$az = $leg.IndexOf('# --- end of the audio rule ---')
if ($ak -lt 0 -or $az -le $ak) { throw 'the audio rule is no longer marked in fullscreen-leg.ps1' }
. ([scriptblock]::Create($leg.Substring($ak, $az - $ak)))
$dying = @('1,2,1000,0', '2,3,9000,0')
if ((AudioGrade 'fs: toggle 2 issued at 8000' $dying).Verdict -ne 'FAIL') { throw 'a stop in the middle of a live churn is the reported bug and must fail' }
if ((AudioGrade '' $dying).Verdict -ne 'PENDING') { throw 'a stop with no harness output at all must not be graded' }
if ((AudioGrade 'fs: beat 30408 dl=120.0' $dying).Verdict -ne 'FAIL') { throw 'a page still beating is a page still churning' }
$settled = AudioGrade 'fs: done toggles=6 entered=3 exited=3' $dying
if ($settled.Verdict -ne 'PASS') { throw 'the teardown of a finished round is not a regression' }
if (-not $settled.Reason) { throw 'a round that passes on that reasoning has to say so' }
if ((AudioGrade 'fs: start clip=x' @('1,3,500,0', '2,2,1000,0')).Verdict -ne 'PREV') { throw 'a stop before this round start is another player teardown' }
$quiet = AudioGrade 'fs: start clip=x' @()
if ($quiet.Verdict -ne 'PENDING' -or -not $quiet.Reason) { throw 'a round with no start record has to say the sample has not reached the DSP' }
# The four hops, sliced the same way. These are the driver's own words (package/NativeGopDisplay/NativeGopDisplay.cpp:1496-1502
# with the GOPLOG format applied), so a regex that stops matching the printed line fails here rather than quietly reporting
# "nothing to attribute" on the board.
$hk = $leg.IndexOf('# --- the hop rule'); $hz = $leg.IndexOf('# --- end of the hop rule ---')
if ($hk -lt 0 -or $hz -le $hk) { throw 'the hop rule is no longer marked in fullscreen-leg.ps1' }
. ([scriptblock]::Create($leg.Substring($hk, $hz - $hk)))
$flipArm = @('and the four hops of those swaps (mean over 214, then max): programmed to the copy thread 3200 us (9000), to the GPU fence 1200 us (5000), to the flip latched 6100 us (8300), to jobDoneAction running 400 us (1500)')
$fenceArm = @('and the four hops of those swaps (mean over 90, then max): programmed to the copy thread 900 us (2000), to the GPU fence 7400 us (12000), to the flip latched 300 us (900), to jobDoneAction running 200 us (600)')
$hf = HopRule $flipArm
if ($hf.Count -ne 1 -or $hf.Flip -ne 6100 -or $hf.Take -ne 3200) { throw ('the four means are not read out of the printed line: ' + $hf.Text) }
if ($hf.Why -notmatch 'the wait for the latch owns the period') { throw ('a latch-heavy round must be attributed to the flip path: ' + $hf.Why) }
$hg = HopRule $fenceArm
if ($hg.Why -notmatch 'holds a frame past its deadline') { throw ('a fence-heavy round must be attributed to the GPU: ' + $hg.Why) }
$two = HopRule ($flipArm + $fenceArm)
if ($two.Count -ne 2 -or $two.Swaps -ne 304) { throw ('two reports must average over their own swap counts: ' + $two.Text) }
$none = HopRule @('period 10000 ms: 1200 VBL ticks')
if ($none.Count -ne 0 -or $none.Text -notmatch 'capture-com') { throw 'a missing console has to name the capture that would have held it' }
# A report whose own hop cannot be a frame waiting has to be left out rather than averaged in. 15 of the 666 reports of
# 2026-12-04 printed take 7753990783402 us, because the four stamps could come from different passes; one such row buries
# every real report in a mean, and the acceptance pass runs on a set that predates the driver's own fHopStale guard.
$dirty = @($flipArm[0], 'and the four hops of those swaps (mean over 44, then max): programmed to the copy thread 7753990783402 us (12000000000000), to the GPU fence 7400 us (12000), to the flip latched 300 us (900), to jobDoneAction running 200 us (600)')
$hd = HopRule $dirty
if ($hd.Count -ne 1) { throw ('an impossible report must be left out, not averaged: ' + $hd.Text) }
if ($hd.Text -notmatch '1 impossible report') { throw ('the round has to say it dropped a report: ' + $hd.Text) }
if ($hd.Why -notmatch 'the wait for the latch owns the period') { throw ('dropping the impossible row must not move the attribution away from the latch: ' + $hd.Why) }
$allBad = HopRule @('and the four hops of those swaps (mean over 3, then max): programmed to the copy thread 7753990783402 us (9), to the GPU fence 7753990783402 us (9), to the flip latched 7753990783402 us (9), to jobDoneAction running 7753990783402 us (9)')
if ($allBad.Count -ne 0 -or $allBad.Text -notmatch 'fHopStale') { throw ('when every report is impossible the rule must say the driver predates the guard: ' + $allBad.Text) }
Write-Output 'fsleg grader: all checks passed'
