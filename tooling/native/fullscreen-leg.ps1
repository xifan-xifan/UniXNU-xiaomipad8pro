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
       [int]$PollS = 4, [switch]$GlassOff, [string]$PageUrl = '', [string]$HarnessSha = '',
       [double]$ClickFx = -1, [double]$ClickFy = -1, [switch]$GlassAB, [switch]$FenceAB, [int]$FenceMode = -1, [string]$OutDir = 'out\shots')
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
# The recorded build of the harness, so a leg that reports a number always says which instrument made it.
if (-not $HarnessSha) { $HarnessSha = (Get-Content 'out\fs-loop\piano-fs-loop.sha256' -EA SilentlyContinue).Trim() }
. (Join-Path $PSScriptRoot 'glass-arm.ps1')   # an arm that never landed is the same measurement twice (glass-arm.ps1)
. (Join-Path $PSScriptRoot 'harness-crash.ps1')   # a page host that aborted already wrote the reason (harness-crash.ps1)
if ($GlassAB) {
  # The owner's guess of 2026-12-04 was the glass effect. Two arms, one variable: the same churn with Reduce Transparency
  # off and on, and the two profiles compared bucket by bucket. A glass pass that costs frames shows up here and nowhere else.
  foreach ($arm in @(@('glasson', $false), @('glassoff', $true))) {
    # A hashtable, not an array of '-Name', value pairs: splatting an array binds positionally, so an array here would hand
    # this script's own -Board value to the child's second parameter and the arm would measure nothing while still printing.
    $splat2 = @{ Board = $Board; SshPort = $SshPort; Tag = ($Tag + '-' + $arm[0]); Toggles = $Toggles; PeriodMs = $PeriodMs;
                 PollS = $PollS; OutDir = $OutDir }
    if ($PageUrl) { $splat2.PageUrl = $PageUrl }
    if ($ClickFx -ge 0) { $splat2.ClickFx = $ClickFx; $splat2.ClickFy = $ClickFy }
    if ($arm[1]) { $splat2.GlassOff = $true }
    if ($HarnessSha) { $splat2.HarnessSha = $HarnessSha }
    & (Join-Path $PSScriptRoot 'fullscreen-leg.ps1') @splat2 | Out-Null
  }
  GlassPrefClear $Board $SshPort | ForEach-Object { Write-Output $_ }
  foreach ($arm in @('glasson', 'glassoff')) {
    $t = 'logs\' + $Tag + '-' + $arm + '-fsleg.log'
    if (-not (Test-Path $t)) { Write-Output ($arm + ': no log at ' + $t); continue }
    $stall = @(Select-String -Path $t -Pattern 'stall buckets').Count
    $line = ((Select-String -Path $t -Pattern 'animation: ') | Select-Object -Last 1).Line
    Write-Output ($arm + ' -> ' + $line)
    Write-Output ($arm + ' profiles with a stall: ' + $stall)
  }
  # Were the two arms two settings, or one setting measured twice? The frames are the panel's own answer: an identical pair
  # can only mean the flip never reached what composites the page, and then this A/B has not cleared the glass effect - it has
  # only looked like it. The preference each arm read is quoted from its own log so the line stands on its own.
  $fa = Join-Path $OutDir ($Tag + '-glasson-fs-fullscreen.png'); $fb = Join-Path $OutDir ($Tag + '-glassoff-fs-fullscreen.png')
  $prefs = @()
  foreach ($arm in @('glasson', 'glassoff')) {
    $lt = ((Select-String -Path ('logs\' + $Tag + '-' + $arm + '-fsleg.log') -Pattern 'glass before:|glass: ' -EA SilentlyContinue |
           Select-Object -Last 2 | ForEach-Object { $_.Line }) -join ' ')
    $prefs += ($arm + ': ' + (($lt -replace '\s+', ' ').Trim()))
  }
  $d = GlassPixelDiff $fa $fb
  if ($d.Changed -eq 0) { Write-Output ($script:GlassStillText + ': the two arms' + [char]39 + ' frames match pixel for pixel, so the glass effect was never compared with anything (' + $d.Line + '; ' + ($prefs -join '; ') + ')') }
  elseif ($d.Changed -lt 0) { Write-Output ($script:GlassStillText + ': no frame pair to compare (' + $d.Line + ')') }
  else { Write-Output ($script:GlassLandedText + ': ' + $d.Changed + ' sampled pixels differ between the arms (' + $d.Line + '); ' + ($prefs -join '; ')) }
  exit 0
}
if ($FenceAB) {
  # The one part of the flip path with a runtime switch, so this arm needs no reflash and changes one thing: the fence a swap
  # waits for is either waited on in the legacy sleep or with a system-critical sleep of up to 1 ms and no requested leeway
  # (machdep.native_gop_fence_deadline, NativeGopDisplay.cpp:1162, docs/drivers/native-gop-display.md). The owner's choppiness
  # is the queue in front of a frame, and how promptly the display thread comes back after the GPU retires is exactly the
  # difference the two arms take. A boot without the OID refuses inside each arm rather than printing two identical profiles.
  foreach ($arm in @(@('fencelegacy', 0), @('fencedeadline', 1))) {
    $splat3 = @{ Board = $Board; SshPort = $SshPort; Tag = ($Tag + '-' + $arm[0]); Toggles = $Toggles; PeriodMs = $PeriodMs;
                 PollS = $PollS; OutDir = $OutDir; FenceMode = $arm[1] }
    if ($PageUrl) { $splat3.PageUrl = $PageUrl }
    if ($ClickFx -ge 0) { $splat3.ClickFx = $ClickFx; $splat3.ClickFy = $ClickFy }
    if ($HarnessSha) { $splat3.HarnessSha = $HarnessSha }
    & (Join-Path $PSScriptRoot 'fullscreen-leg.ps1') @splat3 | Out-Null
  }
  foreach ($arm in @('fencelegacy', 'fencedeadline')) {
    $t3 = 'logs\' + $Tag + '-' + $arm + '-fsleg.log'
    if (-not (Test-Path $t3)) { Write-Output ($arm + ': no log at ' + $t3); continue }
    $stall3 = @(Select-String -Path $t3 -Pattern 'fence arm refused').Count
    $set3 = ((Select-String -Path $t3 -Pattern 'fence arm: |fence arm refused') | Select-Object -First 1).Line
    $line3 = ((Select-String -Path $t3 -Pattern 'animation: ') | Select-Object -Last 1).Line
    Write-Output ($arm + ' -> ' + (($set3 -replace '\s+', ' ').Trim()) + ' ;; ' + (($line3 -replace '\s+', ' ').Trim()) + $(if ($stall3) { ' ;; REFUSED' } else { '' }))
  }
  exit 0
}
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$log = "logs\$Tag-fsleg.log"
$fsLabel = 'piano.fsl.' + ($Tag -replace '[^A-Za-z0-9.-]', '-')
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board([string]$c) { (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1)) }
function BoardStdin([string]$s) { (Str ($s | & ssh -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" "sh -s" 2>&1)) }
function BoardFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 $src "root@${Board}:$dst" 2>&1) -join ' ' }
function PullFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=20 "root@${Board}:$src" $dst 2>&1) -join ' ' }
function LedgerText { (Board 'sysctl -n machdep.piano_audio_ledger 2>&1 | tail -130') }
# The pool the compositor allocates from, as the kernel counts it: a fullscreen transition that fills it is the same
# shape as the 2026-11-30 loop, where the panel replayed three frames because BoAlloc returned NoMemory.
function PoolText { ((Board 'sysctl -n machdep.piano_gpu_paged 2>&1 | head -2') -join ' ') -replace '\s+', ' ' }
# The driver's live summary, republished every second while the mic path is registered (piano-audio-mic defaults to 1, so the
# 1 Hz branch at AudioDsp.cpp:734 is the one this boot takes). It is the only place the periods-with-sound counter is readable
# from userland, and it is what separates "the page stopped asking" from "our worker stopped being fed".
function LiveText { (((Board 'ioreg -l -n PianoAudio 2>&1 | grep -a piano-audio-live') -join ' ') -replace '\s+', ' ') }
function LastMs { $max = 0; foreach ($tok in ((LedgerText) -split '\s+')) { if ($tok -match '^[0-9]+,[0-9]+,(?<ms>[0-9]+),') { $v = [long] $Matches['ms']; if ($v -gt $max) { $max = $v } } }; return $max }
function Rows([long]$after) { @(((LedgerText) -split '\s+') | Where-Object { $_ -match '^[0-9]+,[0-9]+,' } | Where-Object { [long] ($_ -split ',')[2] -gt $after }) }

