# A glass arm that never landed is one setting measured twice, and the pair then reads as "the glass effect is not what
# hides the bar". This pins the files that share the arm's strings and runs the verdict on frames made here: a pair that
# matches pixel for pixel has to be called a dud, and only a pair that differs counts as an arm that reached the panel.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tooling/native/tests/test-glass-arm.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\..\..')
Add-Type -AssemblyName System.Drawing
foreach ($f in @('tooling/native/fullscreen-leg.ps1', 'tooling/native/overlay-controls-check.ps1', 'tooling/native/element-fullscreen-round.ps1', 'tooling/native/pulse-controls-check.ps1')) {
  if ((Get-Content $f -Raw) -notmatch 'glass-arm\.ps1') { throw ($f + ' no longer uses the shared glass arm, so its verdict line is its own again') }
}
$helper = [IO.File]::ReadAllText('tooling/native/glass-arm.ps1')
$leg = [IO.File]::ReadAllText('tooling/native/fullscreen-leg.ps1')
$overlay = [IO.File]::ReadAllText('tooling/native/overlay-controls-check.ps1')
$acc = [IO.File]::ReadAllText('tooling/native/acceptance-summary.ps1')
if ($helper -notmatch 'img-diff-bbox\.ps1') { throw 'the landing proof has to come from the panel, not from the preference file' }
if ($leg -notmatch 'GlassPrefApply \{ param\(\$c\) Board \$c \} 1') { throw 'the leg no longer applies the arm through the shared helper' }
if ($leg -notmatch 'GlassPrefRestore \{ param\(\$c\) Board \$c \} \$glassBefore') { throw 'every leg has to put the old value back' }
if ($overlay -notmatch 'GlassLandingLine') { throw 'the controls round no longer says whether its two frames were two settings' }
if (([regex]::Matches([IO.File]::ReadAllText('tooling/native/pulse-controls-check.ps1'), 'GlassPrefRestore')).Count -lt 2) { throw 'the pulse leg has a FAIL exit between the write and the restore, so it can leave the session with the setting flipped' }
if (([regex]::Matches([IO.File]::ReadAllText('tooling/native/element-fullscreen-round.ps1'), 'GlassPrefRestore')).Count -lt 1) { throw 'the element round no longer puts the value back' }
if ($acc -notmatch 'glass arm did not land') { throw 'the table no longer treats a dud pair as an arm that never ran' }
if ($overlay -notmatch '\[switch\]\$Backdrop') { throw 'the controls round no longer offers the backdrop pair the owner' + [char]39 + 's guess needs' }
if ($acc -notmatch 'backdrop-filter changes the pixels behind what asks for it') { throw 'the backdrop row is gone from the table' }
if (-not (Test-Path 'tooling/native/backdrop-pixels.py')) { throw 'the backdrop instrument itself is missing' }
if ($acc -notmatch 'a silence after a fullscreen stop does not hold for the boot') { throw 'the heal row is gone' }
. (Join-Path $PSScriptRoot '..\glass-arm.ps1')
$dir = Join-Path $env:TEMP ('glass-arm-test-' + (Get-Random -Maximum 99999))
New-Item -ItemType Directory -Force -Path $dir | Out-Null
function New-Frame([string]$path, [int]$markY) {
  $bmp = New-Object Drawing.Bitmap 64, 64
  for ($y = 0; $y -lt 64; $y++) { for ($x = 0; $x -lt 64; $x++) { $bmp.SetPixel($x, $y, [Drawing.Color]::FromArgb(255, 10, 20, 30)) } }
  if ($markY -ge 0) { for ($x = 0; $x -lt 64; $x++) { $bmp.SetPixel($x, $markY, [Drawing.Color]::White) } }
  $bmp.Save($path); $bmp.Dispose()
}
$a = Join-Path $dir 'a.png'; $b = Join-Path $dir 'b.png'; $c = Join-Path $dir 'c.png'
New-Frame $a -1; New-Frame $b -1; New-Frame $c 32   # on a sampled row: the differ reads every 4th pixel, as it does on a panel
try {
  $same = GlassPixelDiff $a $b
  if ($same.Changed -ne 0) { throw ('two identical frames must read as nothing changed, got ' + $same.Changed + ' (' + $same.Line + ')') }
  $moved = GlassPixelDiff $a $c
  if ($moved.Changed -le 0) { throw ('a frame with one moved row has to register as changed, got ' + $moved.Changed + ' (' + $moved.Line + ')') }
  $l0 = GlassLandingLine 'unset' '1' $same
  if ($l0 -notmatch 'glass arm did not land' -or $l0 -notmatch 'measured the same setting') { throw ('an unchanged panel is a dud pair: ' + $l0) }
  $l1 = GlassLandingLine 'unset' '1' $moved
  if ($l1 -notmatch 'glass arm landed') { throw ('a panel that moved is an arm that landed: ' + $l1) }
  $l2 = GlassLandingLine 'unset' '1' (GlassPixelDiff $a (Join-Path $dir 'nope.png'))
  if ($l2 -notmatch 'could not be compared') { throw ('a missing frame is not a clean verdict: ' + $l2) }
  Write-Output 'glass arm: all checks passed'
} finally { Remove-Item -Recurse -Force $dir -ErrorAction SilentlyContinue }