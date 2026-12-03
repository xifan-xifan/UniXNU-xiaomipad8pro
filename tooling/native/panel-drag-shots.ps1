# Catch the pointer-drag flicker from the panel's own scanout, with no eyes on the glass.
#
# It posts synthetic drags (piano-pointer drag) and takes gop-shot stills of the scanout while they run, then diffs
# every adjacent pair with panel-shot-diff.ps1. A correct flip shows changes only where the pointer swept; a frame
# that reached the panel before the GPU was done, or a surface that came back round the ring, shows up as a whole-panel
# difference or a band outside the swept rows. -Stage copy retires the direct flip (machdep.native_gop_flip_lossless=0)
# so the same drag runs through the copy path, which is the differential the owner's eyes could not settle.
# Coordinates are CoreGraphics points: this panel is 1600x1068 points at display-scale 2 (3200x2136 pixels), and a drag
# asked for outside the screen is dropped rather than clamped, which is how the first run of this tool produced 22
# byte-identical stills. A posted drag was also tried at the panel's own scale and never reached WindowServer (before/after
# stills of a 20-step drag: diff=0), so with -NoDrag the pointer motion is whatever the operator does on the glass, or what
# piano-touch-inject synthesises, and only the stills and their diffs are automated. The pointer is read back from the scanout still, because CGEventGetLocation over a non-GUI ssh
# session keeps reporting the parked (10, 10) and proves nothing either way.
#   tooling/native/panel-drag-shots.ps1 -Tag ul95flip -Stage flip
#   tooling/native/panel-drag-shots.ps1 -Tag ul95copy -Stage copy
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'flick', [int]$Drags = 15, [int]$Shots = 24,
      [string]$Stage = 'flip', [switch]$NoDrag, [int]$X1 = 400, [int]$Y1 = 700, [int]$X2 = 1100, [int]$Y2 = 700, [int]$Steps = 120, [int]$StepMs = 16)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$dir = "logs\shots-$Tag"
New-Item -ItemType Directory -Force $dir | Out-Null
$SSHOpts = @('-n','-p',"$SshPort",'-i',$KEY,'-o','StrictHostKeyChecking=no',"-o","UserKnownHostsFile=$env:TEMP\piano-known-hosts",'-o','BatchMode=yes','-o','LogLevel=ERROR','-o','ConnectTimeout=8',"root@$Board")
$GUI = 'launchctl asuser 501 sudo -u piano '   # the pointer belongs to the console user's session, not to root's
function Board([string]$c) { ((& ssh @SSHOpts $c 2>&1) | ForEach-Object { "$_" }) -join ' ' }
function Shot([string]$name) {
  [void](Board ("/Users/Shared/gop-shot /Users/Shared/" + $name))
  [void](& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no "-oUserKnownHostsFile=$env:TEMP\piano-known-hosts" -o BatchMode=yes -o LogLevel=ERROR ("root@${Board}:/Users/Shared/" + $name) ($dir + '\' + $name) 2>&1)
  (Get-Item ($dir + '\' + $name) -ErrorAction SilentlyContinue).Length
}
Write-Output ("=== panel-drag-shots $Tag (stage $Stage) " + (Get-Date -Format HH:mm:ss))
$want = if ($Stage -eq 'copy') { '0' } else { '1' }
Write-Output ('stage -> ' + (Board ("sysctl machdep.native_gop_flip_lossless=" + $want)))
Write-Output ('now: ' + (Board 'sysctl -n machdep.native_gop_flip_lossless machdep.piano_dpu_clean_skip'))
for ($i = 1; $i -le 3; $i++) { Write-Output ("idle shot {0:d2}: {1} B" -f $i, (Shot ("s0" + $i + ".png"))) }
$loop = 'for i in $(seq 1 ' + $Drags + '); do ' + $GUI + '/Users/Shared/piano-pointer drag ' + "$X1 $Y1 $X2 $Y2 $Steps $StepMs" + ' >/dev/null 2>&1; done; echo drags done'
$drag = $null
if (-not $NoDrag) { $drag = Start-Process -FilePath ssh -ArgumentList ($SSHOpts + @($loop)) -WindowStyle Hidden -RedirectStandardOutput "logs\$Tag-drags.out" -PassThru }
for ($i = 1; $i -le $Shots; $i++) { Write-Output ("drag shot {0:d2}: {1} B" -f $i, (Shot ("d" + ('{0:d2}' -f $i) + ".png"))) }
if ($drag) { Wait-Process -Id $drag.Id -Timeout 60 -ErrorAction SilentlyContinue }
Write-Output ('drags: ' + $(if ($drag) { ((Get-Content "logs\$Tag-drags.out" -ErrorAction SilentlyContinue) -join ' ') } else { 'none: -NoDrag, the pointer moves by hand' }))
Write-Output ('hold: ' + (Board 'sysctl -n machdep.piano_gpu_hold'))
$pairs = @()
$idle = Get-ChildItem $dir -Filter 's0*.png' | Sort-Object Name
for ($i = 1; $i -lt $idle.Count; $i++) { $pairs += , @($idle[$i-1].FullName, $idle[$i].FullName, 'idle') }
$dr = Get-ChildItem $dir -Filter 'd*.png' | Sort-Object Name
for ($i = 1; $i -lt $dr.Count; $i++) { $pairs += , @($dr[$i-1].FullName, $dr[$i].FullName, 'drag') }
foreach ($p in $pairs) {
  Write-Output ($p[2] + ' ' + [IO.Path]::GetFileName($p[0]) + ' -> ' + [IO.Path]::GetFileName($p[1]) + ': ' +
                ((& powershell -NoProfile -ExecutionPolicy Bypass -File tooling\native\panel-shot-diff.ps1 -A $p[0] -B $p[1]) -join ''))
}
Write-Output ('restored: ' + (Board 'sysctl machdep.native_gop_flip_lossless=1'))
Write-Output ('done ' + (Get-Date -Format HH:mm:ss) + ' shots in ' + $dir)