# The driver's own words about the stop. AudioLive names why it took the speaker down and whether it latched the path off for
# the rest of the boot (package/PianoAudio/AudioLive.c:1466), and that difference decides whose fix this is: a stream the page
# never reopened, or a guard that stopped answering. oslog is the only place those lines land.
# Can a new stream still start? A fresh sample that earns a start record says this side is answering, so the silence belongs to
# whoever let go of the old stream; a fresh sample with no start record says the path is latched off on this side.
function DriverReason {
  # The speaker path's own state first: machdep.piano_audio_spk_state prints `OFF for this boot` when AudioLive latched the path
  # (package/PianoAudio/AudioLive.c:453), which needs no oslog and survives a rolled-over log ring. The driver's own lines are the
  # second half: they name which guard fired, and they are the only place a late stop is counted out loud.
  $state = (((Board 'sysctl -n machdep.piano_audio_spk_state 2>&1 | tail -1') -join '') -replace '\s+', ' ').Trim()
  $lines = (((Board 'log show --style compact --last 3m --predicate ''eventMessage CONTAINS \"live: speaker\"'' 2>&1 | grep -aEi \"OFF for this boot|late stop|stopped by|faded to silence|comes back with the next sound\" | tail -3') -join ' ') -replace '\s+', ' ').Trim()
  return ('speaker state: ' + $(if ($state) { $state } else { 'unread' }) + '; driver lines: ' + $(if ($lines) { $lines } else { 'none with live: speaker in the last 3 min' }))
}
function Probe-FreshStream([long]$afterMs) {
  Board 'test -s /tmp/aleg.aiff || say -o /tmp/aleg.aiff audio-leg-probe; rm -f /tmp/afresh.log; afplay -v 0.9 /tmp/aleg.aiff >/tmp/afresh.log 2>&1 & echo started' | Out-Null
  $t0 = Get-Date
  while (((Get-Date) - $t0).TotalSeconds -lt 12) {
    Start-Sleep -Seconds 3
    if (@(Rows $afterMs | Where-Object { ($_ -split ',')[1] -eq '2' }).Count) { return ('a fresh stream started in ' + [int]((Get-Date) - $t0).TotalSeconds + ' s') }
  }
  return ('no start record in 12 s; speaker ' + (((Board 'sysctl -n machdep.piano_audio_spk_state 2>&1 | tail -1') -join '') -replace '\s+', ' ').Trim() + ' and afplay said ' + (((Board 'tail -1 /tmp/afresh.log 2>&1') -join '') -replace '\s+', ' ').Trim())
}
# --- the audio rule (host-tested: tooling/native/tests/test-fsleg-grader.ps1 feeds it fixtures) ---
# The ledger stamps 2 for a stream start and 3 for a stop, both on the kernel clock. A stop is the owner's bug only when
# three things hold: it is later than this round's first start, this round really started, and the harness was still
# churning when it landed. Without the third, the teardown of a finished round - or of a round that never started - reads
# as a failure, which is what happened at t+4 s on ul96fsglass with the harness file still empty.
function AudioGrade([string]$harnessText, [string[]]$rows) {
  $st = @($rows | Where-Object { ($_ -split ',')[1] -eq '2' })
  $sp = @($rows | Where-Object { ($_ -split ',')[1] -eq '3' })
  $out = @{ Starts = $st.Count; Stops = $sp.Count; Verdict = 'PASS'; Reason = '' }
  if ($sp.Count -eq 0) {
    if ($st.Count -eq 0) { $out.Verdict = 'PENDING'; $out.Reason = 'no start record since the launch, so the sample has not reached the DSP' }
    return $out
  }
  $stopMs = [long] (($sp | Select-Object -Last 1) -split ',')[2]
  $out['StopMs'] = $stopMs
  $startMs = 0
  foreach ($x in $st) { $v = [long] (($x -split ',')[2]); if ($startMs -eq 0 -or $v -lt $startMs) { $startMs = $v } }
  if ($startMs -eq 0 -or $stopMs -le $startMs) {
    $out.Verdict = 'PREV'
    $out.Reason = 'the stop at ' + $stopMs + ' ms predates ' + $(if ($startMs) { 'this round start at ' + $startMs + ' ms' } else { 'any start of ours' }) + ': another player teardown, not a regression'
    return $out
  }
  if ($harnessText -notmatch 'fs: ') { $out.Verdict = 'PENDING'; $out.Reason = 'a stop at ' + $stopMs + ' ms with nothing from the harness yet, so it cannot be attributed to this round'; return $out }
  if ($harnessText -match 'fs: done') { $out.Verdict = 'PASS'; $out.Reason = 'the round printed fs: done, so the stop at ' + $stopMs + ' ms is its own teardown'; return $out }
  $out.Verdict = 'FAIL'; $out.Reason = 'stop at ' + $stopMs + ' ms after this round started it at ' + $startMs + ' ms'
  return $out
}
# --- end of the audio rule ---
# --- the feed rule (host-tested: tooling/native/tests/test-fsleg-feed.ps1 feeds it the driver's own words) ---
# The owner's second report is a picture that keeps moving and a sound that stopped. Two causes wear the same face from the seat
# of the chair: the page let go of its stream, or our own worker stopped being fed. The ledger alone cannot tell them apart,
# because a page that stopped asking and a worker that stopped filling look identical there. The driver publishes the counters
# that do (package/PianoAudio/AudioDsp.cpp:299 liveSummary):
#
#   level 9: speaker Up (1 starts, 51234 periods, 50900 with sound, 3 underruns, 5 slips), mic ... ; frames offered 4e6, taken 4e6, dropped 0; ...
#
# So the two reads that bracket the churn decide the question: the periods that carried sound have to keep growing while the
# window is toggling. Underruns, slips and drops are quoted rather than judged, because nothing has measured what a fullscreen
# animation is allowed to cost on this panel, and an invented threshold would only manufacture a FAIL.
function AudioFeed([string]$text) {
  $f = @{ Ok = $false; Periods = 0; Sound = 0; Underruns = 0; Slips = 0; Dropped = 0; Guard = 'none' }
  if ($text -notmatch '(\d+) periods, (\d+) with sound, (\d+) underruns, (\d+) slips\)') { return $f }
  $f.Periods = [long]$Matches[1]; $f.Sound = [long]$Matches[2]
  $f.Underruns = [long]$Matches[3]; $f.Slips = [long]$Matches[4]
  if ($text -match 'dropped (\d+)') { $f.Dropped = [long]$Matches[1] }
  if ($text -match 'guard (run|wait|off)') { $f.Guard = $Matches[1] }
  $f.Ok = $true
  return $f
}
function FeedGrade($before, $after) {
  if (-not $before -or -not $before.Ok -or -not $after -or -not $after.Ok) {
    return [pscustomobject]@{ State = 'UNKNOWN'; Why = 'no piano-audio-live read on both sides of the churn, so nothing here says which side of the wire went quiet' }
  }
  $d = @{ Periods = $after.Periods - $before.Periods; Sound = $after.Sound - $before.Sound
          Underruns = $after.Underruns - $before.Underruns; Slips = $after.Slips - $before.Slips
          Dropped = $after.Dropped - $before.Dropped }
  if ($d.Sound -le 0) {
    return [pscustomobject]@{ State = 'FAIL'; Why = 'the driver fed ' + [string]$d.Sound + ' periods with sound across the churn (' + [string]$d.Periods + ' periods, guard ' + $after.Guard + '): our side stopped filling the speaker while the window was still moving' }
  }
  return [pscustomobject]@{ State = 'PASS'; Why = [string]$d.Sound + ' periods with sound across the churn, ' + [string]$d.Underruns + ' underruns and ' + [string]$d.Slips + ' slips added, guard ' + $after.Guard }
}
# --- end of the feed rule ---
# --- the hop rule (host-tested: tooling/native/tests/test-fsleg-grader.ps1 feeds it the driver's own words) ---
# Every ten seconds of activity the driver prints the four hops of its swaps: programmed to the copy thread taking the job, to
# the GPU fence passing, to the flip latched, and to jobDoneAction running
# (package/NativeGopDisplay/NativeGopDisplay.cpp:1496-1502). The flip pipeline is one deep - waitLatch() in
# package/PianoDpu/DpuFlip.h is paid in whole 8333 ns periods - so the hop that eats a period is the choppiness the owner
# watches, and which of the four it is decides whether the fix belongs to the compositor, the GPU or our own flip queue.
function HopRule([string[]]$lines) {
  $rows = @()
  foreach ($ln in $lines) {
    if ($ln -match 'four hops of those swaps \(mean over (\d+).*copy thread (\d+) us \((\d+)\).*GPU fence (\d+) us \((\d+)\).*flip latched (\d+) us \((\d+)\).*jobDoneAction running (\d+) us \((\d+)\)') {
      $rows += [pscustomobject]@{ N = [long]$Matches[1]; Take = [long]$Matches[2]; Fence = [long]$Matches[4]; Flip = [long]$Matches[6]; Run = [long]$Matches[8] }
    }
  }
  # One impossible row is enough to move a mean of means: with the four stamps taken from different passes the driver used
  # to print take 7753990783402 us (15 of the 666 reports of 2026-12-04), and the attribution then named the wrong hop. The
  # driver now refuses to add an unordered report (NativeGopDisplay.cpp's fHopStale), but the installed set predates that,
  # so anything whose own hop cannot fit in 120 ms - fourteen periods of this panel - is dropped here and counted.
  $dropped = @($rows | Where-Object { $_.Take -gt 120000 -or $_.Fence -gt 120000 -or $_.Flip -gt 120000 -or $_.Run -gt 120000 })
  if ($dropped.Count) { $rows = @($rows | Where-Object { $dropped -notcontains $_ }) }
  $droppedText = $(if ($dropped.Count) { '; ' + $dropped.Count + ' impossible report(s) left out (a hop over 120 ms is not a frame waiting)' } else { '' })
  if ($rows.Count -eq 0) {
    $why = $(if ($dropped.Count) { 'hops: every report this round printed was impossible, so nothing can be attributed and the driver is older than the fHopStale guard' } else { 'hops: nothing to attribute - no four-hops line in the captured console, so the ten-second report never reached logs/usb-console (tooling/native/capture-com.ps1 -Resident writes it)' })
    return @{ Count = 0; Text = $why; Why = $why }
  }
  $n = $rows.Count
  $take = [long](($rows | Measure-Object -Property Take -Average).Average)
  $fence = [long](($rows | Measure-Object -Property Fence -Average).Average)
  $flip = [long](($rows | Measure-Object -Property Flip -Average).Average)
  $run = [long](($rows | Measure-Object -Property Run -Average).Average)
  $swaps = [long](($rows | Measure-Object -Property N -Sum).Sum)
  $sum = [math]::Max(1, ($take + $fence + $flip + $run))
  $worst = @(@('the copy thread taking it', $take), @('the GPU fence', $fence), @('the wait for the flip latching', $flip), @('jobDoneAction running', $run)) | Sort-Object -Property @{e = { $_[1] }} -Descending | Select-Object -First 1
  $why = if ($worst[0] -eq 'the GPU fence') { 'the GPU fence is what holds a frame past its deadline, so the animation waits on the GPU rather than on the panel' }
  elseif ($worst[0] -eq 'the wait for the flip latching') { 'the wait for the latch owns the period, which is the 2026-12-02 shape (latch p50 5.75 ms of an 8.33 ms period): a flush that misses the imminent vsync waits a whole period and the queue behind it inherits the loss, so the fix belongs to the flip path' }
  elseif ($worst[0] -eq 'the copy thread taking it') { 'the copy thread is slow to pick up a swap that is already programmed, which is a WindowServer-side schedule and not our panel path' }
  else { 'the swap is latched on time and only jobDoneAction runs late, so a completion is reported after the fact rather than a frame being held' }
  @{ Count = $n; Swaps = $swaps; Take = $take; Fence = $fence; Flip = $flip; Run = $run;
     Text = ('hops over ' + $n + ' reports, ' + $swaps + ' swaps (mean us): take ' + $take + ' fence ' + $fence + ' flip ' + $flip + ' run ' + $run +
             '; the biggest is ' + $worst[0] + ' at ' + [math]::Round(100.0 * $worst[1] / $sum) + ' % of the four, against one period of 8333 us at 119.997 Hz' + $droppedText)
     Why = $why }
}
# --- end of the hop rule ---
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Remove-Item $log -ErrorAction SilentlyContinue
$deadline = [int](($Toggles * $PeriodMs / 1000.0) + 30)
. (Join-Path $PSScriptRoot 'board-follow.ps1')
$live = Resolve-LiveBoard $Board $SshPort
if ($live -ne $Board) { L ('board: now at ' + $live + ' (the leg was handed ' + $Board + ')') }
$Board = $live
. (Join-Path $PSScriptRoot 'session-gate.ps1')
$gateRun = if (Get-Command Board -ErrorAction SilentlyContinue) { { param($c) Board $c } } else { { param($c) SH $c } }
if (-not (Test-AquaSession $gateRun { param($m) L $m })) { L 'session: nothing to grade, so the round stops here (exit 6)'; exit 6 }
L "=== fullscreen leg $Tag on ${Board}: $Toggles toggles every $PeriodMs ms, deadline ${deadline}s, glass off: $GlassOff ==="
$haveNow = ((Board '/usr/bin/shasum -a 256 /Users/Shared/piano-fs-loop 2>/dev/null || echo missing') -split ' ')[0]
if ($haveNow -ne $HarnessSha) { L ('deploying the harness (the unit has ' + $haveNow + '): ' + (BoardFile 'out\fs-loop\piano-fs-loop' '/Users/Shared/piano-fs-loop') + '; ' + (Board 'chmod 755 /Users/Shared/piano-fs-loop')) }
$haveSha = ((Board '/usr/bin/shasum -a 256 /Users/Shared/piano-fs-loop 2>/dev/null || true') -split ' ')[0]
L ('harness on the board: ' + $haveSha + $(if ($haveSha -eq $HarnessSha) { ' (the recorded build)' } else { ' (NOT the recorded build ' + $HarnessSha.Substring(0,12) + ')' }))
L ('staged page: ' + (BoardFile 'tooling\native\assets\video-overlay-repro.html' '/Users/Shared/video-overlay-repro.html'))
$words = ('one, two, three, four, five, six, seven, eight, nine, ten. ' * 12).Trim()
L ('audio sample: ' + (Board ('say -r 90 -o /tmp/along.aiff "' + $words + '" 2>&1 | head -1; afconvert -f m4af -d aac /tmp/along.aiff /Users/Shared/piano-long.m4a 2>&1 | head -1; ls -l /Users/Shared/piano-long.m4a | tail -1')))
L ('clearing stray players: ' + (Board ('pkill -f piano-fs-loop 2>/dev/null; pkill -f afplay 2>/dev/null; launchctl asuser 501 launchctl remove ' + $fsLabel + ' 2>/dev/null; sleep 6; echo cleared')))
# The teardown of a previous round's stream lands in the ledger a few seconds after the kill, so the baseline is taken once
# the wire is quiet: a start record after it is this round's audio, and only a stop after that start is a real regression.
Start-Sleep -Seconds 6
$base = LastMs
L ('ledger clock at the start: newest record at ' + $base + ' ms')
$pool0 = PoolText
L ('gpu pool at the start: ' + $pool0)
if ($GlassOff) {
  $glassBefore = GlassPrefRead { param($c) Board $c }
  L ('glass before: ' + $glassBefore)
  GlassPrefApply { param($c) Board $c } 1 | ForEach-Object { L $_ }
}
# The fence arm, applied before the churn so the whole run sits inside one setting, and put back at the end. The OID exists
# only on the 120 Hz flip path with GPU fences enabled, so a boot that has not registered it is refused here rather than
# measured twice - the lesson of the ul49 defer arm, whose verdict came from a knob the running code had already overwritten.
$fenceBefore = ''
if ($FenceMode -ge 0) {
  $read = ((Board 'sysctl -n machdep.native_gop_fence_deadline 2>&1') -join ' ')
  if ($read.Trim() -notmatch '^[01]$') {
    L ('fence arm refused: ' + (($read -replace '\s+', ' ').Trim()) + ' - this boot has no deadline control, so the two arms would be one measurement twice')
    Board ('pkill -f ''[p]iano-fs-loop'' 2>/dev/null; launchctl asuser 501 launchctl remove ' + $fsLabel + ' 2>/dev/null; sleep 2; echo stopped-left=$(pgrep -x piano-fs-loop | wc -l)-jobs=$(launchctl asuser 501 launchctl list 2>/dev/null | grep -c piano.fsl)') | Out-Null
    exit 1
  }
  $fenceBefore = $read.Trim()
  $wrote = ((Board ('sysctl -w machdep.native_gop_fence_deadline=' + $FenceMode + ' 2>&1')) -join ' ')
  $back = ((Board 'sysctl -n machdep.native_gop_fence_deadline 2>&1') -join ' ').Trim()
  L ('fence arm: was ' + $fenceBefore + ', wrote ' + $FenceMode + ' (' + (($wrote -replace '\s+', ' ').Trim()) + '), reads back ' + $back)
  if ($back -ne [string]$FenceMode) {
    L ('fence arm refused: the sysctl still reads ' + $back + ' after writing ' + $FenceMode + ', so nothing was armed')
    Board ('pkill -f ''[p]iano-fs-loop'' 2>/dev/null; launchctl asuser 501 launchctl remove ' + $fsLabel + ' 2>/dev/null; sleep 2; echo stopped-left=$(pgrep -x piano-fs-loop | wc -l)-jobs=$(launchctl asuser 501 launchctl list 2>/dev/null | grep -c piano.fsl)') | Out-Null
    exit 1
  }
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
# -P puts the transition under a 100 ms x 20 bucket scope, -F asks the page for its own fullscreen state, and -C is the
# page's own fullscreen button - the only way an element fullscreen happens without a finger on the glass.
$harnessArgs = ('-n {0} -p {1} -d {2} -P -F' -f $Toggles, $PeriodMs, $deadline)
if ($ClickFx -ge 0 -and $ClickFy -ge 0) { $harnessArgs += (' -C {0},{1}' -f $ClickFx, $ClickFy) }
if ($PageUrl) {
  # Measured on the build Mac (tooling/native/piano-fs-loop.m against the same WebKit): a WKWebView hands out no
  # requestFullscreen for a div at all, so our own window cannot stand in for a page's element fullscreen. A real page has
  # to be driven in Safari, and the only unattended way to press Safari's own button is the panel's own frame injection
  # (machdep.piano_touch_inject, gated by the TEST-ONLY piano-touch-inject=1 boot argument) on a diagnostic set.
  L ('element fullscreen: this leg can churn window fullscreen here; a page taking the Space needs the injection set (package/PianoTouch/TouchInject.h), see docs/host-checklist.md')
}
$started = Get-Date
$fsFile = '/Users/Shared/' + $Tag + '-fs.txt'
$fsRun = '/Users/Shared/' + $Tag + '-fs-run.sh'
# The harness goes to launchd as its own script file: an inner `sh -c` inside the submitted arguments loses its -c on the way
# through launchctl, and the whole command line then comes back as one missing program name.
$launchSh = (@('#!/bin/sh', 'rm -f FFILE', 'cat > FFRUN <<PFASS', '#!/bin/sh', 'cd /Users/Shared', 'exec /Users/Shared/piano-fs-loop -o FFILE -w "UURL" AARGS', 'PFASS', 'chmod 755 FFRUN', 'launchctl asuser 501 launchctl remove LLABEL 2>/dev/null', 'launchctl asuser 501 launchctl submit -l LLABEL -o FFILE -e FFILE -- /bin/sh FFRUN', 'sleep 2', 'grep -c "fs: start" FFILE || echo "no start line yet"') -join [string][char]10)
$launchSh = $launchSh.Replace('FFILE', $fsFile).Replace('FFRUN', $fsRun).Replace('LLABEL', $fsLabel).Replace('UURL', $url).Replace('AARGS', $harnessArgs)
L ('starting: ' + (BoardStdin $launchSh) + ' (handed to launchd in the console user domain as its own script, so the window belongs to WindowServer and the ssh call returns at once)')
$shotTaken = $false; $shot = Join-Path $OutDir "$Tag-fs-fullscreen.png"; $verdict = 'PENDING'
$gpuSamples = @()   # age, the level line, and whether a transition was in flight when it was read
$stopsSeen = 0; $startsSeen = 0; $dl = @(); $marks = ''
$named = $false
$noted = $false
$lastAg = $null
# Proof of life before attribution: the ledger clock and the harness clock are different clocks, and the launch call can
# block for the whole churn. Nothing in the ledger is graded until the harness file says fs: start.
$sawStart = $false
for ($w = 1; $w -le 8 -and -not $sawStart; $w++) {
  Start-Sleep -Seconds 2
  $h0 = (Board "pgrep -x piano-fs-loop >/dev/null 2>&1 && echo running || grep -c ""fs: start"" /Users/Shared/$Tag-fs.txt 2>/dev/null") -replace '\s+', ' '
  if ($h0 -match '^[1-9]|running') { $sawStart = $true }
}
L ('proof of life: ' + $(if ($sawStart) { 'fs: start in the file after ' + (2 * $w) + ' s' } else { 'no fs: start after 16 s, so the harness never started and nothing in the ledger belongs to this round' }))
$feed0 = AudioFeed (LiveText)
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
  if ($gpuNow -match 'lvl=\d+') { $gpuSamples += ,@($age, ($gpuNow -replace '\s+', ' '), $(if ($h -match 'fs: transition') { 1 } else { 0 })) }
  if (-not $shotTaken -and $h -match 'entered fullscreen' -and $age -gt 6) {
    $shotTaken = $true
    L ('gpu during the churn: ' + ($gpuNow -replace '\s+', ' '))
    Board 'rm -f /Users/Shared/q-fs.png; caffeinate -u -t 6 >/dev/null 2>&1; sleep 2; /usr/local/bin/gop-shot /Users/Shared/q-fs.png 2>&1 | tail -1' | Out-Null
    L ("shot in fullscreen: " + (PullFile '/Users/Shared/q-fs.png' $shot) + ' bytes=' + ((Board 'stat -f%z /Users/Shared/q-fs.png 2>/dev/null') -join ''))
  }
  $ag = AudioGrade $h $rows
  $lastAg = $ag
  $startsSeen = $ag.Starts; $stopsSeen = $ag.Stops
  if ($ag.Verdict -eq 'FAIL' -and -not $named) {
    # Name whoever told the output to stop, from the same window the stop record covers, rather than leaving it as a
    # number in a ring buffer: coreaudiod's own lines and the media processes at that moment are the two that differ
    # between "the page released its stream" and "our side lost the graph". It has to be taken before the break,
    # because the moment the stop lands is the only moment any of it is readable.
    $named = $true
  $stopMs = $ag.StopMs
  if (-not $stopMs) { $stopMs = LastMs }
    L ('the audio stream died (' + $ag.Reason + ') while the window was still churning at [' + $mark + ']: this is the reported bug')
    L ('at the stop: ' + ((Board 'sysctl -n machdep.piano_audio_ledger 2>&1 | tail -4') -replace '\s+', ' '))
    L ('coreaudiod around the stop: ' + ((Board 'log show --last 2m --style compact --predicate ''process == "coreaudiod"'' 2>&1 | tail -25') -replace '\s+', ' '))
    L ('amps at the stop: ' + ((Board 'sysctl -n machdep.piano_audio_spk_state machdep.piano_audio_spk_live machdep.piano_audio_age 2>&1 | head -3') -replace '\s+', ' '))
    L ('the driver at the stop: ' + ((Board 'ioreg -l -n PianoAudio 2>&1 | grep -a piano-audio- | head -4') -replace '\s+', ' '))
    L ('media processes at the stop: ' + ((Board 'ps -Ao pid,rss,comm 2>/dev/null | grep -iE ''WebContent|com.apple.CoreMedia|piano-fs-loop|afplay'' | head -8') -replace '\s+', ' '))
    $verdict = 'FAIL'; break
  }
  if ($ag.Reason -and -not $noted) { $noted = $true; L ('audio ledger: ' + $ag.Reason) }
if ($h -match 'fs: done') { $verdict = 'PASS'; break }
  if ($h -match 'fullscreen refused|display link refused') { L ("the harness could not do its job: " + ($h -replace '\s+',' ')) }
}
if ($verdict -eq 'PENDING') { $verdict = 'INCONCLUSIVE (no fs: done within the window)' }
# The panel cannot separate a busy scanout from a host that died at launch, so ask the unit's own crash reports which it was.
if ($verdict -like 'INCONCLUSIVE*') { L ('page host: ' + (HarnessCrashLine { param($c) Board $c } 'piano-fs-loop' $started)) }
# Which side went quiet, in the driver's own counters rather than in the ear: read before the churn started and after it ended,
# so the round that loses the sound also says whether our worker was still filling it.
$feed = FeedGrade $feed0 (AudioFeed (LiveText))
L ('audio feed: ' + $feed.State + ' (' + $feed.Why + '); the feed probe only covers the mix graph, a passthrough stream is silent to it)')

