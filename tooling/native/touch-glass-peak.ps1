# Grade the glass from the serial console: does a finger ever reach the controller's matrix?
#
# PianoTouch prints one "frames live" line every 40 decoded frames (docs/drivers/touch.md's frame rows). Its peak is the largest delta
# in the 40 x 60 matrix, so the maintainer's reference of a rest peak of 9-12 and a finger over the contact threshold of 200 makes the
# line a direct read of the controller: a run where the peak never leaves the noise floor says the controller never saw the finger,
# whoever stood in front of it. Injected slides (piano-touch-inject) move the pointer without ever touching this number, which is why
# the pointer's own verdict cannot grade the glass, and why this reads the console instead.
#
#   tooling/native/touch-glass-peak.ps1 -Log logs\usb-console\ul66-mode1-first-com.log              # a finished capture
#   tooling/native/touch-glass-peak.ps1 -Log logs\usb-console\ul66-mode1-first-com.log -Follow 300  # while it is being written
#   tooling/native/touch-glass-peak.ps1 -Log ... -Watch 3600 -Tag ul68                              # unattended: a finger, or silence
#
# -Watch is the unattended form: it follows the capture, appends every frame line to logs\touch-glass-<Tag>.jsonl, and returns the
# moment the glass reports a finger, so nobody has to be told to touch on a beat and nobody has to be watching when it happens.
#
# Exit 0 with a finger seen, 1 with the glass quiet, 2 when the log holds no frame line at all.
param([Parameter(Mandatory=$true)][string]$Log,[int]$Follow=0,[int]$Watch=0,[string]$Tag='glass',
      [int]$Threshold=200,[int]$Noise=40)
$ErrorActionPreference = 'Continue'
$pattern = 'frames live: matrix (?<ref>[a-z ]+), decoded (?<d>\d+), peak (?<p>-?\d+); contacts (?<c>\d+), in use (?<u>\d+), active (?<a>\d+); mode (?<m>\w+)'
$jsonl = 'logs\touch-glass-' + $Tag + '.jsonl'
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
function Report($notes, [int]$maxPeak, [int]$maxActive) {
  $first = $notes[0]; $last = $notes[-1]
  Write-Output ('notes ' + $notes.Count + ', decoded ' + $first.decoded + '..' + $last.decoded + ' (' + ($last.decoded - $first.decoded) +
    ' frames), max peak ' + $maxPeak + ', max active ' + $maxActive + ', last mode ' + $last.mode)
  $notes | Where-Object { $_.peak -ge $Noise -or $_.active -or $_.live } | Select-Object -First 12 | Format-Table -AutoSize | Out-String | Write-Output
}
function Verdict([int]$maxPeak, [int]$maxActive) {
  if ($maxPeak -ge $Threshold -or $maxActive) { Write-Output ('glass: a finger reached the matrix (peak ' + $maxPeak + ', active ' + $maxActive + ', threshold ' + $Threshold + ')'); exit 0 }
  Write-Output ('glass: quiet - the peak never left the noise floor (max ' + $maxPeak + ' against a threshold of ' + $Threshold + '): the controller never saw a finger')
  exit 1
}
$state = Scan 0
$notes = @($state.notes); $maxPeak = 0; $maxActive = 0
foreach ($n in $notes) { if ($n.peak -gt $maxPeak) { $maxPeak = $n.peak }; if ($n.active -gt $maxActive) { $maxActive = $n.active } }
if ($Watch) {
  if (-not (Test-Path logs)) { New-Item -ItemType Directory -Path logs | Out-Null }
  $end = (Get-Date).AddSeconds($Watch)
  Write-Output ('watch: following ' + $Log + ' for ' + $Watch + ' s, verdict at a peak of ' + $Threshold + ' (rest is 9-12), one line per frame note to ' + $jsonl)
  while ((Get-Date) -lt $end) {
    Start-Sleep 5
    $r = Scan $state.from; $state = $r
    foreach ($n in $r.notes) {
      $notes += $n
      if ($n.peak -gt $maxPeak) { $maxPeak = $n.peak }; if ($n.active -gt $maxActive) { $maxActive = $n.active }
      Add-Content -Path $jsonl -Value ($n | ConvertTo-Json -Compress)
      if ($n.peak -ge $Noise -or $n.active -or $n.live) { Write-Output ($n.at + ' peak ' + $n.peak + ' active ' + $n.active + ' live ' + $n.live + ' decoded ' + $n.decoded) }
    }
    if ($maxPeak -ge $Threshold -or $maxActive) { Report $notes $maxPeak $maxActive; Verdict $maxPeak $maxActive }
  }
  Report $notes $maxPeak $maxActive; Verdict $maxPeak $maxActive
}
if (-not $notes.Count) {
  $end = (Get-Date).AddSeconds($Follow)
  while ((Get-Date) -lt $end -and -not $notes.Count) { Start-Sleep 5; $state = Scan $state.from; $notes = @($state.notes) }
  if (-not $notes.Count) { Write-Output 'glass: no frame line in the log: the driver never printed one'; exit 2 }
  $maxPeak = 0; $maxActive = 0; foreach ($n in $notes) { if ($n.peak -gt $maxPeak) { $maxPeak = $n.peak }; if ($n.active -gt $maxActive) { $maxActive = $n.active } }
}
Report $notes $maxPeak $maxActive
Verdict $maxPeak $maxActive