# Do the page's controls reach the panel while the page is holding them up? The owner's report of 2026-12-04: bilibili's
# white controls (play, volume, fullscreen, wide) are invisible until the pointer is moved onto them, and the glass effect
# was the suggested suspect. A single screenshot cannot settle it, so the repro page pulses three controls over a playing
# clip and lights a cyan anchor for exactly as long as they are shown; tooling/native/pulse-controls.py then folds a burst
# of panel shots into one verdict per treatment.
#
#   tooling/native/pulse-controls-check.ps1 [-Tag pulse01] [-Fullscreen] [-GlassOff] [-PulseMs 2200] [-Shots 12]
#
# -Ramp grades the page's alpha ramp instead: six boxes of white at asked alpha 0, .2, .4, .6, .8 and 1 over the page's own
#   flat strip, read as numbers by pulse-controls.py --ramp. The owner's 2026-12-04 note that bilibili's 0.6-white
#   icons arrive as nothing is a coverage question, and this is the leg that puts a number on it. No pulsing, no sound.
# -Fullscreen runs the same burst with the window in real fullscreen, which is where bilibili draws its bar: the harness
# (tooling/native/piano-fs-loop.m) owns that window, so the transition needs no finger. -GlassOff repeats the burst with
# Reduce Transparency on and puts the old value back, which is the owner's suggested control.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'pulse', [int]$PulseMs = 2200,
       [int]$Shots = 12, [int]$ShotGapMs = 600, [int]$PauseMs = 4000, [int]$Tries = 25, [int]$SettleS = 12, [switch]$Fullscreen, [switch]$GlassOff, [switch]$Ramp,
       [string]$HarnessSha = '',
       [string]$OutDir = 'out\shots')
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'glass-arm.ps1')   # one arm, one shared verdict line
. (Join-Path $PSScriptRoot 'harness-crash.ps1')   # a page host that aborted already wrote the reason (harness-crash.ps1)
Set-Location (Join-Path $PSScriptRoot '..\..')
# Which build of the harness this leg expects, from the file the build step writes.
if (-not $HarnessSha) { $HarnessSha = (Get-Content 'out\fs-loop\piano-fs-loop.sha256' -EA SilentlyContinue).Trim() }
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
L "=== pulse leg $Tag on ${Board}: period ${PulseMs} ms, $Shots shots every ${ShotGapMs} ms ($Tries tries each), clip pause: ${PauseMs} ms, fullscreen: $Fullscreen, glass off: $GlassOff ==="

. (Join-Path $PSScriptRoot 'board-follow.ps1')
$live = Resolve-LiveBoard $Board $SshPort
if ($live -ne $Board) { L ('board: now at ' + $live + ' (the leg was handed ' + $Board + ')') }
$Board = $live
. (Join-Path $PSScriptRoot 'session-gate.ps1')
$gateRun = if (Get-Command Board -ErrorAction SilentlyContinue) { { param($c) Board $c } } else { { param($c) SH $c } }
if (-not (Test-AquaSession $gateRun { param($m) L $m })) { L 'session: nothing to grade, so the round stops here (exit 6)'; exit 6 }
$haveNow = ((Board '/usr/bin/shasum -a 256 /Users/Shared/piano-fs-loop 2>/dev/null || echo missing') -split ' ')[0]
if ($haveNow -ne $HarnessSha) { L ('deploying the harness (the unit has ' + $haveNow + '): ' + (BoardFile 'out\fs-loop\piano-fs-loop' '/Users/Shared/piano-fs-loop') + '; ' + (Board 'chmod 755 /Users/Shared/piano-fs-loop')) }
L ('staged page: ' + (BoardFile 'tooling\native\assets\video-overlay-repro.html' '/Users/Shared/video-overlay-repro.html') + '; ' + (Board 'ls -l /Users/Shared/piano-1080p30.mp4 2>&1 | tail -1'))
# The bracket in the pattern keeps pkill from matching the very command line that carries it, which would kill the
# cleanup half-way through and leave no shot directory behind (seen on ul102pl6).
L ('clearing stray players: ' + (Board ('mkdir -p ' + $dir + '; pkill -f ''[p]iano-fs-loop'' 2>/dev/null; pkill -f afplay 2>/dev/null; sleep 4; echo cleared')))

