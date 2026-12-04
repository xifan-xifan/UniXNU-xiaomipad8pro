# Does a page's own chrome survive a playing clip? The owner's bilibili report of 2026-12-04: the white controls
# (play, volume, fullscreen, wide) stay invisible until the pointer is moved onto them, which is what a control bar looks
# like when the layer it belongs to never reaches the panel. This round needs nobody at the glass: it stages the repro
# page, lets it pause itself so the scanout settles (gop-shot refuses a moving one), captures the panel and grades the two
# bars with tooling/native/overlay-pixels.py.
#   tooling/native/overlay-controls-check.ps1 [-Tag overlay01] [-PauseMs 9000] [-GlassOff] [-Board 192.168.31.98]
# -GlassOff is the owner's suggested control: turn the system's translucency off (Reduce Transparency) for the piano
# session, re-shoot, and put the old value back, so "is it the glass effect?" becomes a measured pair instead of a guess.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'overlay', [int]$PauseMs = 9000,
       [int]$SettleS = 14, [switch]$GlassOff, [switch]$Fullscreen, [string]$OutDir = 'out\shots')  # -PauseMs 0 leaves the clip playing, which is the case the owner reports
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$log = "logs\$Tag-overlay.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board([string]$c) { (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1)) }
function BoardFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 $src "root@${Board}:$dst" 2>&1) -join ' ' }
function PullFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=20 "root@${Board}:$src" $dst 2>&1) -join ' ' }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Remove-Item $log -ErrorAction SilentlyContinue
L "=== overlay controls check on $Board (pause ${PauseMs} ms, fullscreen: $Fullscreen, glass off: $GlassOff) ==="

L ('staged page: ' + (BoardFile 'tooling\native\assets\video-overlay-repro.html' '/Users/Shared/video-overlay-repro.html') + '; ' + (Board 'ls -l /Users/Shared/piano-1080p30.mp4 2>&1 | tail -1'))

$glassBefore = 'unset'
if ($GlassOff) {
  $glassBefore = ((Board 'launchctl asuser 501 sudo -u piano defaults read com.apple.universalaccess reduceTransparency 2>&1 | tail -1') -join '')
  L ('glass: reduceTransparency before is ' + ($glassBefore -replace '\s+', ' '))
  L ('glass: ' + (Board 'launchctl asuser 501 sudo -u piano defaults write com.apple.universalaccess reduceTransparency -bool true; launchctl asuser 501 sudo -u piano defaults read com.apple.universalaccess reduceTransparency 2>&1 | tail -1'))
}

$qs = @()
if ($PauseMs -gt 0) { $qs += 'pause=' + $PauseMs }
if ($Fullscreen) { $qs += 'fullscreen=1' }
$url = 'file:///Users/Shared/video-overlay-repro.html' + $(if ($qs.Count) { '?' + ($qs -join '&') } else { '' })
L ('opening: ' + (Board ('launchctl asuser 501 sudo -u piano open -a Safari "' + $url + '"') + ' (open returns before Safari paints)'))
Start-Sleep -Seconds ($PauseMs / 1000 + $SettleS)
$remote = "/Users/Shared/$Tag-overlay.png"
$shot = Join-Path $OutDir "$Tag-overlay.png"
$took = ''
for ($i = 1; $i -le 60; $i++) {
  Board ('rm -f ' + $remote) | Out-Null
  $r = Board ('/usr/local/bin/gop-shot ' + $remote + ' 2>&1 | tail -1; stat -f%z ' + $remote + ' 2>/dev/null || echo 0')
  if ($r -match '\s([0-9]{6,})\s*$') { $took = $r; break }
  L ('gop-shot refused attempt ' + $i + ': ' + ($r -replace '\s+', ' '))
  Start-Sleep -Seconds 1
}
L ('shot: ' + ($took -replace '\s+', ' '))
if (-not $took) { L 'verdict: FAIL - gop-shot never accepted the scanout, so the panel could not be read this round'; exit 1 }
L ('pulled: ' + (PullFile $remote $shot) + '; local size ' + ((Get-Item $shot -ErrorAction SilentlyContinue).Length))
L (Str (& python 'tooling\native\overlay-pixels.py' $shot --marker 2>&1))
if ($GlassOff) {
  if ($glassBefore -match '^\s*[01]\s*$') { L ('glass: restored to ' + (Board ('launchctl asuser 501 sudo -u piano defaults write com.apple.universalaccess reduceTransparency -int ' + $glassBefore.Trim())).Trim()) }
  else { L ('glass: leaving as set, the session had no prior value (' + ($glassBefore -replace '\s+', ' ') + ')') }
}
L ('panel after the round: ' + ((Board 'sysctl -n machdep.piano_dpu_snapshot 2>&1 | head -3') -join ' '))