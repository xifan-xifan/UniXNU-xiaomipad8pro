# The switch to HyperOS, wrapped in a visibility timeline, so a stall is recorded as transitions instead of silence.
# The ul39 sw2 leg failed at 300 s and afterwards the tablet enumerated nothing on this host (see the 2026-11-30 result
# file), which left no evidence about what it was doing. Here the sampling runs while the leg runs and keeps running
# afterwards: a HyperOS boot that is merely slow is caught and re-verified instead of being called a failure, and a real
# stall leaves a timeline (fastboot / adb / COM-port transitions with timestamps) for the next reader.
#   tooling/native/android-boot-timeline.ps1 -WriteMarker ul39-sw2-android [-ReadMarker .. -ExpectMd5 .. -Note ..]
param([string]$WriteMarker = '', [string]$ReadMarker = '', [string]$ExpectMd5 = '', [string]$Note = '',
      [int]$ExtraMinutes = 8, [string]$Log = 'logs\android-timeline.log')
$ErrorActionPreference = 'Continue'
$D = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Set-Location $D
$PT = Join-Path $D 'out\pt33\platform-tools'
$F = Join-Path $PT 'fastboot.exe'
$A = Join-Path $PT 'adb.exe'
$SERIAL = '7ccdd855'
$log = Join-Path $D $Log
function Flat([string]$s) { return ($s -replace "\s+", ' ').Trim() }
function L([string]$m) { Add-Content -Path $log -Value ((Get-Date -Format 'HH:mm:ss') + ' | ' + $m) }
$argv_ = @('-To', 'android')
if ($WriteMarker) { $argv_ += @('-WriteMarker', $WriteMarker) }
if ($ReadMarker) { $argv_ += @('-ReadMarker', $ReadMarker) }
if ($ExpectMd5) { $argv_ += @('-ExpectMd5', $ExpectMd5) }
if ($Note) { $argv_ += @('-Note', $Note) }
$stdout = Join-Path $D 'logs\android-boot-timeline.out'
L ('=== timeline start, leg args: ' + ($argv_ -join ' '))
$leg = Start-Process powershell -PassThru -WindowStyle Hidden `
  -ArgumentList (@('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $D 'tooling\native\switch-round.ps1')) + $argv_) -RedirectStandardOutput $stdout
$seen = @{}; $rc = $null; $stopLate = $null
$hardEnd = (Get-Date).AddMinutes(24 + $ExtraMinutes)
while ((Get-Date) -lt $hardEnd) {
  $fb = ((Flat ((& $F devices 2>&1) | Out-String)) -match $SERIAL)
# Flat() collapses every run of whitespace to one space, so the tab in `7ccdd855\tdevice` is gone before the match: this pattern never fired and phase A sat blind while the tablet was on adb (2026-11-30). Match the flattened form instead.
  $ab = ((Flat ((& $A devices 2>&1) | Out-String)) -match "$SERIAL device")
  $com = ([System.IO.Ports.SerialPort]::GetPortNames() | Measure-Object).Count
  $running = if ($leg.HasExited) { 'done' } else { 'running' }
  $key = 'fastboot=' + $fb + ' adb=' + $ab + ' comports=' + $com + ' leg=' + $running
  if (-not $seen.ContainsKey($key)) { L $key; $seen[$key] = 1 }
  if ($rc -eq $null -and $leg.HasExited) {
    $rc = $leg.ExitCode
    L ('leg exit=' + $rc + ' with ' + $key)
    if ($rc -ne 0) { $stopLate = (Get-Date).AddMinutes($ExtraMinutes); L ('keeping the timeline alive until ' + $stopLate.ToString('HH:mm:ss') + ' in case HyperOS comes up late') }
  }
  if ($rc -eq 0) { break }
  if ($stopLate) {
    if ($ab) { L 'adb appeared after the leg gave up'; break }
    if ((Get-Date) -gt $stopLate) { break }
  }
  Start-Sleep -Seconds 3
}
if ($rc -eq $null) { if (-not $leg.WaitForExit(30000)) { L 'leg still running at the hard stop; killing it' ; try { $leg.Kill() } catch {} }; $rc = $leg.ExitCode; L ('leg exit (after hard stop)=' + $rc) }
if ($rc -ne 0) {
  L 'leg said the boot failed; re-asking the device directly in case it came up late'
  $read = if ($ReadMarker) { $ReadMarker } else { 'ul39-sw1-android' }
  $late = & D:\python3\python.exe (Join-Path $D 'tooling\native\android-round.py') --read $read --boot-wait 60 2>&1
  $late | ForEach-Object { L ('    ' + ($_ -replace '\s+', ' ')) }
  if ($LASTEXITCODE -eq 0) { L 'TIMELINE: HyperOS did come up after the leg gave up; treat the leg as slow, not failed'; $rc = 0 }
  else { L 'TIMELINE: HyperOS still not answering; the timeline above is the evidence' }
}
L ('=== timeline end, verdict rc=' + $rc + ' ===')
exit $rc
