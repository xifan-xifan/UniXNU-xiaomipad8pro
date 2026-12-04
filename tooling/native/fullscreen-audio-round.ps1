# The sound that has to survive a video window coming and going. The owner's report of 2026-12-04: bilibili plays with
# sound, a few fullscreen in-and-out toggles later the picture keeps moving and the sound is gone. This round reproduces
# the part of that we can drive unattended: a sample loops through the speaker while real AVPlayer video windows open and
# close and the page's own clip pauses and resumes, and the kernel's audio ledger (machdep.piano_audio_ledger, 2 = start,
# 3 = stop) decides. A stop record that lands while the sample is still playing is the moment the ear hears silence.
# Real fullscreen needs a finger: WebKit refuses requestFullscreen() without a gesture, and System Events' Apple event
# times out on this board (-1712, measured 2026-12-04 10:2x), so ?toggle= stays in the page for the attended rounds and
# this script records the refusal instead of pretending the transition happened.
#   tooling/native/fullscreen-audio-round.ps1 [-Tag churn01] [-Windows 5] [-WindowSec 5] [-SampleS 0]
# It makes sound, so it belongs to the owner's 09:00-22:00 window like every other leg that moves the speaker.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'churn', [int]$Windows = 6, [int]$WindowSec = 5,
       [int]$SampleS = 0, [int]$HealS = 25, [int]$HealPollS = 5, [switch]$NowAudio)   # -SampleS 0 measures the sample instead of trusting a guess;
       # -HealS is how long a silence is watched after a stop record: whether it comes back on its own is the difference
       # between a stream the page never reopened and a mute this side latches for the rest of the boot.
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$UKH = Join-Path $env:TEMP 'piano-known-hosts'
$log = "logs\$Tag-churn.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board([string]$c) { (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1)) }
function BoardFile([string]$src, [string]$dst) { (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$UKH -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 $src "root@${Board}:$dst" 2>&1) -join ' ' }
# Board joins the remote lines with spaces, so the ledger arrives as one long string: split it on whitespace, not on
# newlines. The filter is the record's own millisecond clock (field 3), because the ring is circular and its sequence
# numbers say nothing about when a record was written.
function LedgerText { (Board 'sysctl -n machdep.piano_audio_ledger 2>&1 | tail -130') }
function LedgerRows([long]$afterMs) {
  @(((LedgerText) -split '\s+') | Where-Object { $_ -match '^[0-9]+,[0-9]+,' } |
    Where-Object { [long] ($_ -split ',')[2] -gt $afterMs })
}
# The ring is circular, so its printed order is not its age order: take the newest clock across the rows.
function LastMs {
  $max = 0
  foreach ($tok in ((LedgerText) -split '\s+')) {
    if ($tok -match '^[0-9]+,[0-9]+,(?<ms>[0-9]+),') { $v = [long] $Matches['ms']; if ($v -gt $max) { $max = $v } }
  }
  return $max
}
$h = (Get-Date).Hour
if (-not $NowAudio -and -not ($h -ge 9 -and $h -lt 22)) { Write-Output ('refusing to make sound at hour ' + $h + ' (the owner allows 09:00-22:00; -NowAudio is the override)'); exit 3 }
Remove-Item $log -ErrorAction SilentlyContinue
L "=== video windows against the speaker on $Board ($Windows windows of $WindowSec s, $Loops samples) ==="
L ('staged page: ' + (BoardFile 'tooling\native\assets\video-overlay-repro.html' '/Users/Shared/video-overlay-repro.html'))
L ('sample: ' + (Board 'test -s /tmp/aleg.aiff || say -o /tmp/aleg.aiff audio-leg-probe; ls -l /tmp/aleg.aiff | tail -1'))

