# The fullscreen leg, on its own terms. The owner's report of 2026-12-04: bilibili's fullscreen animation is choppy, the page's
# white controls stay invisible until the pointer is over them, and after a few toggles the sound is gone - a thing this machine
# has been asked to keep before. Safari cannot be driven into fullscreen without a finger, so /Users/Shared/piano-fs-loop owns the
# window (tooling/native/piano-fs-loop.m) and the repro page brings the clip, the page chrome and a looping audio element:
#
#   tooling/native/fullscreen-leg.ps1 [-Tag ul102fs1] [-Toggles 8] [-PeriodMs 4000] [-GlassOff]
#
# Every poll puts the harness's newest line next to the audio ledger's start/stop records and the GPU's own level, so "the sound
# died at the nth toggle" is read off the log rather than remembered. The shot taken while the window is fullscreen is graded by
# tooling/native/overlay-pixels.py: a red bar (no backdrop-filter), a green bar (with it), and magenta for the page being there.
# -GlassOff repeats the run with Reduce Transparency on, which is the owner's suggested control for the invisible controls.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'fsleg', [int]$Toggles = 8, [int]$PeriodMs = 4000,
       [int]$PollS = 4, [switch]$GlassOff, [string]$PageUrl = '', [string]$HarnessSha = '61a86d4ddd7f790b938093b7910cdbdc246b8f66523bfe5f75389186b4a03f7f',
       [string]$OutDir = 'out\shots')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$log = "logs\$Tag-fsleg.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board([string]$c) { (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1)) }
function BoardFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 $src "root@${Board}:$dst" 2>&1) -join ' ' }
function PullFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=20 "root@${Board}:$src" $dst 2>&1) -join ' ' }
function LedgerText { (Board 'sysctl -n machdep.piano_audio_ledger 2>&1 | tail -130') }
# The pool the compositor allocates from, as the kernel counts it: a fullscreen transition that fills it is the same
# shape as the 2026-11-30 loop, where the panel replayed three frames because BoAlloc returned NoMemory.
function PoolText { ((Board 'sysctl -n machdep.piano_gpu_paged 2>&1 | head -2') -join ' ') -replace '\s+', ' ' }
function LastMs { $max = 0; foreach ($tok in ((LedgerText) -split '\s+')) { if ($tok -match '^[0-9]+,[0-9]+,(?<ms>[0-9]+),') { $v = [long] $Matches['ms']; if ($v -gt $max) { $max = $v } } }; return $max }
function Rows([long]$after) { @(((LedgerText) -split '\s+') | Where-Object { $_ -match '^[0-9]+,[0-9]+,' } | Where-Object { [long] ($_ -split ',')[2] -gt $after }) }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Remove-Item $log -ErrorAction SilentlyContinue
$deadline = [int](($Toggles * $PeriodMs / 1000.0) + 30)
L "=== fullscreen leg $Tag on ${Board}: $Toggles toggles every $PeriodMs ms, deadline ${deadline}s, glass off: $GlassOff ==="
$haveNow = ((Board '/usr/bin/shasum -a 256 /Users/Shared/piano-fs-loop 2>/dev/null || echo missing') -split ' ')[0]
if ($haveNow -ne $HarnessSha) { L ('deploying the harness (the unit has ' + $haveNow + '): ' + (BoardFile 'out\fs-loop\piano-fs-loop' '/Users/Shared/piano-fs-loop') + '; ' + (Board 'chmod 755 /Users/Shared/piano-fs-loop')) }
$haveSha = ((Board '/usr/bin/shasum -a 256 /Users/Shared/piano-fs-loop 2>/dev/null || true') -split ' ')[0]
L ('harness on the board: ' + $haveSha + $(if ($haveSha -eq $HarnessSha) { ' (the recorded build)' } else { ' (NOT the recorded build ' + $HarnessSha.Substring(0,12) + ')' }))
L ('staged page: ' + (BoardFile 'tooling\native\assets\video-overlay-repro.html' '/Users/Shared/video-overlay-repro.html'))
$words = ('one, two, three, four, five, six, seven, eight, nine, ten. ' * 12).Trim()
L ('audio sample: ' + (Board ('say -r 90 -o /tmp/along.aiff "' + $words + '" 2>&1 | head -1; afconvert -f m4af -d aac /tmp/along.aiff /Users/Shared/piano-long.m4a 2>&1 | head -1; ls -l /Users/Shared/piano-long.m4a | tail -1')))
L ('clearing stray players: ' + (Board 'pkill -f piano-fs-loop 2>/dev/null; pkill -f afplay 2>/dev/null; sleep 6; echo cleared'))
# The teardown of a previous round's stream lands in the ledger a few seconds after the kill, so the baseline is taken once
# the wire is quiet: a start record after it is this round's audio, and only a stop after that start is a real regression.
Start-Sleep -Seconds 6
$base = LastMs
L ('ledger clock at the start: newest record at ' + $base + ' ms')
$pool0 = PoolText
L ('gpu pool at the start: ' + $pool0)
if ($GlassOff) {
  L ('glass before: ' + ((Board 'launchctl asuser 501 sudo -u piano defaults read com.apple.universalaccess reduceTransparency 2>&1 | tail -1') -join ''))
  L ('glass: ' + (Board 'launchctl asuser 501 sudo -u piano defaults write com.apple.universalaccess reduceTransparency -bool true'))
}
$fh = $false
# By default the page is the repro: its clip parks so gop-shot will take a frame, and its looping audio element is the
# sound the ledger grades. -PageUrl replaces it with something real (the owner's bilibili report is about a page that
# streams over MSE, which no file in /Users/Shared is), in which case the page's own audio is the thing being graded and
# reachability is checked first so a dead network is never read as a dead media stack.
$url = 'file:///Users/Shared/video-overlay-repro.html?audio=piano-long.m4a&pause=' + [Math]::Min(9000, [int]($PeriodMs / 2))
if ($PageUrl) {
  $url = $PageUrl
  L ('page: ' + $url + '; reachable: ' + ((Board ('curl -s -o /dev/null -m 12 -w "%{http_code} in %{time_total}s" "' + $url + '"')) -join ''))
}
$started = Get-Date
L ('starting: ' + (Board ("rm -f /Users/Shared/$Tag-fs.txt; launchctl asuser 501 sudo -u piano sh -c 'cd /Users/Shared && (nohup /Users/Shared/piano-fs-loop -o /Users/Shared/$Tag-fs.txt -w ""$url"" -n $Toggles -p $PeriodMs -d $deadline > /Users/Shared/$Tag-fs.txt 2>&1 &)' ; echo started") + ' (as the console user, so the window belongs to WindowServer)'))
$shotTaken = $false; $shot = Join-Path $OutDir "$Tag-fs-fullscreen.png"; $verdict = 'PENDING'
$stopsSeen = 0; $startsSeen = 0; $dl = @(); $marks = ''
$named = $false
while (((Get-Date) - $started).TotalSeconds -lt ($deadline + 40)) {
  Start-Sleep -Seconds $PollS
  $h = (Board "tail -6 /Users/Shared/$Tag-fs.txt 2>/dev/null") -replace '\s+', ' '
  $rows = Rows $base
  $st = @($rows | Where-Object { ($_ -split ',')[1] -eq '2' }); $sp = @($rows | Where-Object { ($_ -split ',')[1] -eq '3' })
  $startsSeen = $st.Count; $stopsSeen = $sp.Count
  if ($h -match 'dl=([0-9.]+)') { $dl += [double] $Matches[1] }
  $mark = if ($h -match 'fs: (done[^|]*|toggle \d+ issued \S+|entered fullscreen \S+|exited fullscreen \S+|beat [^ ]+ [^|]*)') { $Matches[1] -replace '\s+', ' ' } else { 'no output yet' }
  $marks = $mark
  $age = [int] ((Get-Date) - $started).TotalSeconds
  L ("t+${age}s: [$mark] ledger starts=$startsSeen stops=$stopsSeen dl=" + (($dl | Select-Object -Last 3) -join '/'))
  $gpuNow = ((Board 'sysctl -n machdep.piano_gpu_state 2>&1 | head -1') -join '')
  if ($gpuNow -match '(lvl=\d+ mhz=\d+ \S* why=\w+)') { $gpuNow = $Matches[1] }
  if (-not $shotTaken -and $h -match 'entered fullscreen' -and $age -gt 6) {
    $shotTaken = $true
    L ('gpu during the churn: ' + ($gpuNow -replace '\s+', ' '))
    Board 'rm -f /Users/Shared/q-fs.png; caffeinate -u -t 6 >/dev/null 2>&1; sleep 2; /usr/local/bin/gop-shot /Users/Shared/q-fs.png 2>&1 | tail -1' | Out-Null
    L ("shot in fullscreen: " + (PullFile '/Users/Shared/q-fs.png' $shot) + ' bytes=' + ((Board 'stat -f%z /Users/Shared/q-fs.png 2>/dev/null') -join ''))
  }
  $running = ($done -notmatch 'fs: done') -and ($h -notmatch 'fs: done')
  if ($stopsSeen -gt 0 -and $running) {
    $stopMs = [long] ((($sp | Select-Object -Last 1) -split ',')[2])
    $startMs = 0; foreach ($r in $st) { $v = [long] (($r -split ',')[2]); if ($startMs -eq 0 -or $v -lt $startMs) { $startMs = $v } }
    if ($startMs -gt 0 -and $stopMs -gt $startMs) { L ("the audio stream died (stop at $stopMs ms, this round started it at $startMs ms) while the window was still churning at [$mark]: this is the reported bug"); $verdict = 'FAIL'; break }
    L ("a stop record at $stopMs ms predates this round's start ($startMs ms): the previous round's teardown, not a regression")
  }
    if ($stopsSeen -gt 0 -and $running -and -not $named) {
    # Name whoever told the output to stop, from the same window the stop record covers, rather than leaving it as a
    # number in a ring buffer: coreaudiod's own lines and the media processes at that moment are the two that differ
    # between "the page released its stream" and "the driver lost the graph".
    $named = $true
    L ('at the stop: ' + ((Board 'sysctl -n machdep.piano_audio_ledger 2>&1 | tail -4') -replace '\s+', ' '))
    L ('coreaudiod around the stop: ' + ((Board 'log show --last 2m --style compact --predicate ''process == "coreaudiod"'' 2>&1 | tail -25') -replace '\s+', ' '))
    L ('media processes at the stop: ' + ((Board 'ps -Ao pid,rss,comm 2>/dev/null | grep -iE ''WebContent|com.apple.CoreMedia|piano-fs-loop|afplay'' | head -8') -replace '\s+', ' '))
  }
if ($h -match 'fs: done') { $verdict = 'PASS'; break }
  if ($h -match 'fullscreen refused|display link refused') { L ("the harness could not do its job: " + ($h -replace '\s+',' ')) }
}
if ($verdict -eq 'PENDING') { $verdict = 'INCONCLUSIVE (no fs: done within the window)' }
$done = (Board "tail -3 '/Users/Shared/$Tag-fs.txt'" 2>&1) -replace '\s+',' '
$pool1 = PoolText
L ('gpu pool at the end: ' + $pool1)
$f0 = -1; $f1 = -1
if ($pool0 -match 'fails=(\d+)') { $f0 = [long] $Matches[1] }
if ($pool1 -match 'fails=(\d+)') { $f1 = [long] $Matches[1] }
if ($f0 -ge 0 -and $f1 -gt $f0) { L ('the churn cost ' + ($f1 - $f0) + ' refused GPU allocations (fails ' + $f0 + ' to ' + $f1 + '): the pool is the limit, as in docs/results-2026-11-30-fullscreen-video-loops-three-frames-because-the-gpu-pool-is-full.md') }
elseif ($f0 -ge 0 -and $f1 -eq $f0) { L ('no new refused GPU allocations across the churn (fails held at ' + $f0 + ')') }
L ('harness finished: ' + $done)
# How long each transition actually took, read from the harness's own marks: a fullscreen animation AppKit animates in
# about 0.4 s reads as "choppy" when the window arrives late, so every toggle-issued to did-enter/did-exit pair is a number
# the owner's complaint can be graded against, without a stopwatch and without a finger.
$full = ((Board ("cat /Users/Shared/" + $Tag + "-fs.txt") 2>&1) -join "`n")
$pairs = @(); $pend = -1.0; $pkind = 'enter'
foreach ($ln in ($full -split "`n")) {
  if ($ln -match 'fs: toggle (\d+) issued at ([0-9.]+)(.*)') {
    $pend = [double]$Matches[2]; $pkind = if ($Matches[3] -match 'leaving') { 'leaving' } else { 'entering' }
  } elseif ($pend -gt 0 -and $ln -match 'fs: (entered|exited) fullscreen at ([0-9.]+)') {
    $pairs += ('{0} {1} {2} ms' -f $Matches[1], $pkind, [math]::Round([double]$Matches[2] - $pend, 0)); $pend = -1.0
  }
}
if ($pairs.Count) { $durs = @($pairs | ForEach-Object { [double](($_ -split ' ')[2]) }); L ('transition durations: ' + ($pairs -join '; ') + ' (median ' + [int](($durs | Sort-Object)[[int]($durs.Count/2)]) + ' ms)') } else { L 'transition durations: no fullscreen notification paired with a toggle' }

L ('presentation cadence seen by the client: ' + $(if ($dl.Count) { 'min ' + (($dl | Measure-Object -Minimum).Minimum) + ' median ' + [int](($dl | Sort-Object)[[int]($dl.Count/2)]) + ' max ' + (($dl | Measure-Object -Maximum).Maximum) + ' over ' + $dl.Count + ' beats' } else { 'no beats' }))
if ($GlassOff) { L ('glass restored: ' + (Board 'launchctl asuser 501 sudo -u piano defaults delete com.apple.universalaccess reduceTransparency 2>&1 | tail -1')) }
if ($shotTaken -and (Test-Path $shot)) { L ('bars: ' + ((python tooling\native\overlay-pixels.py $shot 2>&1) -join ' ')) }
L ('verdict: ' + $verdict + ' (audio stops ' + $stopsSeen + ', starts ' + $startsSeen + '; last mark ' + $marks + ')')
L ('done: ' + $verdict)
Write-Output ('full screen leg ' + $Tag + ': ' + $verdict + ' - log ' + $log)

