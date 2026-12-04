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
Write-Output 'fsleg grader: all checks passed'
