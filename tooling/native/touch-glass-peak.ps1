# Grade the glass from the serial console: does a finger ever reach the controller's matrix?
#
# PianoTouch prints one "frames live" line every 40 decoded frames (docs/drivers/touch.md's frame rows): at rest the controller
# announces a frame every ~1.5 s, so the line comes once a minute, and its peak is the largest delta in the matrix. The maintainer's
# reference is a rest peak of 9-12 and a finger over the contact threshold of 200, so a run where the peak never leaves the noise floor
# says the controller never saw the finger, whatever the owner did. Injected slides (piano-touch-inject) move the pointer without ever
# touching this number, which is why the pointer's own verdict cannot grade the glass.
#
#   tooling/native/touch-glass-peak.ps1 -Log logs\usb-console\hold-com.log                 # a finished capture
#   tooling/native/touch-glass-peak.ps1 -Log logs\usb-console\hold-com.log -Follow 300     # while it is being written
#
# Exit 0 with a finger seen, 1 with the glass quiet, 2 when the log holds no frame line at all.
param([Parameter(Mandatory=$true)][string]$Log,[int]$Follow=0,[int]$Threshold=200,[int]$Noise=40)
$ErrorActionPreference = 'Continue'
$pattern = 'frames live: matrix (?<ref>[a-z ]+), decoded (?<d>\d+), peak (?<p>-?\d+); contacts (?<c>\d+), in use (?<u>\d+), active (?<a>\d+); mode (?<m>\w+)'
function Scan([long]$from) {
  if (-not (Test-Path $Log)) { return @{ from = $from; notes = @() } }
  $len = (Get-Item $Log).Length
  if ($len -le $from) { return @{ from = $len; notes = @() } }
  $fs = [IO.File]::Open($Log, 'Open', 'Read', 'ReadWrite'); $fs.Seek($from, 'Begin') | Out-Null
  $sr = New-Object IO.StreamReader($fs); $txt = $sr.ReadToEnd(); $sr.Close(); $fs.Close()
  $notes = @(); foreach ($m in [regex]::Matches($txt, $pattern)) {
    $notes += [pscustomobject]@{ at = (Get-Date -Format 'HH:mm:ss'); decoded = [long]$m.Groups['d'].Value; peak = [int]$m.Groups['p'].Value
      contacts = [int]$m.Groups['c'].Value; live = [int]$m.Groups['u'].Value; active = [int]$m.Groups['a'].Value; mode = $m.Groups['m'].Value }
  }
  @{ from = $len; notes = $notes }
}
$state = Scan 0
if (-not $state.notes.Count) {
  $end = (Get-Date).AddSeconds($Follow)
  while ((Get-Date) -lt $end -and -not $state.notes.Count) { Start-Sleep 5; $state = Scan $state.from }
  if (-not $state.notes.Count) { Write-Output 'glass: no frame line in the log: the driver never printed one'; exit 2 }
}
$maxPeak = 0; $maxActive = 0
foreach ($n in $state.notes) { if ($n.peak -gt $maxPeak) { $maxPeak = $n.peak }; if ($n.active -gt $maxActive) { $maxActive = $n.active } }
$first = $state.notes[0]; $last = $state.notes[-1]
$span = ($last.decoded - $first.decoded)
Write-Output ('notes ' + $state.notes.Count + ', decoded ' + $first.decoded + '..' + $last.decoded + ' (' + $span + ' frames), max peak ' + $maxPeak + ', max active ' + $maxActive + ', last mode ' + $last.mode)
$state.notes | Where-Object { $_.peak -ge $Noise -or $_.active -or $_.live } | Select-Object -First 12 | Format-Table -AutoSize | Out-String | Write-Output
if ($maxPeak -ge $Threshold -or $maxActive) { Write-Output ('glass: a finger reached the matrix (peak ' + $maxPeak + ', threshold ' + $Threshold + ')'); exit 0 }
Write-Output ('glass: quiet - the peak never left the noise floor (max ' + $maxPeak + ' against a threshold of ' + $Threshold + '): the controller never saw a finger')
exit 1