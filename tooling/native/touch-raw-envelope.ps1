<#
Judge the touch glass from the driver's own raw plane (piano-touch-raw=S, one line every S seconds):
the 40 x 60 plane as the NT36532 sent it, before any decoder. Idle glass sits on a baseline of about
10000 with a band of about +-10, so a fingertip, which moves it by hundreds, cannot hide. The envelope
per minute is the verdict, and the injected slide cannot fake it because that never reaches the controller.

  touch-raw-envelope.ps1 -Log logs/usb-console/ul69raw-finger-com.log [-Minutes 5] [-Floor 40]
#>
param([Parameter(Mandatory=$true)][string]$Log,[int]$Minutes=0,[int]$Floor=40)
$ErrorActionPreference='Continue'
$rx = [regex]'PianoTouch: raw (\d+): min (-?\d+) max (-?\d+) mean (-?\d+) at row (\d+) col (\d+) \| delta (-?\d+)\.\.(-?\d+)'
$cur = ''
$bins = New-Object System.Collections.Generic.List[object]
$b = $null
function New-Bin($minute) { $x = [pscustomobject]@{ minute=$minute; n=0; lo=[int]::MaxValue; hi=[int]::MinValue; dlo=[int]::MaxValue; dhi=[int]::MinValue }; $x }
$fs=[IO.File]::Open((Resolve-Path $Log).Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite); $sr=New-Object IO.StreamReader($fs); while ($null -ne ($line = $sr.ReadLine())) {
  if ($line -match '^### (\d\d:\d\d:\d\d)') {
    $m = $Matches[1].Substring(0,5)
    if ($m -ne $cur) { $cur = $m; if ($b -and $b.n) { $bins.Add($b) }; $b = New-Bin $cur }
    continue
  }
  $mm = $rx.Match($line)
  if (-not $mm.Success) { continue }
  if (-not $b) { $cur = '????'; $b = New-Bin $cur }
  $b.n = $b.n + 1
  $b.lo = [Math]::Min($b.lo, [int]$mm.Groups[2].Value); $b.hi = [Math]::Max($b.hi, [int]$mm.Groups[3].Value)
  $b.dlo = [Math]::Min($b.dlo, [int]$mm.Groups[7].Value); $b.dhi = [Math]::Max($b.dhi, [int]$mm.Groups[8].Value)
}
if ($b -and $b.n) { $bins.Add($b) }
if (-not @($bins | Where-Object { $_.n }).Count) { Write-Output 'no piano-touch-raw lines in that log (is piano-touch-raw=S on the line?)'; exit 1 }
$show = $bins; if ($Minutes -gt 0) { $show = $bins | Select-Object -Last $Minutes }
foreach ($x in $show) {
  $spread = [Math]::Max([Math]::Abs($x.dlo), [Math]::Abs($x.dhi))
  $verdict = if ($spread -ge $Floor) { 'MOVED' } else { 'quiet' }
  Write-Output ('{0}  lines {1,4}  plane {2}..{3}  delta {4}..{5}  {6}' -f $x.minute, $x.n, $x.lo, $x.hi, $x.dlo, $x.dhi, $verdict)
}
$sr.Dispose(); $fs.Dispose(); $worst = 0
foreach ($x in ($bins | Where-Object { $_.n })) { $worst = [Math]::Max($worst, [Math]::Max([Math]::Abs($x.dlo), [Math]::Abs($x.dhi))) }
$call = if ($worst -ge $Floor) { 'MOVED: something pressed the glass' } else { 'QUIET: no finger reached the matrix' }
Write-Output ('widest delta ' + $worst + ' over ' + $bins.Count + ' minute bin(s), threshold ' + $Floor + ' -> glass ' + $call)
