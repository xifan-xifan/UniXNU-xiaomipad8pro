# Do the page's controls reach the panel while the page is holding them up? The owner's report of 2026-12-04: bilibili's
# white controls (play, volume, fullscreen, wide) are invisible until the pointer is moved onto them, and the glass effect
# was the suggested suspect. A single screenshot cannot settle it, so the repro page pulses three controls over a playing
# clip and lights a cyan anchor for exactly as long as they are shown; tooling/native/pulse-controls.py then folds a burst
# of panel shots into one verdict per treatment.
#
#   tooling/native/pulse-controls-check.ps1 [-Tag pulse01] [-Fullscreen] [-GlassOff] [-PulseMs 2200] [-Shots 12]
#
# -Fullscreen runs the same burst with the window in real fullscreen, which is where bilibili draws its bar: the harness
# (tooling/native/piano-fs-loop.m) owns that window, so the transition needs no finger. -GlassOff repeats the burst with
# Reduce Transparency on and puts the old value back, which is the owner's suggested control.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'pulse', [int]$PulseMs = 2200,
       [int]$Shots = 12, [int]$ShotGapMs = 600, [int]$SettleS = 12, [switch]$Fullscreen, [switch]$GlassOff,
       [string]$HarnessSha = '6ca2fe787a60e2ec65045b86b60046beca3fc549a3e24c4006ff01c92e295443',
       [string]$OutDir = 'out\shots')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$log = "logs\$Tag-pulse.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board([string]$c) { (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1)) }
function BoardFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 $src "root@${Board}:$dst" 2>&1) -join ' ' }
function PullDir([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=25 "$src" $dst 2>&1) -join ' ' }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Remove-Item $log -ErrorAction SilentlyContinue
$dir = "/Users/Shared/$Tag-pulse"
L "=== pulse leg $Tag on ${Board}: period ${PulseMs} ms, $Shots shots every ${ShotGapMs} ms, fullscreen: $Fullscreen, glass off: $GlassOff ==="

$haveNow = ((Board '/usr/bin/shasum -a 256 /Users/Shared/piano-fs-loop 2>/dev/null || echo missing') -split ' ')[0]
if ($haveNow -ne $HarnessSha) { L ('deploying the harness (the unit has ' + $haveNow + '): ' + (BoardFile 'out\fs-loop\piano-fs-loop' '/Users/Shared/piano-fs-loop') + '; ' + (Board 'chmod 755 /Users/Shared/piano-fs-loop')) }
L ('staged page: ' + (BoardFile 'tooling\native\assets\video-overlay-repro.html' '/Users/Shared/video-overlay-repro.html') + '; ' + (Board 'ls -l /Users/Shared/piano-1080p30.mp4 2>&1 | tail -1'))
L ('clearing stray players: ' + (Board ('pkill -f piano-fs-loop 2>/dev/null; pkill -f afplay 2>/dev/null; sleep 4; rm -rf ' + $dir + '; mkdir -p ' + $dir + '; echo cleared')))

# One window, one page, pulsed. With -Fullscreen the harness enters fullscreen once and stays there, which is the shape
# bilibili is in when its bar is invisible; without it the same page is graded in an ordinary window.
$deadline = [int]($SettleS + ($Shots * ($ShotGapMs + 250) / 1000.0) + 40)
$toggles = 0; $period = 120000
if ($Fullscreen) { $toggles = 1; $period = 2500 }
$url = 'file:///Users/Shared/video-overlay-repro.html?pulse=' + $PulseMs
L ('starting: ' + (Board ("rm -f /Users/Shared/$Tag-pulse.txt; launchctl asuser 501 sudo -u piano sh -c 'cd /Users/Shared && nohup /Users/Shared/piano-fs-loop -o /Users/Shared/$Tag-pulse.txt -w ""$url"" -n $toggles -p $period -d $deadline > /Users/Shared/$Tag-pulse.txt 2>&1 &' ; echo started") + ' (as the console user, so the window belongs to WindowServer)'))
$started = Get-Date
if ($Fullscreen) {
  while (((Get-Date) - $started).TotalSeconds -lt 40) {
    Start-Sleep -Seconds 2
    if ((Board "grep -c 'entered fullscreen' /Users/Shared/$Tag-pulse.txt 2>/dev/null") -match '([1-9])') { L 'the window is in real fullscreen'; break }
  }
}
Start-Sleep -Seconds $SettleS

$glassBefore = 'unset'
if ($GlassOff) {
  $glassBefore = ((Board 'launchctl asuser 501 sudo -u piano defaults read com.apple.universalaccess reduceTransparency 2>&1 | tail -1') -join '').Trim()
  L ('glass: reduceTransparency was ' + $glassBefore + ', setting it to 1')
  Board 'launchctl asuser 501 sudo -u piano defaults write com.apple.universalaccess reduceTransparency -bool true' | Out-Null
}

# The burst goes over the wire once: the board takes every shot itself, so the phase coverage does not depend on ssh
# latency, and the whole set comes back in a single transfer.
$gap = [Math]::Round($ShotGapMs / 1000.0, 2)
$burst = Board ("caffeinate -u -t " + [int]($Shots * $gap + 20) + " >/dev/null 2>&1 & for k in `$(seq 1 $Shots); do /usr/local/bin/gop-shot $dir/$Tag-$k.png >/dev/null 2>&1; sleep $gap; done; ls $dir | tr '\n' ' '")
L ('burst: ' + ($burst -replace '\s+', ' '))
L ('harness at the end of the burst: ' + ((Board "tail -3 /Users/Shared/$Tag-pulse.txt 2>/dev/null") -replace '\s+', ' '))
L ('pulled: ' + (PullDir ("root@${Board}:$dir/*.png") $OutDir))
$local = @(Get-ChildItem (Join-Path $OutDir "$Tag-*.png") -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object { $_.FullName })
L ('shots on disk: ' + $local.Count + ' of $Shots asked for')
if ($local.Count -eq 0) { L 'verdict: FAIL - gop-shot took nothing, so the panel could not be read this round'; exit 1 }
L (Str (& python 'tooling\native\pulse-controls.py' $local 2>&1))
L ('dpu at the end: ' + ((Board 'sysctl -n machdep.piano_dpu_snapshot 2>&1 | head -3') -join ' '))

if ($GlassOff) {
  if ($glassBefore -match '^[01]$') { L ('glass: restored to ' + (Board ('launchctl asuser 501 sudo -u piano defaults write com.apple.universalaccess reduceTransparency -int ' + $glassBefore)).Trim()) }
  else { L 'glass: left as set, the session had no prior value to put back' }
}
Board 'pkill -f piano-fs-loop 2>/dev/null; echo stopped' | Out-Null
L '=== pulse leg done ==='