# One window, one page, pulsed. With -Fullscreen the harness enters fullscreen once and stays there, which is the shape
# bilibili is in when its bar is invisible; without it the same page is graded in an ordinary window.
# The window has to outlive the burst, and the burst is only as fast as gop-shot; the margin is for ssh, not for luck.
$deadline = [int]($SettleS + ($Shots * ($ShotGapMs + 1000 + $Tries * 110) / 1000.0) + 90)
$toggles = 0; $period = 120000; $hold = ''
if ($Fullscreen) { $toggles = 1; $period = 2500; $hold = '-H' }
if ($Ramp) { $url = 'file:///Users/Shared/video-overlay-repro.html?ramp=1' } else { $url = 'file:///Users/Shared/video-overlay-repro.html?pulse=' + $PulseMs }
# -PauseMs parks the clip: the shot is a 27 MB copy and needs the scanout to hold still for ~35 ms, which it never does while
# a video flips every 8 ms. A parked clip still puts the video layer on the panel, so the box still sits over video content;
# the round without -PauseMs is the one that asks about a moving scanout, and it reports how many tries each shot cost.
# ul127acc 2026-12-05 22:08 ran this leg with the old default 0 and every one of the 12 shots used all 25 tries (~26 s a shot,
# 5.5 min of burst), so the window -d 120 had already closed and the reader found no anchor in the 7 shots it did pull.
if ($PauseMs -gt 0) { $url += '#pause=' + $PauseMs }
L ('starting: ' + (Board ("cd /tmp; rm -f /Users/Shared/$Tag-pulse.txt /Users/Shared/$Tag-pulse.out; launchctl asuser 501 sudo -u piano sh -c 'cd /Users/Shared && (nohup /Users/Shared/piano-fs-loop -o /Users/Shared/$Tag-pulse.txt -w ""$url"" $hold -n $toggles -p $period -d $deadline > /Users/Shared/$Tag-pulse.out 2>&1 &)'; echo launched") + ' (as the console user, so the window belongs to WindowServer; the ( ... &) form lets the launch return at once)'))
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
  $glassBefore = GlassPrefRead { param($c) Board $c }
  L ('glass: reduceTransparency was ' + $glassBefore)
  GlassPrefApply { param($c) Board $c } 1 | ForEach-Object { L $_ }
}

# The burst goes over the wire once: the board takes every shot itself, so the phase coverage does not depend on ssh
# latency, and the whole set comes back in a single transfer.
$gap = [Math]::Round($ShotGapMs / 1000.0, 2)
$burst = Board ("(caffeinate -u -t " + [int]($Shots * ($gap + 3) + 20) + " >/dev/null 2>&1 &); for k in `$(seq 1 $Shots); do t=1; while [ `$t -le $Tries ]; do /usr/local/bin/gop-shot $dir/$Tag-`$k.png >/dev/null 2>&1 && break; t=`$((t+1)); sleep 0.1; done; echo shot-`$k-tries-`$t >> $dir/attempts.txt; sleep $gap; done; cat $dir/attempts.txt | tr '\n' ' '; echo | tr '\n' ' '; ls $dir | tr '\n' ' '")
L ('burst: ' + ($burst -replace '\s+', ' '))
$exhaust = @([regex]::Matches($burst, 'shot-\d+-tries-(\d+)') | Where-Object { [int]$_.Groups[1].Value -ge $Tries })
if ($exhaust.Count) { L ('WARN: ' + $exhaust.Count + ' of ' + $Shots + ' shots spent all ' + $Tries + ' tries on a moving scanout (pause ' + $PauseMs + ' ms), so the burst outlived the window: an UNKNOWN below is the reader being blind, not the page being wrong') }
L ('harness at the end of the burst: ' + ((Board "tail -3 /Users/Shared/$Tag-pulse.txt 2>/dev/null") -replace '\s+', ' '))
L ('pulled: ' + (PullDir ("root@${Board}:$dir/*.png") $OutDir))
$local = @(Get-ChildItem (Join-Path $OutDir "$Tag-*.png") -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object { $_.FullName })
L ("shots on disk: $local.Count of $Shots asked for")
if ($local.Count -eq 0) { L 'verdict: FAIL - gop-shot took nothing, so the panel could not be read this round'; if ($GlassOff) { GlassPrefRestore { param($c) Board $c } $glassBefore | ForEach-Object { L $_ } }; exit 1 }
$folded = Str (& python 'tooling\native\pulse-controls.py' $(if ($Ramp) { '--ramp' }) $local 2>&1)
L $folded
# No anchor in any shot has two causes the panel cannot separate: the page never pulsed, and the page was never there
# because its host aborted. The crash directory can, and naming it is one line rather than six legs of guessing.
if ($folded -notmatch 'verdict: PASS') { L ('page host: ' + (HarnessCrashLine { param($c) Board $c } 'piano-fs-loop' $started)) }
L ('dpu at the end: ' + ((Board 'sysctl -n machdep.piano_dpu_snapshot 2>&1 | head -3') -join ' '))

if ($GlassOff) {
  GlassPrefRestore { param($c) Board $c } $glassBefore | ForEach-Object { L $_ }
  else { L 'glass: left as set, the session had no prior value to put back' }
}
Board 'pkill -f ''[p]iano-fs-loop'' 2>/dev/null; echo stopped' | Out-Null
L '=== pulse leg done ==='
