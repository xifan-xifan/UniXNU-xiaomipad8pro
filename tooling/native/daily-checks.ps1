# The daily instruments, in one unattended pass on the installed set (the by-hand version is in
# docs/results-2026-11-29-the-battery-appears-and-the-daily-instruments-run.md). Read-only except one screenshot in /Users/Shared.
# Audio is the one leg that makes noise: it runs only with -Audio, and only between 09:00 and 22:00, the window the owner asked for.
#   tooling/native/daily-checks.ps1 -Tag ul36 [-Audio] [-Board 192.168.31.98]
# -Audio picks the two legs that make sound; the owner's quiet hours still hold them. -NowAudio is the owner saying out loud
# that sound is fine right now, and it is the only way to run them outside 09:00-22:00.
param([string]$Board = '192.168.31.98', [int]$SshPort = 2222, [string]$Tag = 'daily', [switch]$Audio, [switch]$NowAudio,
      [switch]$Fullscreen, [switch]$Pulse, [switch]$Ramp, [switch]$Controls, [switch]$FlipAB, [switch]$FlipRate, [switch]$GlassAB, [switch]$Backdrop, [switch]$Mse, [switch]$FenceAB, [switch]$NoBand, [int]$CadenceReps = 3, [int]$CadenceSeconds = 60, [int]$Toggles = 6)
$ErrorActionPreference = 'Continue'
Set-Location (Join-Path $PSScriptRoot '..\..')
$KEY = 'retained\backups\usb-dev-key\dev2'
$log = "logs\$Tag-daily.log"
function L([string]$m) { $line = (Get-Date -Format 'HH:mm:ss') + ' | ' + $m; Add-Content -Path $log -Value $line; $line }
function Str($b) { ($b | ForEach-Object { "$_" }) -join ' ' }
function Board([string]$c) {
  (Str (& ssh -n -p $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=15 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 "root@$Board" $c 2>&1))
}
. (Join-Path $PSScriptRoot 'board-follow.ps1')
$live = Resolve-LiveBoard $Board $SshPort
if ($live -ne $Board) { L ('board: now at ' + $live + ' (the leg was handed ' + $Board + ')') }
$Board = $live
L "=== daily checks on $Board ==="

# 1. The panel awake and the bytes the DPU is scanning: a shot of a dark panel is the same ~90 kB black boot frame every time,
# and gop-shot refuses a frame while the scanout is still changing, so it gets several tries; a refused attempt leaves its own
# output behind, so every try clears it first (logs/ul47rb-daily.log: "cannot write output: File exists")
L ('shot: ' + (Board 'cd /Users/Shared && caffeinate -u -t 25 >/dev/null 2>&1; for i in 1 2 3 4 5 6; do rm -f q.png; /usr/local/bin/gop-shot /Users/Shared/q.png >/tmp/shot.log 2>&1 && break; sleep 2; done; tail -1 /tmp/shot.log; ls -l /Users/Shared/q.png 2>&1'))
# A desktop whose scan-out has fallen back to the boot framebuffer reads as a black screen with one cursor in it, and only
# the header says so: grade it instead of eyeballing a PNG. source=boot means the DPU is scanning the boot FB while a
# desktop is up (docs/results-2026-12-12-the-boot-framebuffer-of-a-running-desktop-is-black-with-one-cursor-in-it.md), which
# ul247-nobase retired by refusing to compose a frame from no layer 0. Flicker cannot be graded here at all: gop-shot returns a
# still however much is moving, so a flickering panel stills identically (docs/...-the-panel-shows-exactly-what-windowserver-composed-...).
$shotLine = (Board 'cd /Users/Shared && for i in 1 2 3 4 5 6; do rm -f g.png; /usr/local/bin/gop-shot /Users/Shared/g.png >/tmp/g.log 2>&1 && break; sleep 2; done; tail -1 /tmp/g.log')
if ($shotLine -match 'source=boot') { L 'scan-out source: FAIL - the DPU is scanning the boot framebuffer with a desktop up' }
elseif ($shotLine -match 'allzero=1') { L 'scan-out source: FAIL - the scan-out came back all zero, the panel is dark' }
elseif ($shotLine -match 'source=(flip|torn)') { L ('scan-out source: PASS - ' + ($shotLine -replace '\s+', ' ')) }
else { L ('scan-out source: FAIL - gop-shot answered nothing usable: [' + $shotLine + ']') }
# The stay-lit verdict: loginwindow's lock window asks for display sleep thirty seconds after a wake on its own, so this shot
# deliberately waits past that and takes no caffeinate. source=boot with a ~90 kB file is the dark panel, not a frame. What keeps
# the panel lit is the session's PreventUserIdleDisplaySleep assertion (unit piano-display-hold), so its holder is named here too.
L ('display hold held by: ' + (Board 'pmset -g assertions | grep -A1 PreventUserIdleDisplaySleep | head -3'))
$idle = Board 'cd /Users/Shared && sleep 45; for i in 1 2 3 4 5 6; do rm -f idle.png; /usr/local/bin/gop-shot /Users/Shared/idle.png >/tmp/idle.log 2>&1 && break; sleep 2; done; tail -1 /tmp/idle.log; ls -l /Users/Shared/idle.png 2>&1; echo SIZE=$(stat -f%z /Users/Shared/idle.png 2>/dev/null || echo 0)'
L ('shot after 45 s idle: ' + $idle)
if ($idle -match 'source=boot') { L 'panel lit after idle: FAIL - loginwindow slept the panel again: the Aqua session hold (com.unixnu.piano-display-hold) is missing, not loaded in gui/501, or did not survive this boot (docs/results-2026-12-01-the-lock-window-slept-the-panel-thirty-seconds-after-every-wake.md)' }

# 1b. Whether there is a session behind that panel. A locked screen presents the same lit 120 Hz scanout and refuses gop-shot the
# same way, and it burns two cores decoding the lock screen's aerial wallpaper (VTDecoderXPCService responsible to
# WallpaperAerialsExtension), so the size of the idle frame is what tells the states apart: the locked clock shot 141,528 B where
# the desktop shot 6,905,432 B (docs/results-2026-12-01-the-boot-came-back-locked-and-the-lock-screen-decoded-its-wallpaper.md).
# The alternation is two -e arguments, not "a|b": PowerShell strips the double quotes on its way to ssh.exe and the remote
# shell then runs askForPassword as a command (logs/ul55-daily.log 19:18:52: "sh: askForPassword: command not found").
$session = Board 'plutil -p /Library/Preferences/com.apple.loginwindow.plist 2>/dev/null | grep -i -e autoLoginUser -e askForPassword; pmset -g custom | grep -m2 displaysleep; pgrep -x Finder | head -1'
L ('session: ' + (($session -split "`r?`n" | Where-Object { $_ -ne '' }) -join ' / '))
if ($session -match 'autoLoginUserScreenLocked.*=>.*true') { L 'session: FAIL - auto-login comes back locked: the boot has no unlocked Aqua session (defaults write /Library/Preferences/com.apple.loginwindow autoLoginUserScreenLocked -bool false, then restart loginwindow)' }
if ($idle -match 'SIZE=([0-9]+)') {
  $frame = [int64]$Matches[1]
  L ('idle frame bytes: ' + $frame)
  if ($frame -lt 1000000) { L 'idle frame: too small for a desktop - a clock over a plain field is the lock screen, and a dark panel reads the same from here; check the session line above' }
}

# 2. The refresh the driver measured, and the refresh the INTF frame counters measure against the snapshot's own monotonic stamp.
L ('refresh-hz: ' + (Board 'ioreg -l -c NativeGopDisplay | grep refresh-hz'))
$s1 = Board 'sysctl -n machdep.piano_dpu_snapshot'
Start-Sleep -Seconds 9
$s2 = Board 'sysctl -n machdep.piano_dpu_snapshot'
$t1 = [regex]::Match($s1, 'at ([0-9]+) us').Groups[1].Value
$t2 = [regex]::Match($s2, 'at ([0-9]+) us').Groups[1].Value
foreach ($intf in 'intf1', 'intf2') {
  $a = [int64][regex]::Match($s1, $intf + '[^\n]*counters en [0-9a-f]+ frame ([0-9]+)').Groups[1].Value
  $b = [int64][regex]::Match($s2, $intf + '[^\n]*counters en [0-9a-f]+ frame ([0-9]+)').Groups[1].Value
  if ($a -and $b -and $t1 -and $t2) {
    $us = [int64]$t2 - [int64]$t1
    if ($us -gt 0) { L ("$intf frames $a -> $b over " + [math]::Round($us / 1e6, 3) + ' s = ' + [math]::Round((($b - $a) * 1e6) / $us, 2) + ' Hz (board clock)') }
    else { L "$intf both snapshots carry the same stamp: the snapshot is cached, not live" }
  } else { L "$intf frame counter not found in the snapshot" }
}

