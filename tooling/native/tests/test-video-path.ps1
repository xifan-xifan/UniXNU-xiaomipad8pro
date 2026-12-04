# The decoder verdict is graded from two IOLog lines, and the wrong answer is the one that reads a missing capture as a pass.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-video-path.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
. (Join-Path $PSScriptRoot '..\video-path.ps1')
$script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail) {
  if ($Ok) { Write-Output ('ok   ' + $Name) } else { $script:fail++; Write-Output ('FAIL ' + $Name + ' | ' + $Detail) }
}

$declined = @(
  'PianoVideoVT V9: inventory version6 avc1 hvc1 ready 1 (pid 412)',
  'PianoVideoVT V9d: HEVC decline pid 412 request 88 size 1920x1080 native-reserve 0 before-PAS-HFI 1 status -12910',
  'PianoVideoVT V9d: HEVC decline pid 412 request 89 size 3840x2160 native-reserve 0 before-PAS-HFI 1 status -12910')
$d = Grade-VideoPath $declined
Check 'a declined HEVC stream is a failure, not a note' ($d.Verdict -eq 'FAIL') ('graded ' + $d.Verdict + ': ' + $d.Line)
Check 'the failure names the size it declined' ($d.Line -match 'first at 1920x1080') $d.Line
Check 'the failure counts every decline in the round' ($d.Line -match '2 HEVC decline\(s\)') $d.Line
Check 'the failure names the software path' ($d.Line -match 'VTDecoderXPCService') $d.Line

$avc = @('PianoVideoVT V9: inventory version6 avc1 ready 1 (pid 412)')
$a = Grade-VideoPath $avc
Check 'the native AVC inventory with no decline passes' ($a.Verdict -eq 'PASS') ('graded ' + $a.Verdict + ': ' + $a.Line)

$n = Grade-VideoPath @('PianoA830: R3b LIVE at-us=11153362010 l0=0')
Check 'a console with no video-tool line is missing, not passed' ($n.Verdict -eq 'missing') ('graded ' + $n.Verdict + ': ' + $n.Line)

$e = Grade-VideoPath @()
Check 'an empty console is missing too' ($e.Verdict -eq 'missing') $e.Line

Check 'the table reads a decline as FAIL' ((Grade-VideoRow $d.Line) -eq 'FAIL') $d.Line
Check 'the table reads the native inventory as PASS' ((Grade-VideoRow $a.Line) -eq 'PASS') $a.Line
Check 'the table reads no line as missing' ((Grade-VideoRow '') -eq 'missing') 'a round that never reached the console cannot pass'
Check 'the table reads an unrelated line as missing' ((Grade-VideoRow 'video codec path: something else') -eq 'missing') 'a partial write cannot pass'

if ($script:fail) { Write-Output ('FAILURES: ' + $script:fail); exit 1 }

Write-Output 'video codec path: all checks passed'
