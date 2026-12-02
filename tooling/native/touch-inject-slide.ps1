# Prove what a tablet test should prove without a finger: that a report from the decoder to WindowServer moves the pointer,
# and in which direction. piano-touch-inject=1 (TEST ONLY, never in a daily profile) lets root play scripted frames through
# machdep.piano_touch_inject, and TouchInject.h hands them to the tracker, the gestures and the HID path exactly as a finger's
# would be - so everything from the matrix decoder onwards is measured, and nothing before it is. The glass itself stays with
# tooling/native/touch-axis-probe.ps1 and touch-cursor-axis.ps1, and acceptance-summary voids any axis verdict taken with the
# injector on, which is why this writes its own file (logs\touch-pointer-path-<axis>-<Tag>.json) and never a touch-axis one.
#
#   tooling/native/touch-inject-slide.ps1 -Axis lr -Tag ul65net
#   tooling/native/touch-inject-slide.ps1 -Axis ud -Tag ul65net
param([string]$Board = '192.168.31.98', [ValidateSet('ud','lr')][string]$Axis = 'lr', [string]$Tag = 'inject',
      [string]$Key = 'retained\backups\usb-dev-key\dev2', [int]$Ms = 1200)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p 2222 -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) }
function Cur($w) { $m = [regex]::Match($w, 'cursor (-?[\d.]+) (-?[\d.]+)'); if ($m.Success) { return @{ x = [double]$m.Groups[1].Value; y = [double]$m.Groups[2].Value } } return $null }
$inj = [regex]::Match((Board 'ioreg -l -w 0 | grep -o -e "piano-touch-inject=[0-9a-z]*"'), 'piano-touch-inject=([0-9a-z]+)')
if (-not $inj.Success -or $inj.Groups[1].Value -eq '0') { Write-Output 'inject slide: REFUSE - this boot has no piano-touch-inject=1, so root cannot play a script (a diagnostic round carries it, the daily line does not)'; exit 3 }
if ((Board 'test -x /Users/Shared/piano-pointer && echo yes') -notmatch 'yes') { Write-Output 'inject slide: REFUSE - /Users/Shared/piano-pointer is not on the board'; exit 3 }
# Panel pixels, kPanelW x kPanelH = 3200 x 2136 (TouchMatrix.h), one slide across 90 % of the long way at the mid line.
$script = if ($Axis -eq 'lr') { "$([int]($Ms/20)):160,1068 ${Ms}:3040,1068 80:" } else { "$([int]($Ms/20)):1600,160 ${Ms}:1600,1976 80:" }
$f0 = [regex]::Match((Board 'ioreg -l -w 0 -c PianoTouch | grep piano-touch-frames'), '(\d+)').Groups[1].Value
$a = Cur (Board '/Users/Shared/piano-pointer once')
if (-not $a) { Write-Output 'inject slide: REFUSE - the pointer did not read'; exit 3 }
Board "nohup /Users/Shared/piano-pointer watch $([int](($Ms/1000) + 3)) > /Users/Shared/inject-watch.txt 2>&1 & sleep 0.4" | Out-Null
$w = Board ('sysctl -w machdep.piano_touch_inject=' + [char]39 + $script + [char]39)
Write-Output ('script: ' + $script + ' -> ' + ($w -replace '[\r\n]+', ' '))
Start-Sleep -Seconds ([int](($Ms/1000) + 3))
$b = Cur (Board '/Users/Shared/piano-pointer once')
$watch = Board 'cat /Users/Shared/inject-watch.txt'
$f1 = [regex]::Match((Board 'ioreg -l -w 0 -c PianoTouch | grep piano-touch-frames'), '(\d+)').Groups[1].Value
$st = [regex]::Match((Board 'sysctl -n machdep.piano_touch_inject'), '(\S.*)$').Groups[1].Value
if (-not $b) { $state = 'unreadable'; $why = 'the pointer did not read after the script'; $d = 0 }
else {
  $d = if ($Axis -eq 'lr') { $b.x - $a.x } else { $b.y - $a.y }
  if ([math]::Abs($d) -lt 300) { $state = 'pointer-still'; $why = 'the script slid a contact across 90 % of the panel and the pointer moved ' + $d.ToString('0') + ' px: it stops between the decoder and WindowServer' }
  elseif ($d -gt 0) { $state = 'normal'; $why = 'the pointer moved ' + $d.ToString('0') + ' px with the script' }
  else { $state = 'reversed'; $why = 'the pointer moved ' + $d.ToString('0') + ' px against the script' }
}
$rec = [ordered]@{ at = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); tag = $Tag; axis = $Axis; method = 'inject';
                   state = $state; why = $why; px = [math]::Round($d, 1); before = "$($a.x),$($a.y)";
                   after = $(if ($b) { "$($b.x),$($b.y)" } else { '' }); script = $script; inject = $inj.Groups[1].Value;
                   frames_before = $f0; frames_after = $f1; driver = ($st -replace '[\r\n]+', ' '); watch = ($watch -replace '[\r\n]+', ' ') }
$json = $rec | ConvertTo-Json -Compress
[IO.File]::WriteAllText((Join-Path (Get-Location) ('logs\touch-pointer-path-' + $Axis + '-' + $Tag + '.json')), $json)
Write-Output ('pointer path ' + $Axis + ': ' + $state.ToUpper() + ' - ' + $why + ' [frames ' + $f0 + ' -> ' + $f1 + ']')