# 3. Night Shift: the callbacks macOS made, the PCC it last asked for, and what the two DSPP halves hold.
$ns = Board 'ioreg -l -c PianoDpu | grep night-shift-' -replace "`r?`n", ' '
L ('night shift calls: ' + $(if ($ns.Trim()) { $ns } else { 'no counters: native-gop-display-night-shift is out of ul37 on purpose - with it on, the desktop presented at 59.94 Hz instead of 118.78 Hz' }))
L 'night shift: a non-zero pair above means the slice is in the install set; the dspp line below says whether macOS asks for anything (en 00000000 = identity = the switch is off in macOS)'
L ('dspp in the snapshot: ' + (([regex]::Matches($s2, 'dspp[01][^\n]*') | ForEach-Object { $_.Value }) -join ' // '))
L 'note: read the dspp line again with Night Shift switched on in macOS before calling the colour path dead'

# 4. Touch: whether the driver is alive at all, then frames decoded and where the bad-frame breakdown lives (its own console
#    line since 9caa0866). piano-touch-stage is published only after step 7 (PianoTouch::serve, package/PianoTouch/PianoTouch.cpp),
#    so a driver that stopped earlier - a collection linked without the pinned panel images stops at step 5 - published nothing and
#    every line below this one stayed quiet. The stage is a gate now, not a note.
$tp = Board 'ioreg -l -w 0 -c PianoTouch'
$stg = [regex]::Match($tp, 'piano-touch-stage\" = (\d+)')
$frm = [regex]::Match($tp, 'piano-touch-frames\" = (\d+)')
if ($tp -notmatch 'IOClass\" = \"PianoTouch\"') { L 'touch: FAIL - no PianoTouch service in the IORegistry: the kext is out of the collection, piano-touch is off the boot line, or its nub never matched' }
elseif (-not $stg.Success) { L 'touch: FAIL - PianoTouch is in the IORegistry but published no piano-touch-stage, so it stopped before step 7 (frames) and the glass is dead: the run console line FAILED at step N names the step, and N=5 means this collection carries no panel firmware (tooling/k27/build-native-piano-touch.sh refuses that build now)' }
else {
  $svn = [long]$stg.Groups[1].Value
  if ($svn -gt 2147483647) { $svn -= 4294967296 }   # published as uint64_t(uint32_t(...)): a stopped step reads back as its 32-bit two's complement
  L ('touch stage: ' + $svn + ' (7 = frames; negative = stopped at step ' + (-$svn) + '; 1 survey, 2 smmu, 3 bus, 4 identify, 5 firmware, 6 start, 7 frames)')
  if ($svn -lt 7) { L ('touch: FAIL - the driver stopped at stage ' + $svn + ' instead of 7, so no finger is read' ) }
  elseif (-not $frm.Success) { L 'touch: FAIL - stage 7 but no piano-touch-frames property: the frame thread never published' }
}
L ('touch frames decoded: ' + (Board 'ioreg -l -c PianoTouch | grep piano-touch-frames | head -1'))
L 'bad-frame breakdown: the run console line "frames bad detail:" (reread N (M taken back), bad on edge/level/blind, first-diff front/middle/tail/no-whole)'
# 4b. Which way the glass maps to the picture. The boot argument is only what the driver was told; the probe file is what a
#     finger measured. The reversed Y survived three install sets because nothing compared the two.
$flip = Board "ioreg -l -w 0 | grep -o -e 'piano-touch-flip=[0-9a-z]*' -e 'piano-dpu-flip=[0-9]*' -e 'piano-touch-inject=[0-9a-z]*' -e 'piano-touch-mode=[0-9]*'"
L ('touch flip configured: ' + ($flip -replace '[ ]+', ' '))
# 4b2. Liveness: does a frame from the glass move the pointer? The stage says the driver reached the glass and the axis probes
#      judge which way it maps, and both stayed green while the owner's finger did nothing at all, because neither one asks whether
#      a report from the panel reaches WindowServer. This leg asks: it counts the frames the driver read over a short window and
#      watches the pointer in the same window (tooling/native/piano-pointer.c). Rest is about 0.65 frames/s and a finger about 79/s
#      (docs/drivers/touch.md rows "Frames at rest" and "Active"), so >5/s is a finger and the pointer either follows it or does not.
$p0 = [regex]::Match((Board 'ioreg -l -w 0 -c PianoTouch | grep piano-touch-frames'), '(\d+)')
$pw = Board '/Users/Shared/piano-pointer watch 8'
$p1 = [regex]::Match((Board 'ioreg -l -w 0 -c PianoTouch | grep piano-touch-frames'), '(\d+)')
$pm = [regex]::Match($pw, 'watched (\d+) samples in (\d+) s: (\d+) position changes')
if ($pw -match 'not found|No such file') { L 'touch pointer liveness: FAIL - /Users/Shared/piano-pointer is not on the board: copy out/native-tools/piano-pointer there (tooling/native/piano-pointer.c, built on the Mac)' }
elseif (-not $p0.Success -or -not $p1.Success) { L 'touch pointer liveness: FAIL - piano-touch-frames did not read, so no frame count to compare with' }
elseif (-not $pm.Success) { L ('touch pointer liveness: FAIL - the pointer watcher said nothing: ' + ($pw -replace '[\r\n]+', ' ')) }
else {
  $prate = ([long]$p1.Groups[1].Value - [long]$p0.Groups[1].Value) / 8.0
  $pmoves = [int]$pm.Groups[3].Value
  $tmode = if ($flip -match 'piano-touch-mode=([0-9]+)') { [int]$Matches[1] } else { 2 }
  if ($tmode -eq 1) {
    # With the controller in active scanning (piano-touch-mode=1, what the install set has run since ul66) the rest rate is about
    # 20 frames/s, not mode 2's 0.65/s, so "more than 5 frames a second and the pointer did not move" no longer means what this leg
    # was written for: it would FAIL every unattended run with a perfectly good glass. The plane and the newest finger verdict grade
    # it below (4b3); this leg reports what it cannot decide on its own.
    L ('touch pointer liveness: NOTE - piano-touch-mode=1 scans about 20 frames/s at rest, so ' + $prate.ToString('0.0') + ' frames/s and ' + $pmoves + ' pointer moves cannot grade themselves; 4b3 reads the plane and the finger verdict')
  }
  elseif ($prate -gt 5 -and $pmoves -eq 0) { L ('touch pointer liveness: FAIL - ' + $prate.ToString('0.0') + ' frames/s from the glass and the pointer did not move once: the reports stop between PianoTouch and WindowServer') }
  elseif ($prate -gt 5) { L ('touch pointer liveness: PASS - ' + $prate.ToString('0.0') + ' frames/s from the glass and ' + $pmoves + ' pointer moves in the same window') }
  elseif ($pmoves -gt 0) { L ('touch pointer liveness: NOTE - the pointer moved ' + $pmoves + ' times while the glass stayed at rest (' + $prate.ToString('0.0') + ' frames/s), so something other than the panel drove it') }
  else { L ('touch pointer liveness: FAIL - nothing measured it: ' + $prate.ToString('0.0') + ' frames/s is the rest rate and the pointer did not move, so no finger crossed the glass during the window; run tooling/native/touch-passive-watch.ps1 for a verdict nobody has to schedule') }
}
# 4b3. The glass in two numbers that do not need a scheduled finger: the controller's own plane (piano-touch-raw=S) and the age of
#      the newest verdict a finger actually gave. A driver can sit at stage 7 for hours over a dead glass, which is exactly the ul68
#      round: frames decoding, checksums clean, injection moving the pointer, and 17,477 frames in which no finger ever appeared.
#      Idle plane is about +-14 counts on this unit, a fingertip about a thousand.
$cons = Get-ChildItem logs\usb-console -Filter '*.log' -Recurse -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if ($cons) {
  $env1 = (& pwsh -NoProfile -File tooling\native\touch-raw-envelope.ps1 -Log $cons.FullName 2>&1 | Select-Object -Last 1)
  L ('glass plane (' + $cons.Name + '): ' + ($env1 -join ' '))
  if ($env1 -join ' ' -match 'MOVED') { L 'glass since that log began: a finger moved the plane' }
} else { L 'glass plane: FAIL - no console log under logs/usb-console to grade (tooling/native/capture-com.ps1 -Resident writes logs/usb-console/resident)' }
$v = Get-ChildItem logs -Filter 'touch-axis-*.json' -ErrorAction SilentlyContinue | Where-Object { (Get-Content $_.FullName -Raw) -match '"state":"normal"' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if ($v) { $hrs = [math]::Round(((Get-Date) - $v.LastWriteTime).TotalHours, 1); L ('finger verdict: ' + $v.Name + ' at ' + $v.LastWriteTime.ToString('MM-dd HH:mm') + ' (' + $hrs + ' h old)') }
else { L 'finger verdict: FAIL - no touch-axis-*.json here says state normal, so no finger has been graded on this machine (touch-axis-probe.ps1, or the owner''s hand written up as method owner-hand)' }
# 4c. Each axis graded on its own, against the knobs this boot actually runs. The row used to read one file written by
#     whichever probe ran last, so a left/right pass could cover a reversed up/down, and a verdict taken before the
#     axis knob moved kept passing a boot that had moved it. Both axes need their own measurement, taken under this
#     boot's piano-touch-flip and piano-dpu-flip; an unmeasured or mismatched axis is a FAIL, not a note.
$liveFlip = if ($flip -match 'piano-touch-flip=([0-9a-z]+)') { $Matches[1] } else { 'absent' }
$liveDpi = if ($flip -match 'piano-dpu-flip=([0-9]+)') { $Matches[1] } else { 'absent' }
$liveInj = if ($flip -match 'piano-touch-inject=([0-9a-z]+)') { $Matches[1] } else { 'off' }
# The same knobs have produced a reversed Y on one boot and a right one on the next, so a verdict only counts on the boot
# it was taken on. That is the difference between 'measured good under 2' and 'this boot moves the pointer the wrong way'.
$liveBoot = 0
$bt = Board 'sysctl -n kern.boottime'
if ($bt -match 'sec = (\d+)') { $liveBoot = [long]$Matches[1] }
L ('touch boot: ' + $liveBoot + ' - an axis verdict counts only if it was taken on this boot')
foreach ($ax in 'ud', 'lr') {
  $edge = if ($ax -eq 'ud') { 'top edge first, then the bottom edge' } else { 'left edge first, then the right edge' }
  $again = 'tooling/native/touch-axis-probe.ps1 -Judge -Axis ' + $ax + ' -Tag ' + $Tag + ' with ' + $edge
  $axf = Join-Path (Get-Location) ('logs\touch-axis-' + $ax + '-live.json')
  if (-not (Test-Path $axf)) { L ('touch axis ' + $ax + ': FAIL - never measured on this machine; run ' + $again) ; continue }
  $j = $null; try { $j = Get-Content $axf -Raw | ConvertFrom-Json } catch { }
  if (-not $j) { L ('touch axis ' + $ax + ': FAIL - ' + $axf + ' is unreadable, so nothing measured the glass'); continue }
  $age = [int](((Get-Date) - [datetime]$j.at).TotalHours)
  $mflip = $(if ($j.flip) { [string]$j.flip } else { 'unrecorded' })
  $mdpi = $(if ($j.dpu_flip) { [string]$j.dpu_flip } else { 'unrecorded' })
  $minj = $(if ($j.inject) { [string]$j.inject } else { 'off' })
  L ('touch axis ' + $ax + ' measured: ' + $j.state + ' via ' + $(if ($j.method) { [string]$j.method } else { 'cursor-report' }) + ' (' + $j.why + ') at ' + $j.at + ', ' + $age + ' h ago, tag ' + $j.tag + ', under flip ' + $mflip + ' dpu ' + $mdpi + ', stage ' + $j.stage + ', inject ' + $j.inject)
  if ($liveInj -ne 'off' -and $liveInj -ne '0') { L ('touch axis ' + $ax + ': FAIL - this boot runs piano-touch-inject=' + $liveInj + ', so scripted frames are driving the pointer and nothing it does measures the glass; the TEST-ONLY injection voids the verdict') } elseif ($j.state -eq 'reversed') { L ('touch axis ' + $ax + ': FAIL - the glass and the picture disagree, and no acceptance leg counts while they do') }
  elseif ($j.state -ne 'normal') { L ('touch axis ' + $ax + ': FAIL - ' + $j.state + ' (' + $j.why + '): an unmeasured axis is not a pass; run ' + $again) }
  elseif (-not $j.boot) { L ('touch axis ' + $ax + ': FAIL - the verdict predates the boot field, so nothing ties it to a boot; rerun ' + $again) }
  elseif ([long]$j.boot -ne $liveBoot) { L ('touch axis ' + $ax + ': FAIL - measured on boot ' + $j.boot + ' while this boot is ' + $liveBoot + '; the same knobs have reversed between boots, so rerun ' + $again) }
  elseif ($mflip -eq 'unrecorded') { L ('touch axis ' + $ax + ': FAIL - measured before the probe saved the boot arguments it was taken under, so it says nothing about a boot that can move the knob; run ' + $again) }
  elseif ($mflip -ne $liveFlip) { L ('touch axis ' + $ax + ': FAIL - measured under piano-touch-flip=' + $mflip + ' while this boot runs ' + $liveFlip + ', so the finger never saw this configuration; run ' + $again) }
  elseif ($mdpi -ne 'unrecorded' -and $mdpi -ne $liveDpi) { L ('touch axis ' + $ax + ': FAIL - measured under piano-dpu-flip=' + $mdpi + ' while this boot runs ' + $liveDpi + '; run ' + $again) }
  elseif ($minj -ne 'off' -and $minj -ne '0') { L ('touch axis ' + $ax + ': FAIL - the verdict was recorded while this board ran piano-touch-inject=' + $minj + ', so scripted frames moved the pointer and no finger was read; run ' + $again) }
  else { L ('touch axis ' + $ax + ': PASS - taps ' + ($j.taps -join '/') + ' under ' + $mflip + ' ' + $mdpi + ', the same knobs this boot runs, ' + $age + ' h ago') }
}

# 4d. The cover's own pointer: how far apart the touchpad reports land. The complaint is a pointer that feels laggy with the
#     cover attached, and the driver answers it in one line (machdep.piano_keyboard_pointer, docs/drivers/keyboard.md): the
#     reports it took from the MCU, the ones it handed to macOS, and the min/median/max gap of the last 64. The bands are the
#     diagnosis: 8-16 ms means reports arrive at mouse rate and what lags is past the driver; 60-200 ms is this link; a median
#     near the 500 ms interrupt ceiling means something still gates the poll, which is the hall reading (b6e2978b lets a closed
#     hall slow the poll only where that reading gates input, so a folio folded behind the pad costs no pointer cadence) or the
#     power gate. Zero reports is not a verdict: nobody touched the pad while this run looked.
$kbi = Board 'ioreg -l -w 0 -c PianoKeyboard'
$kb = Board 'sysctl -n machdep.piano_keyboard_pointer 2>&1'
if ($kbi -notmatch 'IOClass" = "PianoKeyboard"') { L 'cover pointer: FAIL - no PianoKeyboard service in the IORegistry, so the cover has no driver and its pad cannot move the pointer at all' }
elseif ($kb -match 'No such file') { L 'cover pointer: FAIL - machdep.piano_keyboard_pointer is absent, so this kernel predates the cadence counter and the reported lag cannot be graded on the board' }
else {
  $hp = [regex]::Match($kbi, 'piano-keyboard-hall-poll" = ([0-9]+)')
  $sp = [regex]::Match($kbi, 'piano-keyboard-slow-poll" = ([0-9]+)')
  L ('cover pointer: ' + $kb)
  L ('cover poll knobs: ' + $(if ($hp.Success) { 'hall-poll=' + $hp.Groups[1].Value } else { 'hall-poll=absent' }) + ' ' + $(if ($sp.Success) { 'slow-poll=' + $sp.Groups[1].Value + ' ms' } else { 'slow-poll=200 ms (default)' }))
  if ($kb -match 'reports=0') { L 'cover pointer: NOTE - nothing crossed the pad during the window, so this measures nothing: run tooling/native/pointer-lag-probe.ps1 while the owner swipes the pad for 20 s and take the verdict from that' }
  elseif ($kb -match 'med=([0-9]+)') {
    $med = [int]$Matches[1]
    if ($med -le 16) { L ('cover pointer: PASS - ' + $med + ' ms median is the mouse rate, so the reports are not what lags') }
    elseif ($med -le 200) { L ('cover pointer: FAIL - ' + $med + ' ms median: the reports reach macOS slower than a hand moves, which is the lag the owner feels') }
    else { L ('cover pointer: FAIL - ' + $med + ' ms median is the interrupt ceiling, so the poll is still being gated (see the poll knobs above)') }
  }
}

# 5. The rest of the daily picture.
L ('gpu: ' + (Board 'sysctl -n machdep.piano_gpu_state machdep.piano_gpu_busy 2>&1'))
L ('data: ' + (Board 'sysctl -n machdep.piano_data_io 2>&1 | head -2'))
L ('display path flags: ' + (Board 'sysctl -n machdep.piano_dpu_clean_threads machdep.native_gop_flip_lossless 2>&1'))
L ('battery: ' + (Board 'pmset -g batt | head -2'))
# A shutdown that needed launchd's 60 s leaves a stall report behind, and the reset that follows a stall is the one that can
# park the next boot in ABL fastboot, where only a host opens the door. The report belongs to the boot before this one, so
# the row says how long ago it was: fresh means the restart you just came from was not clean.
$stall = Board 'd=/Library/Logs/DiagnosticReports; n=$(ls $d 2>/dev/null | grep -c shutdownStall); f=$(ls -t $d/*shutdownStall 2>/dev/null | head -1); if [ -n "$f" ]; then echo "$n reports, newest $(basename $f) is $(( ( $(date +%s) - $(stat -f%m "$f") ) / 60 )) min old"; else echo "0 reports"; fi'
L ('shutdown stalls: ' + $stall)
if ($stall -match 'is (\d+) min old') { if ([int]$Matches[1] -lt 180) { L 'shutdown stalls: FAIL - the restart before this boot did not finish inside launchd''s 60 s; tooling/native/shutdown-tail.sh names the state it stuck in, and the reboot forms that stall are in the 2026-12-04 result file' } }
L ('boot guard: ' + ((Board 'sysctl -n machdep.piano_boot_guard machdep.piano_bootflag') -join ' '))

# 5b. The two playback legs read one clip through one probe, and both files live on Data: a store that was started over has
# neither, and the leg printed an empty line instead of saying so (logs/ul54-daily.log 18:34:58: "decode:" with nothing after it).
# out/native-tools is where the Windows side keeps them; their digests are the 2026-12-01 row of artifacts/ARTIFACTS.md.
$vid = Board 'test -x /Users/Shared/piano-play-probe && test -f /Users/Shared/piano-1080p30.mp4 && echo VIDEO_PRESENT || echo VIDEO_ABSENT'
if ($vid -notmatch 'VIDEO_PRESENT') {
  foreach ($f in 'piano-play-probe', 'piano-1080p30.mp4') {
    if (-not (Test-Path ('out\native-tools\' + $f))) { L ('playback inputs: out\native-tools\' + $f + ' is not on this host (build it on the Mac: tooling/native/piano-play-probe.m, tooling/native/piano-play-check/piano-make-clip.m)') }
    else {
      (Str (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR -o ConnectTimeout=15 ('out\native-tools\' + $f) ("root@" + $Board + ":/Users/Shared/" + $f) 2>&1)) | Out-Null
    }
  }
  $vid = Board 'chmod 755 /Users/Shared/piano-play-probe 2>/dev/null; md5 -q /Users/Shared/piano-play-probe /Users/Shared/piano-1080p30.mp4 2>&1; test -x /Users/Shared/piano-play-probe && test -f /Users/Shared/piano-1080p30.mp4 && echo VIDEO_PRESENT || echo VIDEO_ABSENT'
  L ('playback inputs staged: ' + (($vid -split "`r?`n" | Where-Object { $_ -ne '' }) -join ' / '))
}

# 6. The single frame the video toolchain has to produce on demand: decoded to BGRA in an IOSurface, identified by its content hash.
$decode = Board "/Users/Shared/piano-play-probe -A -f /Users/Shared/piano-1080p30.mp4 2>&1 | grep -E 'track |frame0 pts'"
L ('decode: ' + ($decode -join ' '))
if (-not ($decode -join ' ').Trim()) { L 'decode: nothing from the probe - the two inputs above are what it reads, and a probe that is there but refused says so on the line above' }
# The join on piano is ours, not Apple s: airportd stays disabled (tooling/native/piano-wifi-airportd.ps1) because its
# power handover cancels the ladder, so this names the owner, the association, the gateway and one real request.
$wf = Board "ifconfig en0 | grep -E 'inet |status'; route -n get default 2>&1 | grep -m1 gateway; curl -s -o /dev/null -w 'https=%{http_code}' --max-time 12 https://www.apple.com/library/test/success.html; echo; launchctl print-disabled system 2>/dev/null | grep airportd | grep -c -e disabled -e true"
L ('wi-fi: ' + $wf)
if ($wf -notmatch 'status: active') { L 'wi-fi: FAIL - en0 is not associated: the ladder runs once at level 7, so grade it after a reboot with tooling/native/piano-wifi-airportd.ps1 -Mode check' }
if ($wf -match 'status: active' -and $wf -notmatch 'https=200') { L 'wi-fi: associated but no https answer in 12 s - ask the gateway, not the driver' }

# 7. The leg that makes sound.
if ($Audio) {
  $h = (Get-Date).Hour
  if ($NowAudio -or ($h -ge 9 -and $h -lt 22)) {
    if ($NowAudio -and -not ($h -ge 9 -and $h -lt 22)) { L ('audio: the owner asked for sound at hour ' + $h + ' (-NowAudio), quiet hours waived') }
    # The loudspeaker only says speaker running while samples are actually arriving, so this leg starts a
    # looped sample and reads the state in the middle of it. Published OIDs: spk_state (carries the reason
    # it is down), gain, timing, ledger; there is no machdep.piano_audio_state.
    L ('audio loop: ' + (Board 'rm -f /tmp/aleg.aiff /tmp/aleg.log; say -o /tmp/aleg.aiff audio-leg-probe 2>&1 | head -1; (for i in 1 2 3 4 5 6 7 8; do afplay -v 0.9 /tmp/aleg.aiff; done) >/tmp/aleg.log 2>&1 & echo started'))
    L ('audio spk mid-play: ' + (Board 'sysctl -n machdep.piano_audio_spk_state machdep.piano_audio_gain 2>&1 | head -3'))
    L ('audio ledger mid-play: ' + (Board 'sysctl -n machdep.piano_audio_ledger 2>&1 | head -2'))
    Start-Sleep -Seconds 26
    L ('audio after loop: ' + (Board 'sysctl -n machdep.piano_audio_spk_state 2>&1 | head -2; sysctl -n machdep.piano_audio_ledger 2>&1 | head -2; tail -2 /tmp/aleg.log 2>&1'))
  }
  else { L "audio: SKIPPED outside 09:00-22:00 (hour $h); -NowAudio is the owner's override" }
} else { L 'audio: not asked for (-Audio)' }
# 7c. The sound that has to survive a video window. The owner's report on 2026-12-04: after a few bilibili fullscreen toggles
# the audio stops while the picture keeps moving. The kernel's ledger (machdep.piano_audio_ledger) is the instrument: event 2 is
# a start, event 3 a stop, and a stop that lands while a producer is still playing is exactly the moment the ear hears silence.
# The records in between are AlRefill, which only fires when a returned period came up short, so the distance between two of them
# is not a heartbeat and must not be graded as one. The fullscreen part has its own round,
# tooling/native/fullscreen-audio-round.ps1; this leg keeps the cheaper sample-plus-video-window pair.
if ($Audio) {
  $h3 = (Get-Date).Hour
  if ($NowAudio -or ($h3 -ge 9 -and $h3 -lt 22)) {
    $seq0 = 0
    $first = (((Board 'sysctl -n machdep.piano_audio_ledger 2>&1 | tail -1') -split '\s+') | Where-Object { $_ -match '^[0-9]+,[0-9]+,' } | Select-Object -Last 1)
    if ($first -match '^(?<n>[0-9]+),') { $seq0 = [int] $Matches['n'] }
    L ('churn: ledger last record before the run is ' + ($first -replace '\s+', ' '))
    L ('churn: ' + (Board 'test -s /tmp/aleg.aiff || say -o /tmp/aleg.aiff audio-leg-probe; rm -f /tmp/achurn.log; (for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14; do afplay -v 0.9 /tmp/aleg.aiff; done) >/tmp/achurn.log 2>&1 & echo started'))
    $began = Get-Date
    L ('churn window: ' + ((Board "launchctl asuser 501 sudo -u piano /Users/Shared/piano-play-probe -f /Users/Shared/piano-1080p30.mp4 -t 25 2>&1 | grep -E 'end played|stalled|error' | tail -2") -join ' '))
    $rows = @(((Board 'sysctl -n machdep.piano_audio_ledger 2>&1 | tail -80') -split '\s+') | Where-Object { $_ -match '^[0-9]+,[0-9]+,' })   # Board joins remote lines with spaces
    $new = @($rows | Where-Object { [int] ($_ -split ',')[0] -gt $seq0 })
    $st = @($new | Where-Object { ($_ -split ',')[1] -eq '2' })
    $sp = @($new | Where-Object { ($_ -split ',')[1] -eq '3' })
    $alive = ((Board 'pgrep -f "afplay -v 0.9" | head -1') -join '').Trim()
    L ('churn: ' + $new.Count + ' ledger records above ' + $seq0 + ' (' + $st.Count + ' starts, ' + $sp.Count + ' stops), sample loop still running: ' + $(if ($alive) { 'yes pid ' + $alive } else { 'no' }) + ' after ' + [int] ((Get-Date) - $began).TotalSeconds + ' s')
    if ($st.Count -eq 0) { L 'churn: FAIL - no start record at all, so neither the sample nor the video window reached the DSP' }
    elseif ($sp.Count -gt 0 -and $alive) { L ('churn: FAIL - the stream was taken down while the sample was still playing: ' + (($sp | Select-Object -First 2) -join ' ; ')) }
    elseif ($sp.Count -gt 0) { L ('churn: PASS with a note - the stream came down after the sample ended, which is the idle timeout, not the reported failure: ' + (($sp | Select-Object -Last 1) -replace '\s+', ' ')) }
    else { L ('churn: PASS - the stream was still running when the video window closed; last record ' + (($new | Select-Object -Last 1) -replace '\s+', ' ')) }
    L ('churn: speaker after the run: ' + ((Board 'sysctl -n machdep.piano_audio_spk_state 2>&1 | tail -1') -join ''))
  } else { L "audio churn: SKIPPED outside 09:00-22:00 (hour $h3), the window plays sound; -NowAudio is the owner's override" }
} else { L 'audio churn: not asked for (-Audio)' }
# 8. Class A (docs/policy.md 4.1): the nine labels this unit deliberately keeps off. The qualification v2 asks for is
# Safari with passd deliberately disabled: passd must be disabled in the GUI domain, the policy that did it must be in
# place, and none of the nine may be generating crash reports.
# The eight daemons live in the system domain (tooling/userland/piano-classa-policy.sh: DOMAIN=system) and only passd is a
# GUI-domain job (tooling/userland/piano-passd-policy.sh: DOMAIN=gui/501), so reading gui/501 for all nine printed 0 while the
# units themselves said PASS. Read each label where its unit puts it, and let the two units grade themselves.
L ('class A disabled (system): ' + ((Board "launchctl print-disabled system | grep -cE 'watchdogd|xprotectd|mobileactivation|PerfPowerServices|cryptexd|passd|AppSSODaemon|fskitd|routined'") -join ' '))
L ('class A listed (system): ' + ((Board "launchctl print-disabled system | grep -oE 'watchdogd|mobileactivationd|PerfPowerServices|cryptexd|passd|AppSSODaemon|fskitd|routined' | sort | tr '\n' ' '") -join ' '))
L ('class A passd (gui/501): ' + ((Board "launchctl asuser 501 launchctl print-disabled gui/501 | grep -E 'com[.]apple[.]passd'") -join ' '))
L ('class A verdict: ' + ((Board "cd /; /usr/local/libexec/piano-classa-policy --check 2>&1 | tail -1; cd /Users/Shared; sudo -u piano /usr/local/libexec/piano-passd-policy --check 2>&1 | tail -1") -join ' '))
L ('class A policy on disk: ' + ((Board "ls -l /usr/local/libexec/piano-passd-policy /Library/LaunchAgents/com.unixnu.piano-passd-policy.plist 2>&1 | tail -2") -join ' '))
L ('class A crash reports: ' + ((Board "ls /Library/Logs/DiagnosticReports 2>/dev/null | grep -icE 'passd|watchdogd|xprotectd|mobileactivationd|PerfPowerServices|cryptexd|AppSSODaemon|fskitd|routined'; ls /Library/Logs/DiagnosticReports 2>/dev/null | wc -l") -join ' '))

# 9. The continuous on-screen playback that v2 asks for: part B of the same probe, a real AVPlayer window for 30 s, so the
# run either reaches the end inside its wall-clock budget or names where it stopped. It puts a window on the panel and plays
# the clip's audio, so it shares the -Audio gate and the owner's 09:00-22:00 window.
if ($Audio) {
  $h2 = (Get-Date).Hour
  if ($NowAudio -or ($h2 -ge 9 -and $h2 -lt 22)) {
    # -t is the probe's wall-clock budget, and the probe can only report what its 2 s media-time observer last saw, so a 30 s clip
    # measured with -t 30 always ended on the 28 s sample (logs/ul55-daily.log 18:36: "played=28.00 s of 30.00 s wall=30.12 s
    # stalls=0 rate=0.93") and read for rounds as if the player lost 7 %. The same clip on the same boot with -t 40 completes:
    # played=30.00 of 30.00 wall=30.27 stalls=0 rate=0.99, rc=0. Give the budget slack, then assert the two numbers that mean
    # something here: stalls, and rate against a budget that is no longer the binding constraint.
    $pb = ((Board "launchctl asuser 501 sudo -u piano /Users/Shared/piano-play-probe -f /Users/Shared/piano-1080p30.mp4 -t 40 2>&1 | grep -E 'end played|stalled|error' | tail -3") -join ' ')
    L ('playback: ' + $pb)
    $pl = [regex]::Match($pb, 'end played=(?<played>[0-9.]+) s of (?<dur>[0-9.]+) s wall=(?<wall>[0-9.]+) s stalls=(?<stalls>[0-9]+) rate=(?<rate>[0-9.]+)')
    if (-not $pl.Success) { L 'playback: FAIL - no end line from the probe: a refused decode, a missing input, or a run that never got to play (the raw line above is all it said)' }
    else {
      if ([int] $pl.Groups['stalls'].Value -gt 0) { L ('playback: FAIL - ' + $pl.Groups['stalls'].Value + ' AVPlayerItemPlaybackStalled notifications during the clip') }
      if ([double] $pl.Groups['rate'].Value -lt 0.95) { L ('playback: FAIL - rate ' + $pl.Groups['rate'].Value + ' below 0.95 with -t 40 on a 30 s clip: the player is losing ground, not the budget clipping it') }
    }
  }
  else { L "playback: SKIPPED outside 09:00-22:00 (hour $h2), the clip plays sound; -NowAudio is the owner's override" }
} else { L 'playback: not asked for (-Audio)' }

# 10. The number the owner actually feels: how often a Metal scene's drawables reach the panel while it animates, with the
#     probe's own missed-vsync and p50/p95 (tooling/native/piano-frametime, built on the Mac with
#     `make MACOS_SDK=$(xcrun --sdk macosx --show-sdk-path)` and copied to /Users/Shared next to the other probes; its JSON goes
#     to stdout, its one-line summary to stderr). It is silent, so the audio window does not bind it, but it holds an animating
#     window on the panel for 60 s, so it runs last. The smoothness calls so far came from one-off runs; this line makes them a
#     recorded leg, which is what the ul39-versus-ul40 decision needs.
$probe = (Board 'test -x /Users/Shared/piano-frametime && echo PROBE_PRESENT || echo PROBE_ABSENT')
if ($probe -notmatch 'PROBE_PRESENT' -and (Test-Path 'out\native-tools\piano-frametime')) {
  # A macOS probe built on the Mac runs on the unit as it stands, so a missing copy is one copy away. out/native-tools is where
  # the Windows side keeps the staged binary (next to platform-tools, not in git); its digest is the piano-frametime row of
  # artifacts/ARTIFACTS.md, so a staged copy that hashes to something else is caught here rather than measured with.
  (Str (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
        -o ConnectTimeout=15 'out\native-tools\piano-frametime' ("root@" + $Board + ":/Users/Shared/piano-frametime") 2>&1)) | Out-Null
  L ('probe staged: ' + (Board 'chmod 755 /Users/Shared/piano-frametime; md5 -q /Users/Shared/piano-frametime; test -x /Users/Shared/piano-frametime && echo PROBE_PRESENT || echo PROBE_ABSENT'))
  $probe = (Board 'test -x /Users/Shared/piano-frametime && echo PROBE_PRESENT || echo PROBE_ABSENT')
}
$probe = (Board 'test -x /Users/Shared/piano-frametime && echo PROBE_PRESENT || echo PROBE_ABSENT')
if ($probe -match 'PROBE_PRESENT') {
  # One run cannot settle a cadence question: on 2026-12-11 three runs of one unchanged configuration inside one boot read
  # 17.3, 11.2 and 14.4 Hz (docs/results-2026-12-11-a-new-epoch-proves-its-backing-rather-than-cleaning-it-and-the-panel-goes-from-10-3-to-14-3-hz.md).
  # The leg therefore repeats inside the boot, prints every run, and grades the median; a spread wider than a quarter of that
  # median is named as an unsteady boot instead of being smoothed into one number. -CadenceReps 1 is the old single run.
  $wspre = (Board 'ps -Ao pcpu,comm | awk ''/WindowServer/{print $1; exit}''')
  $hogs = (Board "ps -Ao pcpu,comm | sort -rn | head -3 | tr '\n' ';'") -replace '\s+',' '
  L ('busiest: ' + $hogs)
  if ($hogs -match '([0-9.]+)\s+.*(WebKit\.GPU|WebKit\.WebContent)' -and [double]$Matches[1] -gt 150) { L ('WARN cadence leg graded with a web process at ' + $Matches[1] + ' %: quit the browser before reading a rate') }
  $gpu0 = (Board 'sysctl -n machdep.piano_gpu_state') -replace '^(.{0,64}).*','$1'
  $hold0 = (Board 'sysctl -n machdep.piano_gpu_hold 2>/dev/null')
  $cads = @(); $glassHz = @()
  for ($rep = 1; $rep -le $CadenceReps; $rep++) {
    $ftTag = $Tag + '-' + $rep
    $dpu0 = Board 'sysctl -n machdep.piano_dpu_snapshot'
    $shown0 = 0; if ($dpu0 -match 'clean: shown (\d+)') { $shown0 = [int64] $Matches[1] }
    $clock = [diagnostics.stopwatch]::StartNew()
    $ft = Board ("cd /Users/Shared; launchctl asuser 501 sudo -u piano /Users/Shared/piano-frametime --fps 120 --seconds " + $CadenceSeconds + " --load 16 >/tmp/ft-" + $ftTag + ".json 2>/tmp/ft-" + $ftTag + ".err; grep -E '^presented' /tmp/ft-" + $ftTag + ".err | tail -1")
    $ran = $clock.Elapsed.TotalSeconds
    $dpu1 = Board 'sysctl -n machdep.piano_dpu_snapshot'
    $hz = 0.0
    if ($dpu1 -match 'clean: shown (\d+)') { $hz = (([int64] $Matches[1] - $shown0) / $ran) }
    $glassHz += $hz
    $ftj = Join-Path (Get-Location) ('logs\ft-' + $ftTag + '.json')
    (Str (& scp -P $SshPort -i $KEY -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts -o BatchMode=yes -o LogLevel=ERROR `
          -o ConnectTimeout=15 ("root@" + $Board + ":/tmp/ft-" + $ftTag + ".json") $ftj 2>&1)) | Out-Null
    $oj = $null; if (Test-Path $ftj) { try { $oj = Get-Content $ftj -Raw | ConvertFrom-Json } catch { } }
    $cad = $null
    if ($oj -and $oj.display_link_target) { $cad = [double] $oj.display_link_target.cadence_hz }
    $cads += $cad
    $one = 'run ' + $rep + '/' + $CadenceReps + ': glass ' + [math]::Round($hz, 2) + ' Hz'
    if ($null -ne $cad) {
      $one += ', display-link target ' + [math]::Round($cad, 2) + ' Hz (p50 ' + [math]::Round([double] $oj.display_link_target.p50_ms, 2) + ' ms, ' + $oj.display_link_target.intervals + ' intervals, missed ' + $oj.display_link_target.missed_vsync + ')'
    } elseif ($oj) {
      $one += ', no display-link target (presentedTime zero on ' + $oj.counts.zero_presented_time + ' of ' + $oj.counts.submitted + ' frames: the documented HOLD, docs/drivers/presented-time.md)'
    } else { $one += ', the probe json never came back' }
    if ($ft.Trim()) { $one += '; ' + $ft.Trim() }
    L $one
  }
  $ws = (Board 'ps -Ao pcpu,comm | awk ''/WindowServer/{print $1; exit}''')
  L ('cadence context: WindowServer CPU ' + $wspre + ' % before the runs, ' + $ws + ' % after; gpu after: ' + ((Board 'sysctl -n machdep.piano_gpu_state') -replace '^(.{0,64}).*','$1') + ' (before: ' + $gpu0 + ')')
  $hold1 = (Board 'sysctl -n machdep.piano_gpu_hold 2>/dev/null')
  L ('hold after the leg: ' + $hold1 + ' (before: ' + $hold0 + ')')
  if ($hold1 -match 'display hold on' -and $hold1 -notmatch '[1-9][0-9]* tickets') { L 'WARN this line enables display holds and none was taken during the leg, so the rate below is the serial commit path, not the hold' }
  $ok = @($cads | Where-Object { $null -ne $_ } | ForEach-Object { [double] $_ })
  if ($ok.Count -ge 1) {
    $sorted = @($ok | Sort-Object)
    $med = [double] $sorted[[int][math]::Floor(($sorted.Count - 1) / 2)]
    if ($sorted.Count -ge 2 -and $med -gt 0) {
      $spread = [double] $sorted[-1] - [double] $sorted[0]
      if (($spread / $med) -gt 0.25) {
        L ('cadence spread across ' + $sorted.Count + ' runs in one boot: ' + [math]::Round([double] $sorted[0], 2) + '-' + [math]::Round([double] $sorted[-1], 2) + ' Hz, ' + [math]::Round(100 * $spread / $med, 0) + ' % of the median: this boot is not steady, so nothing is concluded from a single arm of it')
      }
    }
    $gs = @($glassHz | Sort-Object); $gmed = [double] $gs[[int][math]::Floor(($gs.Count - 1) / 2)]
    L ('cadence median over ' + $sorted.Count + ' runs: ' + [math]::Round($med, 2) + ' Hz at the display link, ' + [math]::Round($gmed, 2) + ' Hz of surfaces actually shown at the glass')
    if ($med -lt 110) {
      if ($ws -match '^[0-9.]+$' -and [double]$ws -ge 50) {
        L ('cadence: ' + [math]::Round($med, 2) + ' Hz while WindowServer sits at ' + $ws + ' % CPU - the swap path saturates under continuous full-screen content, the open perf item in docs/results-2026-12-02-the-desktop-composes-at-119-hz-and-only-web-content-drops-it-to-58.md, not a panel-rate change')
      } else {
        L ('cadence: FAIL - ' + [math]::Round($med, 2) + ' Hz with WindowServer at ' + $ws + ' % CPU; the machine-measured desktop baseline is 120 Hz with p50 and p99 both on the 8.333 ms grid and nothing animating')
      }
    }
  } else { L 'cadence: no run reported a display-link target cadence' }
} else {
  L ('presented cadence: no probe on the unit (' + $probe + '); build tooling/native/piano-frametime on the Mac and copy it to /Users/Shared')
}

# 12. Real fullscreen, in and out, without a finger (the owner's bilibili report of 2026-12-04: the animation is choppy,
# the page's own white controls stay invisible until the pointer is over them, and after a few toggles the sound is gone -
# so the pair that has to be graded is a page over a clip across fullscreen transitions, with the audio ledger beside it).
# tooling/native/fullscreen-leg.ps1 owns the window (piano-fs-loop), so Safari's gesture rule and the missing touch-injection
# OID are no longer a reason to wait for a hand. It makes sound, so the quiet hours hold it like every other audio leg.
if ($Fullscreen) {
  $h4 = (Get-Date).Hour
  if (-not ($NowAudio -or ($h4 -ge 9 -and $h4 -lt 22))) { L ('fullscreen leg: SKIPPED outside 09:00-22:00 (hour ' + $h4 + ')') }
  else {
    $fsTag = $Tag + '-fs'
    $fsLog = 'logs\' + $fsTag + '-fsleg.log'
    Remove-Item $fsLog -ErrorAction SilentlyContinue
    & tooling\native\fullscreen-leg.ps1 -Board $Board -SshPort $SshPort -Tag $fsTag -Toggles $Toggles -PeriodMs 6000 | Out-Null
    $verdict = ((Get-Content $fsLog -ErrorAction SilentlyContinue | Select-String -Pattern 'done: ' | Select-Object -Last 1) -join '')
    $bars = ((Get-Content $fsLog -ErrorAction SilentlyContinue | Select-String -Pattern 'bars: ' | Select-Object -Last 1) -join '')
    L ('fullscreen leg: ' + ($verdict -replace '^\s*', '') + '; ' + ($bars -replace '^\s*', ''))
    $cad = ((Get-Content $fsLog -ErrorAction SilentlyContinue | Select-String -Pattern 'cadence seen by the client: ' | Select-Object -Last 1) -join '')
    L ('fullscreen leg ' + ($cad -replace '^\s*', ''))
    # The animation's own numbers, beside the verdict, so a choppiness regression is visible in the daily log and not only
    # in the leg's file: 100 ms buckets of the panel's cadence against its median, and a stall/gap count.
    foreach ($an in (Get-Content $fsLog -ErrorAction SilentlyContinue | Select-String -Pattern 'animation: |animation buckets: |hops over ' | Select-Object -Last 3)) {
      L ('fullscreen leg ' + ($an.Line -replace '^\s*', ''))
    }
    # And the sound on its own line, so a mute that comes back is in the daily record and not only in the leg file.
    $snd = ((Get-Content $fsLog -ErrorAction SilentlyContinue | Select-String -Pattern 'sound: ' | Select-Object -Last 1) -join '')
    L ('fullscreen leg sound: ' + (($snd -replace '^.*\| ', '') -replace '^\s*', ''))
    # The same round read from the driver's side: whether our worker went on filling the speaker through the churn. The sound
    # line above says the stream stopped; this one says whose side of the wire it stopped on.
    $fd = ((Get-Content $fsLog -ErrorAction SilentlyContinue | Select-String -Pattern 'audio feed: ' | Select-Object -Last 1) -join '')
    L ('fullscreen leg feed: ' + $(if ($fd) { ($fd -replace '^.*\| ', '') -replace '^\s*', '' } else { 'UNKNOWN (the leg never printed its feed line, so it is older than the feed rule)' }))

    # And the same round's one-line answer to which side went quiet, so the table can fail a churn that lost the sound without
    # anybody reading the leg file.
    $sc = ((Get-Content $fsLog -ErrorAction SilentlyContinue | Select-String -Pattern 'silence cause: ' | Select-Object -Last 1) -join '')
    L ('fullscreen leg silence cause: ' + $(if ($sc) { ($sc -replace '^.*\| ', '') -replace '^\s*', '' } else { 'UNKNOWN (the leg printed no cause line, so it predates the cause rule)' }))
    # The owner twice suggested the glass effect as the reason the page's white bar stays invisible. Only a second arm can
    # answer that, and the suite used to ask for the churn without ever asking for the pair, so the table's glass row could
    # only read `missing` on a night nobody was at the panel. It makes sound, so it inherits the same quiet-hours gate.
    # Which path keeps the churn's frames is a switch the boot can move (machdep.native_gop_flip_lossless), so the two arms
    # share this boot, this page and this clock. It asks for the injected press and refuses without it, because two arms that
    # never moved the page would print two numbers and read as a verdict.
    if ($FlipRate) {
      $inj = (((Board 'sysctl -n machdep.piano_touch_inject 2>&1 | head -1') -join ' ') -replace '\s+', ' ')
      if ($inj -notmatch '[0-9]') { L ('flip rate leg: SKIPPED - machdep.piano_touch_inject is not on this boot (' + $inj + ')') }
      else {
        $frTag = $Tag + '-fsab'
        $frLog = 'logs\' + $frTag + '-efsround.log'
        Remove-Item $frLog -ErrorAction SilentlyContinue
        & tooling\native\element-fullscreen-round.ps1 -Board $Board -SshPort $SshPort -Tag $frTag -Toggles $Toggles -PeriodMs 6000 -FlipAB | Out-Null
        $fr = ((Get-Content $frLog -ErrorAction SilentlyContinue | Select-String -Pattern 'flip-lossless A/B \(rate\):' | Select-Object -Last 1) -join '')
        L ('flip rate leg: ' + $(if ($fr) { ($fr -replace '^\s*', '') -replace '^.*\| ', '' } else { 'no verdict line in ' + $frLog }))
      }
    } else { L 'flip rate leg: not asked for (-FlipRate)' }

    if ($GlassAB) {
      $gTag = $Tag + '-glass'
      Remove-Item ('logs\' + $gTag + '-glass*-fsleg.log') -ErrorAction SilentlyContinue
      & tooling\native\fullscreen-leg.ps1 -Board $Board -SshPort $SshPort -Tag $gTag -Toggles $Toggles -PeriodMs 6000 -GlassAB | Out-Null
      foreach ($arm in @('glasson', 'glassoff')) {
        $aLog = 'logs\' + $gTag + '-' + $arm + '-fsleg.log'
        $aLine = ((Get-Content $aLog -ErrorAction SilentlyContinue | Select-String -Pattern 'done: ' | Select-Object -Last 1) -join '')
        $aAnim = ((Get-Content $aLog -ErrorAction SilentlyContinue | Select-String -Pattern 'animation buckets: |animation: ' | Select-Object -Last 1) -join '')
        $aSound = ((Get-Content $aLog -ErrorAction SilentlyContinue | Select-String -Pattern 'sound: ' | Select-Object -Last 1) -join '')
        $aLand = ((Get-Content $aLog -ErrorAction SilentlyContinue | Select-String -Pattern 'glass arm landed|glass arm did not land' | Select-Object -Last 1) -join '')
        L ('glass arm ' + $arm + ': ' + (($aLine -replace '^\s*', '') -replace '^.*\| ', '') + '; ' + (($aAnim -replace '^\s*', '') -replace '^.*\| ', '') +
          '; sound ' + (($aSound -replace '^.*\| ', '') -replace '^\s*', '') + '; ' + (($aLand -replace '^\s*', '') -replace '^.*\| ', ''))
      }
    } else { L 'glass A/B: not asked for (-GlassAB)' }
    # The fence wait is the flip path's one runtime knob, so this arm costs no reflash and changes one thing: the legacy sleep
    # versus the system-critical deadline sleep while the same churn runs. The choppiness the owner reports is a queue, and how
    # fast the display thread comes back after the GPU retires is what the two arms separate. It makes sound like the churn does,
    # so it stays inside the same quiet-hours gate.
    if ($FenceAB) {
      $nTag = $Tag + '-fence'
      Remove-Item ('logs\' + $nTag + '-fence*-fsleg.log') -ErrorAction SilentlyContinue
      $fout = @((& tooling\native\fullscreen-leg.ps1 -Board $Board -SshPort $SshPort -Tag $nTag -Toggles $Toggles -PeriodMs 6000 -FenceAB 2>&1))
      $hits = @($fout | Where-Object { ($_ -join '') -match 'fencelegacy|fencedeadline|refused' })
      if (-not $hits) { L 'fence A/B: UNKNOWN - the arm printed no per-arm line, so neither side was measured' }
      foreach ($fl in $hits) { L ('fence A/B ' + ((($fl -join '') -replace '\s+', ' ').Trim())) }
    } else { L 'fence A/B: not asked for (-FenceAB)' }
  }
} else { L 'fullscreen leg: not asked for (-Fullscreen)' }

# 13. The page's own controls over a playing clip, pulsed, so "invisible until the pointer is over them" is a reading and
# not an opinion. tooling/native/pulse-controls-check.ps1 shows three treatments over the clip (opaque white, translucent,
# translucent plus blur) and lights a cyan anchor while they are shown; a burst of panel shots decides per treatment, in an
# ordinary window and again in real fullscreen. It makes no sound, so the quiet hours do not hold it.
if ($Pulse) {
  foreach ($shape in @('windowed', 'fullscreen')) {
    $suffix = 'wd'; if ($shape -eq 'fullscreen') { $suffix = 'fs' }

    $pTag = $Tag + '-pl' + $suffix

    $pLog = 'logs\' + $pTag + '-pulse.log'
    Remove-Item $pLog -ErrorAction SilentlyContinue
    # A hashtable: splatting an array of '-Name', value pairs binds positionally, so the child took '-Board' as its own
    # -Board and the port string as its port, and this leg has been printing nothing while looking like a measured verdict.
    $pargs = @{ Board = $Board; SshPort = $SshPort; Tag = $pTag }
    if ($shape -eq 'fullscreen') { $pargs.Fullscreen = $true }
    & tooling\native\pulse-controls-check.ps1 @pargs | Out-Null
    $pv = ((Get-Content $pLog -ErrorAction SilentlyContinue | Select-String -Pattern 'verdict: ' | Select-Object -Last 1) -join '')
    $per = ((Get-Content $pLog -ErrorAction SilentlyContinue | Select-String -Pattern '^(white control|translucent control)' | ForEach-Object { ($_.Line -replace '\s+', ' ') }) -join '; ')
    L ('controls over the clip (' + $shape + '): ' + ($pv -replace '^\s*', '') + ' | ' + $per)
  }
} else { L 'pulse leg: not asked for (-Pulse)' }

# 13b. Whether the alpha a page asks for is the alpha the panel shows. Six boxes of white at 0, .2, .4, .6, .8 and 1 over the
# page's own flat strip, read as levels beside the cyan anchor: coverage the panel put up against coverage the page asked for,
# and the fitted exponent says in one number whether layer alpha is being applied twice. This is the owner's report of
# 2026-12-04 (bilibili's ~0.6-white icons arriving as nothing) reduced to arithmetic, and it is a pass of its own because the
# ramp replaces the three treatments rather than adding to them.
if ($Ramp) {
  $rTag = $Tag + '-plramp'
  $rLog = 'logs\' + $rTag + '-pulse.log'
  Remove-Item $rLog -ErrorAction SilentlyContinue
  & tooling\native\pulse-controls-check.ps1 -Board $Board -SshPort $SshPort -Tag $rTag -Ramp | Out-Null
  $rv = ((Get-Content $rLog -ErrorAction SilentlyContinue | Select-String -Pattern 'verdict: ' | Select-Object -Last 1) -join '')
  $rcov = ((Get-Content $rLog -ErrorAction SilentlyContinue | Select-String -Pattern 'coverage is read|exponent' | ForEach-Object { ($_.Line -replace '\s+', ' ') }) -join '; ')
  L ('control alpha coverage: ' + ($rv -replace '^\s*', '') + ' | ' + $rcov)
}

# 13c. Whether the page's own bar reaches the panel at all. This is the reported bug (bilibili's white controls invisible until
# the pointer is on them) driven on the real page: the harness clicks the player, the clip parks, the bar goes up on the page's own
# click handler and down on its own timer, and tooling/native/control-box.py grades the reported control against the other controls
# of the same bar. Two arms, because the owner sees it in element fullscreen and the windowed arm is what tells a layer-order
# problem from a page-state problem. Silent (the clip is paused and no audio is asked for), so the quiet hours do not bind it.
if ($Controls) {
  foreach ($arm in @(@('window', '', ''), @('element fullscreen', '-ctlf', '-Fullscreen'))) {
    $cTag = $Tag + $(if ($arm[1]) { $arm[1] } else { '-ctlw' })
    $cLog = 'logs\' + $cTag + '-ctlpanel.log'
    Remove-Item $cLog -ErrorAction SilentlyContinue
    $cargs = @{ Board = $Board; SshPort = $SshPort; Tag = $cTag }
    if ($arm[2]) { $cargs.Fullscreen = $true }
    & tooling\native\control-on-panel-check.ps1 @cargs | Out-Null
    $cl = (Get-Content $cLog -ErrorAction SilentlyContinue | Select-String -Pattern 'bar on the panel: ' | Select-Object -Last 1)
    $cd = (Get-Content $cLog -ErrorAction SilentlyContinue | Select-String -Pattern 'frame moved |white in the control box' | ForEach-Object { ($_.Line -replace '^\s*', '') }) -join '; '
    $cs = 'UNKNOWN'
    if ($cl -and ($cl.Line -match 'bar on the panel: PASS')) { $cs = 'PASS' } elseif ($cl -and ($cl.Line -match 'bar on the panel: FAIL')) { $cs = 'FAIL' }
    L ('page bar on the panel (' + $arm[0] + '): ' + $cs + ' | ' + $cd)
  }
} else { L 'real-page bar round: not asked for (-Controls)' }
# 13c. Whether backdrop-filter moves anything behind the element at all on this panel. The page's bar leans on a frosted
# scrim; if the filter is a no-op here then the icons have nothing behind them, which is a different fix from a dropped
# layer or a doubled alpha. Silent (the clip is paused), so the quiet hours do not bind it.
if ($Backdrop) {
  $bdTag = $Tag + '-bd'
  $bdLog = 'logs\' + $bdTag + '-overlay.log'
  Remove-Item $bdLog -ErrorAction SilentlyContinue
  & tooling\native\overlay-controls-check.ps1 -Board $Board -SshPort $SshPort -Tag $bdTag -Backdrop | Out-Null
  $bdl = ((Get-Content $bdLog -ErrorAction SilentlyContinue | Select-String -Pattern 'backdrop: ' | Select-Object -Last 1) -join '')
  if ($bdl) { L ('backdrop arm: ' + (($bdl -replace '^\s*', '') -replace '^.*\| ', '')) }
  else { L 'backdrop arm: UNKNOWN - the round wrote no backdrop line, so the pair of shots was not graded' }
} else { L 'backdrop arm: not asked for (-Backdrop)' }

# 13d. Whether the same bar survives a clip that arrives the way a streaming site sends one. The owner's page is fed to the
# video stack through MediaSource and this fixture's default arm is a plain <video src>; the gap between those two arms is the
# one place where "the icon is invisible until the pointer is on it" stops being an opinion about alpha. Silent (paused clip).
if ($Mse) {
  $mseTag = $Tag + '-mse'
  $mseLog = 'logs\' + $mseTag + '-overlay.log'
  Remove-Item $mseLog -ErrorAction SilentlyContinue
  & tooling\native\overlay-controls-check.ps1 -Board $Board -SshPort $SshPort -Tag $mseTag -Mse | Out-Null
  $msel = ((Get-Content $mseLog -ErrorAction SilentlyContinue | Select-String -Pattern 'bars over a streamed clip: ' | Select-Object -Last 1) -join '')
  if ($msel) { L ('streamed clip arm: ' + (($msel -replace '^\s*', '') -replace '^.*\| ', '')) }
  else { L 'streamed clip arm: UNKNOWN - the round wrote no streamed-clip line, so the pair of shots was not graded' }
} else { L 'streamed clip arm: not asked for (-Mse)' }
# 13d. The owner's bar is invisible until the pointer is on it, and flip mode turns every flip into a
# copy for as long as a cursor is on the panel - the period line counts exactly that (fFlipCopies with
# "a cursor was on the panel: %llu", NativeGopDisplay.cpp:1488-1490, counted at :2325). The two paths
# disagree about the panel by construction: a flip hands the surface to the DPU, a copy composes the
# panel itself. A bar that survives one and not the other reads from the chair as "it appears when the
# pointer gets there". One boot answers which, because machdep.native_gop_flip_lossless moves '&BGA'
# frames between the two without a reflash: same page, same shape, same clock, same grader.
if ($FlipAB) {
  foreach ($arm in @(@('flipped', 1), @('copied', 0))) {
    $fTag = $Tag + '-ctlf-' + $arm[1]
    $fLog = 'logs\' + $fTag + '-ctlpanel.log'
    Remove-Item $fLog -ErrorAction SilentlyContinue
    & tooling\native\control-on-panel-check.ps1 -Board $Board -SshPort $SshPort -Tag $fTag -Fullscreen -FlipLossless $arm[1] | Out-Null
    $bs = ((Get-Content $fLog -ErrorAction SilentlyContinue | Select-String -Pattern 'bar on the panel: ' | Select-Object -Last 1) -join '')
    $fl = ((Get-Content $fLog -ErrorAction SilentlyContinue | Select-String -Pattern 'flip counters at the end: ' | Select-Object -Last 1) -join '')
    $fx = ((Get-Content $fLog -ErrorAction SilentlyContinue | Select-String -Pattern 'flip sysctl at the end: ' | Select-Object -Last 1) -join '')
    $fs = 'UNKNOWN'; if ($bs -match 'bar on the panel: PASS') { $fs = 'PASS' } elseif ($bs -match 'bar on the panel: FAIL') { $fs = 'FAIL' }
    # $fx counts what the driver itself answers, so it wins over the note the console clipped.
    $fc = [regex]::Match($fx, 'flips=(\d+) cursor-copies=(\d+)', 'Singleline')
    if (-not $fc.Success) { $fc = [regex]::Match($fl, '(\d+) swaps flipped.*cursor was on the panel: (\d+)', 'Singleline') }
    $fn = 'flips=? cursor-copies=?'
    if ($fc.Success) { $fn = 'flips=' + $fc.Groups[1].Value + ' cursor-copies=' + $fc.Groups[2].Value }
    L ('flip A/B (' + $arm[0] + '): ' + $fs + ' ' + $fn + ' | ' + (($fl -replace '^.*flip counters at the end: ', '') -replace '^\s*', ''))
  }
} else { L 'flip A/B: not asked for (-FlipAB)' }

# 12. The presentation cadence, because nothing else in this script sees it: how many new surfaces a second reach the panel while a
# client submits at its requested rate, and how long that client waits for a drawable. A boot can lose a quarter of its link rate and
# still pass every other leg here. The gate and its numbers live in tooling/native/presentation-band-check.ps1, which can also be run
# on its own; the result file behind the threshold is
# docs/results-2026-12-12-the-app-waits-two-and-three-quarter-vsyncs-for-a-drawable-and-spends-half-a-millisecond-encoding.md.
if ($NoBand) { L 'band: skipped (-NoBand)' }
else { L ('band: ' + ((& tooling\native\presentation-band-check.ps1 -Board $Board -SshPort $SshPort -Tag ($Tag + 'band') 2>&1 | Select-Object -Last 1) -join '')) }

L '=== daily checks done ==='