# A silence that lands during the churn has to say which side went quiet, in one machine-readable line: the driver's own stop
# reason plus whether a brand-new stream can still start. Without the second half the two candidate fixes - a stream nobody
# reopened, or a speaker path latched off for the boot - read the same out of the ledger.
$reason = ''
$fresh = ''
if ($verdict -eq 'FAIL' -and $stopMs) {
  $reason = DriverReason
  $fresh = Probe-FreshStream $stopMs
  L ('driver reason at the silence: ' + $(if ($reason) { $reason } else { 'no stop line in oslog for the last 3 min (log show found no live: speaker line)' }))
  L ('a fresh stream after the silence: ' + $fresh)
}
$cause = if ($reason -match 'late stops in a row') { ('FAIL (the run latch: three streams in a row never reached health, so the path waits for a restart: ' + $reason + ')') }
elseif ($reason -match 'OFF for this boot') { ('FAIL (the driver latched the speaker path off for this boot: ' + $reason + ')') }
elseif ($reason -match 'late stop') { ('FAIL (late stop(s) of the output pump' + $(if ($fresh -like 'a fresh stream started*') { '; the path answered the next stream, so the sound comes back' } else { '; a fresh stream says whether it is off' }) + ': ' + $reason + ')') }
elseif ($fresh -like 'a fresh stream started*') { ('FAIL (this side still starts a new stream, so the silence is the old stream nobody reopened: ' + $fresh + ')') }
elseif ($fresh -like 'no start record*') { ('FAIL (this side will not start a new stream either: ' + $fresh + ')') }
elseif ($verdict -eq 'FAIL') { 'UNKNOWN (the churn lost the sound and neither the driver line nor the fresh stream answered)' }
else { 'none (this churn never lost the sound, so there was no silence to name)' }
L ('silence cause: ' + $cause)
# The sound, stated once in the leg's own words, because the acceptance table reads this line and not the churn: a stop of
# our own stream that lands while the window is still toggling is the owner's mute, and anything else is a teardown.
$sound = if (-not $lastAg) { 'PENDING (the ledger was never read, so this round graded no stream at all)' }
elseif ($lastAg.Verdict -eq 'FAIL') { 'FAIL (' + $lastAg.Reason + ')' }
elseif ($lastAg.Verdict -eq 'PREV') { 'PASS (' + $lastAg.Reason + ')' }
elseif ($lastAg.Verdict -eq 'PENDING') { 'PENDING (' + $lastAg.Reason + ')' }
else { 'PASS (' + $lastAg.Starts + ' start and ' + $lastAg.Stops + ' stop, in that order)' }
L ('sound: ' + $sound)
$done = (Board "tail -3 '/Users/Shared/$Tag-fs.txt'" 2>&1) -replace '\s+',' '
$pool1 = PoolText
L ('gpu pool at the end: ' + $pool1)
$f0 = -1; $f1 = -1
if ($pool0 -match 'fails=(\d+)') { $f0 = [long] $Matches[1] }
if ($pool1 -match 'fails=(\d+)') { $f1 = [long] $Matches[1] }
if ($f0 -ge 0 -and $f1 -gt $f0) { L ('the churn cost ' + ($f1 - $f0) + ' refused GPU allocations (fails ' + $f0 + ' to ' + $f1 + '): the pool is the limit, as in docs/results-2026-11-30-fullscreen-video-loops-three-frames-because-the-gpu-pool-is-full.md') }
elseif ($f0 -ge 0 -and $f1 -eq $f0) { L ('no new refused GPU allocations across the churn (fails held at ' + $f0 + ')') }
# Who is holding the pool, and what the round leaves behind once the client has had a minute to release it. The ratchet the
# 2026-11-30 loop came from is a floor that climbs round after round, so the floor - not the peak - is the number to watch,
# and a floor that climbs without a named holder is a guess. machdep.piano_gpu_opens is that name (per-open residency),
# read in the same breath as the settled pool so the two lines can be compared without a second round.
function OpenText { ((Board 'sysctl -n machdep.piano_gpu_opens 2>&1 | head -8') -join ' ') -replace '\s+', ' ' }
$held0 = OpenText
L ('holders at the start: ' + $held0)
Start-Sleep -Seconds 60
$pool2 = PoolText
L ('gpu pool 60 s after the churn: ' + $pool2)
L ('holders after the settle: ' + (OpenText))
function PoolMiB([string]$t) { if ($t -match 'pool=(\d+)/(\d+)M') { return [long]$Matches[1] } return -1 }
$a0 = PoolMiB $pool0; $a2 = PoolMiB $pool2
if ($a0 -ge 0 -and $a2 -ge 0) {
  $kept = $a2 - $a0
  if ($kept -gt 64) { L ('the round kept ' + $kept + ' MiB of pool after a minute of quiet (start ' + $a0 + 'M, now ' + $a2 + 'M): that floor is what ratchets toward the wall, and the holder line above names who kept it') }
  else { L ('pool floor after the round: ' + $a2 + 'M against ' + $a0 + 'M before, so nothing meaningful was kept') }
}
# Which of the four hops held a frame during this churn. The driver reports every ten seconds of activity, so the last few
# reports are this round's, and the console capture is the only place the line exists until something reads it.
$hopFiles = @(Get-ChildItem 'logs\usb-console' -Filter '*.log' -Recurse -EA SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 3)
$hopLines = @($hopFiles | ForEach-Object { @((Select-String -Path $_.FullName -Pattern 'four hops of those swaps' -EA SilentlyContinue | Select-Object -Last 4)).Line })
$hop = HopRule ([string[]]$hopLines)
L ($hop.Text + $(if ($hop.Why) { '; ' + $hop.Why } else { '' }))
$deferLine = @($hopFiles | ForEach-Object { @((Select-String -Path $_.FullName -Pattern 'swaps completed once the copy thread was done' -EA SilentlyContinue | Select-Object -Last 1)).Line }) | Select-Object -Last 1
if ($deferLine) { $t = ($deferLine -replace '\s+', ' '); L ('deferred swaps: ' + $t.Substring([Math]::Max(0, $t.Length - 260))) }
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

