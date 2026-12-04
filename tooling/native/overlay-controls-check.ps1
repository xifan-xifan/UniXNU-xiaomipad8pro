# Does a page's own chrome survive a playing clip? The owner's bilibili report of 2026-12-04: the white controls
# (play, volume, fullscreen, wide) stay invisible until the pointer is moved onto them, which is what a control bar looks
# like when the layer it belongs to never reaches the panel. This round needs nobody at the glass: it stages the repro
# page, lets it pause itself so the scanout settles (gop-shot refuses a moving one), captures the panel and grades the two
# bars with tooling/native/overlay-pixels.py.
#   tooling/native/overlay-controls-check.ps1 [-Tag overlay01] [-PauseMs 9000] [-GlassOff] [-Board 192.168.31.98]
# -GlassOff is the owner's suggested control: turn the system's translucency off (Reduce Transparency) for the piano
# session, re-shoot, and put the old value back, so "is it the glass effect?" becomes a measured pair instead of a guess.
# The pair is only a pair if the setting actually reached the panel, so the round says that in its own line too
# (tooling/native/glass-arm.ps1): two identical frames means the arm never landed, not that the glass is innocent.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'overlay', [int]$PauseMs = 9000,
       [int]$SettleS = 14, [switch]$GlassOff, [switch]$Fullscreen, [string]$OutDir = 'out\shots')  # -PauseMs 0 leaves the clip playing, which is the case the owner reports
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
. (Join-Path $PSScriptRoot 'glass-arm.ps1')
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$log = "logs\$Tag-overlay.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board([string]$c) { (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1)) }
function BoardFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 $src "root@${Board}:$dst" 2>&1) -join ' ' }
function PullFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=20 "root@${Board}:$src" $dst 2>&1) -join ' ' }
function Run([string]$c) { Board $c }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Remove-Item $log -ErrorAction SilentlyContinue
L "=== overlay controls check on $Board (pause ${PauseMs} ms, fullscreen: $Fullscreen, glass off: $GlassOff) ==="

L ('staged page: ' + (BoardFile 'tooling\native\assets\video-overlay-repro.html' '/Users/Shared/video-overlay-repro.html') + '; ' + (Board 'ls -l /Users/Shared/piano-1080p30.mp4 2>&1 | tail -1'))

# The panel, twice, the same way both times: gop-shot refuses a scanout that is still moving, so this loop is what makes
# "the same page, settled" repeatable enough that a difference between the two shots means something.
function Take-Shot([string]$name, [string]$remote) {
  $local = Join-Path $OutDir ($name + '.png')
  for ($i = 1; $i -le 60; $i++) {
    Board ('rm -f ' + $remote) | Out-Null
    $r = Board ('/usr/local/bin/gop-shot ' + $remote + ' 2>&1 | tail -1; stat -f%z ' + $remote + ' 2>/dev/null || echo 0')
    if ($r -match '\s([0-9]{6,})\s*$') {
      L ($name + ': ' + ($r -replace '\s+', ' '))
      L ($name + ' pulled: ' + (PullFile $remote $local) + '; local size ' + ((Get-Item $local -ErrorAction SilentlyContinue).Length))
      return $local
    }
    L ($name + ': gop-shot refused attempt ' + $i + ': ' + ($r -replace '\s+', ' '))
    Start-Sleep -Seconds 1
  }
  return ''
}

$glassBefore = 'unset'
if ($GlassOff) { $glassBefore = GlassPrefRead { param($c) Board $c }; L ('glass: reduceTransparency before is ' + $glassBefore) }

$qs = @()
if ($PauseMs -gt 0) { $qs += 'pause=' + $PauseMs }
if ($Fullscreen) { $qs += 'fullscreen=1' }
$url = 'file:///Users/Shared/video-overlay-repro.html' + $(if ($qs.Count) { '?' + ($qs -join '&') } else { '' })
L ('opening: ' + (Board ('launchctl asuser 501 sudo -u piano open -a Safari "' + $url + '"') + ' (open returns before Safari paints)'))
Start-Sleep -Seconds ($PauseMs / 1000 + $SettleS)
$shotA = Take-Shot ($Tag + '-overlay') "/Users/Shared/$Tag-overlay.png"
if (-not $shotA) { L 'verdict: FAIL - gop-shot never accepted the scanout, so the panel could not be read this round'; exit 1 }
L (Str (& python 'tooling\native\overlay-pixels.py' $shotA --marker 2>&1))

if ($GlassOff) {
  GlassPrefApply { param($c) Board $c } 1 | ForEach-Object { L $_ }
  Start-Sleep -Seconds 6
  $shotB = Take-Shot ($Tag + '-overlay-glass') "/Users/Shared/$Tag-overlay-glass.png"
  if (-not $shotB) { L ($script:GlassStillText + ': the second arm never produced a frame, so the pair was never taken') }
  else {
    L (GlassLandingLine $glassBefore (GlassPrefRead { param($c) Board $c }) (GlassPixelDiff $shotA $shotB))
    L ('grade of the glass-off arm: ' + (Str (& python 'tooling\native\overlay-pixels.py' $shotB --marker 2>&1)))
  }
  GlassPrefRestore { param($c) Board $c } $glassBefore | ForEach-Object { L $_ }
}
L ('panel after the round: ' + ((Board 'sysctl -n machdep.piano_dpu_snapshot 2>&1 | head -3') -join ' '))