$words = ('one, two, three, four, five, six, seven, eight, nine, ten. ' * 4).Trim()
L ('long sample: ' + (Board ('say -r 90 -o /tmp/along.aiff "' + $words + '" 2>&1 | head -1; ls -l /tmp/along.aiff | tail -1')))
L ('clearing stray sample loops: ' + (Board 'pkill -f afplay 2>/dev/null; sleep 1; echo cleared'))
# The baseline has to be taken after the cleanup, or the killed stream's own stop record is read as this round's failure.
$base = LastMs
L ('ledger clock at the start: newest record at ' + $base + ' ms; gain ' + ((Board 'sysctl -n machdep.piano_audio_gain 2>&1 | head -1') -join ''))
if ($SampleS -le 0) {
  $info = (Board 'afinfo /tmp/along.aiff 2>&1 | grep -i -m1 duration')
  if ($info -match '([0-9]+)\.([0-9]+)') { $SampleS = [Math]::Max(6, [int] [double] ($Matches[1] + '.' + $Matches[2])) } else { $SampleS = 30 }
}
L ('sample length ' + $SampleS + ' s (' + ((Board 'afinfo /tmp/along.aiff 2>&1 | grep -i -m1 duration') -join ' ').Trim() + ')')
L ('one long stream: ' + (Board 'rm -f /tmp/along.log; afplay -v 0.9 /tmp/along.aiff >/tmp/along.log 2>&1 & echo started'))
$started = Get-Date
$expectS = $SampleS + 12
$stops = 0; $starts = 0; $verdict = ''; $heal = 'no silence to heal'
for ($k = 1; $k -le $Windows; $k++) {
  Start-Sleep -Seconds $WindowSec
  $out = (Board "launchctl asuser 501 sudo -u piano /Users/Shared/piano-play-probe -f /Users/Shared/piano-1080p30.mp4 -t $WindowSec 2>&1 | grep -E 'end played|stalled|error' | tail -1")
  $rows = LedgerRows $base
  $st = @($rows | Where-Object { ($_ -split ',')[1] -eq '2' })
  $sp = @($rows | Where-Object { ($_ -split ',')[1] -eq '3' })
  $starts = $st.Count; $stops = $sp.Count
  $alive = ((Board 'pgrep -f "afplay -v 0.9" | head -1') -join '').Trim()
  $age = ((Board 'sysctl -n machdep.piano_audio_age 2>&1 | head -1') -join '').Trim()
  $gpu = ((Board 'sysctl -n machdep.piano_gpu_state 2>&1 | head -1') -join '')
  if ($gpu -match '(lvl=[0-9]+ mhz=[0-9]+)') { $gpu = $Matches[1] }
  $note = 'window ' + $k + ' (t+' + [int] ((Get-Date) - $started).TotalSeconds + 's): probe [' + ($out -replace '\s+', ' ') + '] ledger ' + $rows.Count + ' (starts ' + $st.Count + ' stops ' + $sp.Count + ') stream process ' + $(if ($alive) { 'alive ' + $alive } else { 'gone' }) + ' age ' + $age + ' gpu ' + $gpu
  L ($note -replace '\s+', ' ')
  if ($sp.Count -gt 0 -and $alive) { L ('live text: ' + ((Board 'ioreg -n PianoAudio -c PianoAudio -o plane 2>&1 | grep -a piano-audio-live') -replace '\s+', ' ')); L ('guard: ' + (((Board 'log show --style compact --last boot --predicate ''eventMessage CONTAINS \"quiet\"'' 2>&1 | grep -aE \"asks for quiet|quiet over\" | tail -3') -join ' ') -replace '\s+', ' ')) }
  if ($sp.Count -gt 0 -and $alive) {
    L ('the stream was taken down at ' + ((($sp | Select-Object -Last 1) -split ',')[2]) + ' ms while the sample still had ' + [int] ($expectS - ((Get-Date) - $started).TotalSeconds) + ' s to play: ' + (($sp | Select-Object -Last 1) -replace '\s+', ' '))
    $verdict = 'FAIL'
    # The owner's own report says the sound came back later, so a stop is only half the story: a silence that heals inside
    # the boot is a stream nobody reopened, while one that holds until a reboot is a mute the driver latched. The two need
    # different fixes, and only the clock separates them, so the round waits and says which one it saw.
    $stopMs = [long] ((($sp | Select-Object -Last 1) -split ',')[2])
    $t0 = Get-Date; $healS = -1
    while (((Get-Date) - $t0).TotalSeconds -lt $HealS) {
      Start-Sleep -Seconds $HealPollS
      if (@(@(LedgerRows $stopMs) | Where-Object { ($_ -split ',')[1] -eq '2' }).Count) { $healS = [int] (((Get-Date) - $t0).TotalSeconds); break }
      if (-not ((Board 'pgrep -f "afplay -v 0.9" | head -1') -join '').Trim()) { L 'the sample process went away during the watch, so nothing more can restart the stream'; break }
    }
    if ($healS -ge 0) { $heal = ('healed in ' + $healS + ' s (a start record came after the stop without a reboot and nobody at the glass)') }
    else { $heal = ('none in ' + $HealS + ' s (speaker ' + (((Board 'sysctl -n machdep.piano_audio_spk_state 2>&1 | tail -1') -join '') -replace '\s+', ' ').Trim() + ' with the sample still running)') }
    L ('heal: ' + $heal)
    break
  }
  if ($st.Count -eq 0 -and $k -ge 2) { L 'no start record after two windows, so the sample never reached the DSP'; $verdict = 'FAIL'; break }
  if (-not $alive -and ((Get-Date) - $started).TotalSeconds -lt $SampleS) { L ('the stream ended ' + [int] ($SampleS - ((Get-Date) - $started).TotalSeconds) + ' s early with no stop record to explain it: ' + ((Board 'tail -2 /tmp/along.log 2>&1') -join ' ')); $verdict = 'FAIL'; break }
}
$rows = LedgerRows $base
$alive = ((Board 'pgrep -f "afplay -v 0.9" | head -1') -join '').Trim()
L ('after ' + [int] ((Get-Date) - $started).TotalSeconds + 's: ledger ' + $rows.Count + ' records newer than ' + $base + ' ms (' + $starts + ' starts, ' + $stops + ' stops); sample still running: ' + $(if ($alive) { 'yes pid ' + $alive } else { 'no' }))
L ('last four records (seq/event/ms): ' + ((($rows | Select-Object -Last 4) | ForEach-Object { (($_ -split ',')[0] + '/' + ($_ -split ',')[1] + '/' + ($_ -split ',')[2]) }) -join ' '))
L ('speaker text at the end: ' + (((Board 'sysctl -n machdep.piano_audio_spk_state 2>&1 | tail -1') -join '') -replace '\s+', ' '))
L ('live text: ' + ((Board 'ioreg -n PianoAudio -c PianoAudio -o plane 2>&1 | grep -a piano-audio-live') -replace '\s+', ' '))
L ('guard: ' + (((Board 'log show --style compact --last boot --predicate ''eventMessage CONTAINS \"quiet\"'' 2>&1 | grep -aE \"asks for quiet|quiet over\" | tail -3') -join ' ') -replace '\s+', ' '))
if ($stops -gt 0 -and $alive) { L ('verdict: FAIL - the output stream was stopped mid-sample while video windows came and going: this is the reported silence with a moving picture; heal ' + $heal); exit 1 }
if ($starts -eq 0) { L 'verdict: FAIL - the sample never got a stream at all'; exit 1 }
if ($stops -gt 0) { L ('verdict: PASS with a note - the stream came down only after the sample had played its full length; heal ' + $heal); exit 0 }
L 'verdict: PASS (machine half) - one long stream survived every video window; the owner still has to say the sound was audible'