# The fence hop is where a fullscreen animation loses its period, and there are only two reasons for it to outlast one: the
# work in front of this frame, or the clock the GPU is on. One submit measured 3.13 ms of GPU work on 2026-12-02, and the
# level trace has been reading lvl=2 mhz=222 on a board whose top level is 872 - at 222 MHz that same frame costs four
# periods, so the level samples say which of the two the owner is watching.
if ($gpuSamples.Count) {
  $levels = (($gpuSamples | ForEach-Object { $_[1] }) | Sort-Object -Unique)
  $low = @($gpuSamples | Where-Object { $_[1] -match 'lvl=[12]\s' })
  $during = @($gpuSamples | Where-Object { $_[2] -eq 1 })
  L ('gpu levels across the churn: ' + $gpuSamples.Count + ' samples, ' + $levels.Count + ' distinct (' + (($levels | Select-Object -First 4) -join ' ;; ') + ')')
  L ('samples taken while a transition was in flight: ' + $(if ($during.Count) { (($during | ForEach-Object { $_[1] }) | Select-Object -First 5) -join ' ;; ' } else { 'none - the polls and the transitions never overlapped' }))
  L ('' + $low.Count + ' of ' + $gpuSamples.Count + ' samples at level 2 or below (222 MHz): ' + $(if ($low.Count * 2 -gt $gpuSamples.Count) { 'the clock, not the queue, is what makes the fence outlast a period' } else { 'the clock was mostly up, so the wait is the queue in front of the frame' }))
}
L ('presentation cadence seen by the client: ' + $(if ($dl.Count) { 'min ' + (($dl | Measure-Object -Minimum).Minimum) + ' median ' + [int](($dl | Sort-Object)[[int]($dl.Count/2)]) + ' max ' + (($dl | Measure-Object -Maximum).Maximum) + ' over ' + $dl.Count + ' beats' } else { 'no beats' }))
if ($GlassOff) { GlassPrefRestore { param($c) Board $c } $glassBefore | ForEach-Object { L $_ } }
if ($FenceMode -ge 0 -and $fenceBefore -match '^[01]$') { L ('fence arm: putting back ' + $fenceBefore + ' (' + (((Board ('sysctl -w machdep.native_gop_fence_deadline=' + $fenceBefore + ' 2>&1')) -join ' ') -replace '\s+', ' ') + ')') }
if ($shotTaken -and (Test-Path $shot)) { L ('bars: ' + ((python tooling\native\overlay-pixels.py $shot 2>&1) -join ' ')) }
# The animation, in the instrument's own words. `fs: transition` is the ask-to-notification span with the frames the panel
# actually got; `fs: profile` is the same window in 100 ms buckets against its own median, which is the machine's refresh
# rather than a datasheet. A bucket at zero is a tenth of a second with nothing on the panel, which is what "choppy" is.
$anim = ((Board ("cat /Users/Shared/" + $Tag + "-fs.txt") 2>&1) -join "`n")
$trans = @(); $profiles = @(); $stallProfiles = 0; $zeroProfiles = 0
foreach ($ln in ($anim -split "`n")) {
  if ($ln -match 'fs: transition (\w+) ([0-9.]+) ms frames (\d+) of (\d+)') { $trans += ('{0} {1} ms {2}/{3} frames' -f $Matches[1], [int]$Matches[2], $Matches[3], $Matches[4]) }
  if ($ln -match 'fs: profile (\w+) 100ms min (-?\d+) med (\d+):(.*)') {
    # Read every group before the next -match: a nested match clobbers $Matches, and a silently empty kind is a
    # log line nobody can attribute to a transition.
    $pkind = $Matches[1]; $pmed = [int]$Matches[3]; $prow = $Matches[4]
    $med = $pmed; $b = @((($prow).Trim() -split '\s+' | Where-Object { $_ -match '^-?\d+$' } | ForEach-Object { [int]$_ }))
    $bad = @($b | Where-Object { $_ -lt [Math]::Ceiling($med * 0.5) }); $zeros = @($b | Where-Object { $_ -le 0 })
    if ($bad.Count) { $stallProfiles++ }; if ($zeros.Count) { $zeroProfiles++ }
    $profiles += ('{0} med {1} stall-buckets {2} of {3}:{4}' -f $pkind, $med, $bad.Count, $b.Count, (($b | ForEach-Object { $_ }) -join ' '))
  }
}
foreach ($pl in $profiles) { L ('profile ' + $pl) }
if ($trans.Count) {
  $ds = @($trans | ForEach-Object { [double](($_ -split ' ')[1]) })
  L ('animation: ' + ($trans -join '; ') + ' (median ' + [int](($ds | Sort-Object)[[int]($ds.Count/2)]) + ' ms)')
  # Say the count and the consequence in one line, and never a sentence that reads like a fault when nothing blanked:
  # "0 with a gap of a whole 100 ms" once passed for a complaint, and the acceptance row keyed off the wording.
  if ($profiles.Count) { L ('animation buckets: ' + $profiles.Count + ' profiles, ' + $stallProfiles + ' with a stall, ' + $zeroProfiles + ' blanked the panel' + $(if ($zeroProfiles -eq 1) { '' } else { 's' })) }
  if ($zeroProfiles -gt 0) { L 'the panel showed nothing for a whole 100 ms during a transition: that is the reported choppiness, measured'; if ($verdict -eq 'PASS') { $verdict = 'FAIL' } }
} else { L 'animation: no fs: transition line, so this round measured no window-fullscreen animation' }
$pageFull = @(((Board ("cat /Users/Shared/" + $Tag + "-fs.txt") 2>&1) -match 'fs: page fullscreen') | ForEach-Object { ($_ -replace '^.*fs: page fullscreen ', '') })
if ($pageFull.Count) { L ('the page took fullscreen itself ' + $pageFull.Count + ' times: ' + (($pageFull | Select-Object -First 6) -join '; ')) }
# The harness is a submitted job in the console user's domain: a leg that ends without removing it leaves launchd relaunching
# the round forever, and every later measurement on this boot then reads a panel that a stray player is still moving.
L ('teardown: ' + (Board ('pkill -f ''[p]iano-fs-loop'' 2>/dev/null; launchctl asuser 501 launchctl remove ' + $fsLabel + ' 2>/dev/null; sleep 2; echo left=$(pgrep -x piano-fs-loop | wc -l)-jobs=$(launchctl asuser 501 launchctl list 2>/dev/null | grep -c piano.fsl)')))
L ('verdict: ' + $verdict + ' (audio stops ' + $stopsSeen + ', starts ' + $startsSeen + '; last mark ' + $marks + ')')
L ('done: ' + $verdict)
Write-Output ('full screen leg ' + $Tag + ': ' + $verdict + ' - log ' + $log)

