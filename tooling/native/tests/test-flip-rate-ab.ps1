# The flip arm's verdict is graded from two numbers the same boot produced, and the wrong answer is a missing arm read as a tie.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-flip-rate-ab.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
. (Join-Path $PSScriptRoot '..\flip-rate-ab.ps1')
$script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail) {
  if ($Ok) { Write-Output ('ok   ' + $Name) } else { $script:fail++; Write-Output ('FAIL ' + $Name + ' | ' + $Detail) }
}

$slow = Grade-FlipRate 12 41
Check 'the copier losing frames in the worst second is a failure' ($slow.Verdict -eq 'FAIL') ('graded ' + $slow.Verdict + ': ' + $slow.Line)
Check 'the failure quotes both arms' ($slow.Line -match 'flip worst 12' -and $slow.Line -match 'copier worst 41') $slow.Line
Check 'the failure names the switch it indicts' ($slow.Line -match 'native-gop-display-flip-lossless') $slow.Line
$even = Grade-FlipRate 40 41
Check 'one frame of run-to-run noise is not a verdict' ($even.Verdict -eq 'PASS') ('graded ' + $even.Verdict + ': ' + $even.Line)
$tight = Grade-FlipRate 41 42 0
Check 'the tolerance belongs to the caller' ($tight.Verdict -eq 'FAIL') ('graded ' + $tight.Verdict + ': ' + $tight.Line)
$gone = Grade-FlipRate 40 $null
Check 'an arm that never reported is missing, not a pass' ($gone.Verdict -eq 'missing') ('graded ' + $gone.Verdict + ': ' + $gone.Line)
$both = Grade-FlipRate $null $null
Check 'two silent arms are missing too' ($both.Verdict -eq 'missing') ('graded ' + $both.Verdict + ': ' + $both.Line)
$prose = '09:11:02 | round: 6 presses, worst one-second presentation count 37 (a second with nothing new on the panel reads as a low number here)'
Check 'the arm number is read out of the sentence the round wrote' ((Read-FlipArmWorst $prose) -eq 37) ('read ' + (Read-FlipArmWorst $prose))
$twolines = 'worst one-second presentation count 12 (a) and later worst one-second presentation count 8 (b)'
Check 'the last round in a log wins' ((Read-FlipArmWorst $twolines) -eq 8) ('read ' + (Read-FlipArmWorst $twolines))
$oid = '09:11:02 | flip arm: wanted 1, before sysctl: unknown oid'
Check 'a boot with no round is null, not zero' ($null -eq (Read-FlipArmWorst $oid)) ('read [' + (Read-FlipArmWorst $oid) + ']')
$moved2 = "10:00:00 | press 1 chrome: top band 0-96 px: 41.0% of 4000 sampled px differ beyond 24, mean |delta| 88; chrome changed: True" + [char]10 + "10:00:06 | press 2 chrome: top band 0-96 px: 0.0% of 4000 sampled px differ beyond 24, mean |delta| 0; chrome changed: False"
Check 'the arm counts only the presses that moved the page' ((Read-FlipArmPresses $moved2) -eq 1) ('counted ' + (Read-FlipArmPresses $moved2))
$still = "10:00:00 | press 1 chrome: top band 0-96 px: 0.0% of 4000 sampled px differ beyond 24, mean |delta| 0; chrome changed: False"
Check 'an arm where nothing moved counts zero' ((Read-FlipArmPresses $still) -eq 0) ('counted ' + (Read-FlipArmPresses $still))
Check 'a log without presses counts zero' ((Read-FlipArmPresses 'flip arm: wanted 1, was 0') -eq 0) ('counted ' + (Read-FlipArmPresses 'nothing'))

Check 'the table reads a slower copier as FAIL' ((Grade-FlipRow $slow.Line) -eq 'FAIL') $slow.Line
Check 'the table reads parity as PASS' ((Grade-FlipRow $even.Line) -eq 'PASS') $even.Line
Check 'the table reads a silent arm as missing' ((Grade-FlipRow $gone.Line) -eq 'missing') $gone.Line
Check 'an absent line is missing' ((Grade-FlipRow '') -eq 'missing') 'empty'

if ($script:fail) { Write-Output ('FAILURES: ' + $script:fail); exit 1 }
Write-Output 'flip rate arm: all checks passed'
