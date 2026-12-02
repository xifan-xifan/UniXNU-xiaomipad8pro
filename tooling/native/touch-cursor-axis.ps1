# Read the touch axis off the display driver's own cursor report, so the judgment needs no Safari, no AppleScript,
# no accessibility permission - and no opinion about what the pointer "felt like".
#
# NativeGopDisplay prints, every ten seconds of activity, the cursor's last rectangle:
#   NativeGopDisplay: cursor: 148 updates of its old and new rectangles, mean 62 us max 410 us, last at (2612, 141)
# Slide a finger along the TOP edge and the y in that line stays small; along the BOTTOM edge it grows. The same pair of
# slides along the left and right edges gives the other axis. The verdict lands in the files daily-checks and
# acceptance-summary already read: logs\touch-axis-<axis>-live.json and logs\touch-axis-<Tag>.json.
#
#   tooling/native/touch-cursor-axis.ps1 -Axis ud -Tag ul50fw     # it says when to slide which edge
#   tooling/native/touch-cursor-axis.ps1 -Axis lr -Tag ul50fw
param([string]$Board = '192.168.31.98', [ValidateSet('ud','lr')][string]$Axis = 'ud', [string]$Tag = 'cursor',
      [string]$Key = 'retained\backups\usb-dev-key\dev2', [string]$Port = 'COM5', [int]$Hold = 22)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board($c) { Str (& ssh -n -p 2222 -i $Key -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1) }
$ser = "logs\usb-console\$Tag-axis-$Axis-com.log"
if (-not (Test-Path 'logs\usb-console')) { New-Item -ItemType Directory -Path 'logs\usb-console' | Out-Null }
Write-Output ('capturing the console to ' + $ser)
Start-Process -FilePath 'powershell' -ArgumentList '-NoProfile','-File',"$PSScriptRoot\capture-com.ps1",($D = (Join-Path (Get-Location) $ser)),'-Seconds',(($Hold * 2) + 60) -WindowStyle Hidden | Out-Null
Start-Sleep -Seconds 6
function Point {
  if (-not (Test-Path $ser)) { return $null }
  $m = [regex]::Matches((Get-Content $ser -Raw -ErrorAction SilentlyContinue), 'cursor: \d+ updates[^\n]*last at \((-?\d+), (-?\d+)\)')
  if ($m.Count -eq 0) { return $null }
  $last = $m[$m.Count - 1]
  return @{ x = [int]$last.Groups[1].Value; y = [int]$last.Groups[2].Value; n = $m.Count }
}
$first = $(if ($Axis -eq 'ud') { 'TOP' } else { 'LEFT' })
$second = $(if ($Axis -eq 'ud') { 'BOTTOM' } else { 'RIGHT' })
Write-Output ("slide a finger back and forth along the " + $first + " edge for " + $Hold + " s (keep it off the middle)")
Start-Sleep -Seconds $Hold
$a = Point
Write-Output ("first hold read: " + $(if ($a) { "last at (" + $a.x + ", " + $a.y + "), " + $a.n + " report lines so far" } else { 'no cursor report yet' }))
Write-Output ("now slide along the " + $second + " edge for " + $Hold + " s")
Start-Sleep -Seconds $Hold
$b = Point
Write-Output ("second hold read: " + $(if ($b) { "last at (" + $b.x + ", " + $b.y + ")" } else { 'no cursor report yet' }))
$cfg = Board "ioreg -l -w 0 | grep -o -e 'piano-touch-flip=[0-9a-z]*' -e 'piano-dpu-flip=[0-9]*' -e 'piano-touch-inject=[0-9a-z]*'"
$flp = if ($cfg -match 'piano-touch-flip=([0-9a-z]+)') { $Matches[1] } else { 'absent' }
$dpi = if ($cfg -match 'piano-dpu-flip=([0-9]+)') { $Matches[1] } else { 'absent' }
$inj = if ($cfg -match 'piano-touch-inject=([0-9a-z]+)') { $Matches[1] } else { 'off' }
$tst = [regex]::Match((Board 'ioreg -l -w 0 -c PianoTouch'), 'piano-touch-stage" = (\d+)')
$stage = $(if ($tst.Success) { [long]$tst.Groups[1].Value } else { -1 })
$state = 'inconclusive'; $why = ''
if (-not $a -or -not $b) { $why = 'the driver printed no cursor rectangle for one of the two slides, so nothing was measured' }
elseif ($a.n -eq $b.n) { $why = 'both slides share one report line, so the two edges were never sampled apart' }
else {
  $d = if ($Axis -eq 'ud') { $b.y - $a.y } else { $b.x - $a.x }
  $span = if ($Axis -eq 'ud') { 2136 } else { 3200 }
  if ([math]::Abs($d) -lt ($span * 0.25)) { $why = 'the two slides differ by only ' + $d + ' px of a ' + $span + ' px screen' }
  elseif ($d -gt 0) { $state = 'normal'; $why = ($first + ' reported ' + $(if ($Axis -eq 'ud') { $a.y } else { $a.x }) + ' and ' + $second + ' ' + $(if ($Axis -eq 'ud') { $b.y } else { $b.x }) + ', so the pointer follows the finger') }
  else { $state = 'reversed'; $why = ($first + ' reported ' + $(if ($Axis -eq 'ud') { $a.y } else { $a.x }) + ' and ' + $second + ' ' + $(if ($Axis -eq 'ud') { $b.y } else { $b.x }) + ', so the pointer runs away from the finger') }
}
$rec = [ordered]@{ at = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'); tag = $Tag; axis = $Axis; method = 'cursor-report';
                   state = $state; why = $why; first_edge = $first; second_edge = $second;
                   first = $(if ($a) { "$($a.x),$($a.y)" } else { '' }); second = $(if ($b) { "$($b.x),$($b.y)" } else { '' });
                   flip = $flp; dpu_flip = $dpi; stage = $stage; inject = $inj; console = $ser }
$json = $rec | ConvertTo-Json -Compress
[IO.File]::WriteAllText((Join-Path (Get-Location) ('logs\touch-axis-' + $Tag + '-' + $Axis + '.json')), $json)
if ($state -ne 'inconclusive') { [IO.File]::WriteAllText((Join-Path (Get-Location) ('logs\touch-axis-' + $Axis + '-live.json')), $json) }
Write-Output ('touch axis ' + $Axis + ': ' + $state.ToUpper() + ' - ' + $why + ' [' + $flp + ' ' + $dpi + ' stage ' + $stage + ' inject ' + $inj + ']')
