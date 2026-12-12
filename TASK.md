# TASK.md - current state (2026-12-11 09:4x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, unattended Android<->macOS switching (no button presses, no
new confirmations, no new backups). Running log: HANDOFF.md, newest entries at the end. Line: `ul234-initverify` (ESP `266e39dc...`,
kc `kc-ul234.bin` `514ff736...`), on the tablet and booted into a logged-in desktop; boot_a holds the selector
`ul145-selector-sealed.img` (`a3dd49b0`), so macOS is the default boot and HyperOS boots on the one-shot flag.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset self-heal; desktop
and full-screen video without churn; input (both touch axes and the cover touchpad, pointer cadence and axis direction); network;
audio; Data persistence.
Graded now: `ul224-cold1/2/3` PASS (marker, console `reset`, marker md5 identical after a new boot epoch, session up); the same
marker read-backs also grade cross-boot Data persistence five times over; two Android<->macOS rounds, four legs, every `target check
PASS`, with the macOS-side marker intact after each trip and the Android-side marker intact across the return; `shutdown -r now`
self-heal into a GUI session; `slot-successful:a yes` with the retry budget steady at 3. Hard reset is graded as the cold legs,
because a console `reset` reaches the board through `piano-halt: console-restart` with no userspace teardown and the boot reports
`reset-reason: previous boot invalid`. Still zero: the input round (needs a hand on the glass), audio, full-screen video without
churn, and the network item, which has a stall to explain.

The question now
Corrected 09:4x: the flip's 10 ms was the `CleanEpoch` opening clean on the mapped zero-copy path, never the
direct path's clean; `ul234-initverify` opens an epoch on its attribute proof and the panel takes 14.259 new surfaces a
second instead of 10.527, with the p95 tail down from 191.7 ms to 91.7 ms. What is left of a new window's first flip is
`direct-us clean` 7.3 ms per wiring. Write-up: `docs/results-2026-12-11-a-new-epoch-proves-its-backing-rather-than-cleaning-
it-and-the-panel-goes-from-10-3-to-14-3-hz.md`
The chain has a bottleneck with a length. One 10 s period of a running frame source on the installed set: 219 swaps submitted (21.6 Hz), programmed in 1.8-4.2 ms, then held a mean of 25.4 ms (max 32.3) before being completed, because `native-gop-display-defer=2` waits for the copy thread to report the job - in the same period in which the driver made no copies at all (3472 flips, 3 copies, `0 copies mean 0 us`). The app's display link reads 22.18 Hz against a 120 Hz target, which is the present *completion* rate: the client is paced by completions, not starved of a tick. 27.3 recycles a CoreAnimation page only when the swap *after* it finishes (`docs/drivers/m120-throughput.md:167`), so the tax is paid twice over, and 1/45 ms is the 22 Hz both ends of the chain report. The panel takes 9.493 new surfaces a second (854 in 90 s, p50 83.335 ms) and every frame still returns `presentedTime` 0, so the flip ring is the only present count. Write-up, with the period quoted in full and the A/B pre-registered: `docs/results-2026-12-11-the-present-round-trip-is-45-ms-and-25-of-those-milliseconds-are-a-swap-waiting-for-a-copy-thread-that-never-copies.md`.
Secondary: the cold3 boot lost all TCP (~15 min in, ICMP alive, Wi-Fi counters moving) and came back only on a reset; the 55 s
ICMP+TCP probe writes `logs/ul224-net-probe.log` and stops after three misses, which also happens while the board is in Android.
Owner-visible faults still open: white controls invisible until hovered, and the three blank desktop plates.
## Board and habit notes that still hold
Board: `mac-lan:~/Codex/pb.sh '<cmd>'`, `cd ~/Codex && bash board-run.sh <file-relative-to-Codex>` (LAN 192.168.31.98:2222,
per-boot link-local from `tooling/native/board-address.ps1`). Build on the Mac: `~/Codex/ul220-kext.sh` (PianoDpu + B1b host
tests), `<tag>-kc.sh`, `<tag>-esp.sh`, scp the `.img` and `.json` back, then `esp-write-round.ps1 -ESP <name>.img -Expect <sha>
-Tag <tag> -ViaFastboot`, which publishes the ledger from the record. After pushing here: `git fetch fork && git merge --ff-only
fork/main`, and `git checkout --` any scp'd file the merge complains about. Switches: `switch-round.ps1 -To android|macos` with the
marker flags; `cold-boot-round.ps1 -Marker X -Name X -Mode console`. Measurement traps found tonight: `sample` needs `-file`
(a bare path is a usage error that writes nothing), Safari opened with `-g` does not animate (background rAF is throttled), and
`ps %cpu` averages over process lifetime. `note()` truncates at 480 bytes. Audio only 09:00-22:00 unless the owner is at the tablet.

## Then, in order
1. `sample` runs as root with `-file` (the 06:1x claim that it cannot is corrected in `docs/results-2026-12-11-nothing-in-the-driver-is-late-so-the-30-hz-the-clients-see-is-the-tick-we-stop-when-nothing-moves.md`). Use it on WindowServer during the defer A/B only if the A/B leaves the 25 ms unexplained.
2. The 25 ms, without a boot argument (that channel cannot carry one any more): a flipped swap's completion travels submit to the copy worker, then `fJobDone` to the work loop, and while the direct lease is held the worker's idle wait is a 16 ms deadline sleep rather than an uninterruptible one (`NativeGopDisplay.cpp:5189-5198`) - a mean of 22-25 ms with a max of 32 ms is that rhythm, not a 25 ms of work. Instrument it with a runtime sysctl, which is the channel that does reach a driver: time from `fDeferStart` to the worker taking the job and from there to `jobDoneAction`, and count the jobs settled with no copy. Then decide whether a flipped swap should settle its serial on its own latch instead of round-tripping through a polling worker.
3. The 10 ms is named correctly now, and it is gone. The mapped zero-copy path's `CleanEpoch` opened every new window with a
   whole-backing clean (7.87 ms) before the attribute proof that follows it declared that same window eligible for no clean on any
   later flip, and the probe's `flip-thread work` is that path's bracket (`DpuFlip.h:1166`) - which is why `ul233`'s
   `piano-dpu-direct-clean=0` moved nothing. Opening an epoch on its proof is installed and graded on the tablet
   (`ul234-initverify`): 14.259 new surfaces/s against 10.527, p95 91.7 ms against 191.7 ms, `clean: pixel-us` 0 across the probe,
   `init 0 verified 416`. The next term is `surfaceDirectClean`'s pixel pass, 7.3 ms per wiring on the direct path, which can be
   gated on the same proof it already runs once per wiring (`direct-us attr` is 228 us). Write-up:
   `docs/results-2026-12-11-a-new-epoch-proves-its-backing-rather-than-cleaning-it-and-the-panel-goes-from-10-3-to-14-3-hz.md`.
4. The owner-visible faults: the ink ladder with the bilibili control family, the chronod plates, and the blank desktop widgets.
3b. The soft-GPU bridge crash that parks a boot at the login panel: `tu_cs_alloc` under `vk_common_CmdPushDescriptorSetKHR`
   (`WindowServer-2026-12-11-081651.ips`). A boot that loses WindowServer before auto-login lands has no unattended route back
   on this seed (no SecurityAgent), so this is an availability item, not a GPU nicety.
4b. The pixels: settled for this change. `piano-dpu-direct-clean` is back at 1 (the `=0` experiment bought nothing and risked stale
   pixels), and the only clean removed is the epoch's opening clean. A scanout capture after 1284 latched flips is clean and the
   boot reported no SMMU fault, no underrun and `failed 0 alias-failed 0 without 0`. If a stale region ever appears, the
   damage-rectangle clean is the fallback.
5. The list that needs a hand: touch axes and the cover touchpad (the axis flip is a gate in `esp-write-round.ps1`), pointer cadence
   and direction, audio in the allowed window, full-screen video without churn - and the network stall, which the probe may catch
   on its own timeline.
6. Restart the resident serial capture before any round that wants COM5: `logs/usb-console/resident/com-1211-0637.log` has held 0 bytes since 06:37, so nothing was being captured during the ul229 and ul227restore2 rounds (driver reports came over ssh instead, which works: `log show --predicate "sender == \"NativeGopDisplay\""`).



## 2026-12-11 late morning, `ul236-prove` then `ul237-flip0`

- ul236 is graded (`docs/results-2026-12-11-both-proofs-spare-the-pixels-and-the-panel-goes-from-21-5-to-26-9-hz-inside-one-boot.md`):
  a proved write-combined direct window keeps its pixels, `clean: pixel-us 0` and `direct-us clean 33 us` after 1528
  presentations, and the same-boot A/B with the new repeat rule reads 26.90 Hz shown against 21.49 Hz with both switches off.
  The client's display link moved 28.20 to 27.59 Hz, so the pace is set upstream of the cleans.
- The round's own bug is fixed: `esp-write-round.ps1` opened the ABL retry budget only after the maintenance session, so a
  spent budget answered the maintenance image with `Load Error` and the round read as a broken image. `Open-Door` runs before
  phase 3 now as well.
- Touch axis: PASS by hand on `ul237-flip0` (`piano-touch-flip=0`, `orientation: flip X 0, Y 0`, owner 触摸正常). The
  measured-good record is `logs/touch-axis-ul237-flip0.json`, and it supersedes the ul92 record taken on the v13.1 line.
- Then, in order:
  1. GPU cadence: the late boost asks for 607 MHz while the AC floor is also 607 MHz, so it cannot help; grade
     `machdep.piano_gpu_fence_event=1`, `machdep.piano_gpu_ac_floor=900` and `machdep.native_gop_late_boost=1100` with the
     same-boot three-run median (`E:\project\ab-cadence.ps1`), and install whichever wins as the default.
  2. Touch to the owner's iPadOS bar: gestures reaching applications (the MT device is attached, `gestures 0`), the
     freeze-after-minutes path (`irq_storm=1` with `irq_events=0` while frames keep decoding), palm rejection, and the
     press-to-pixel latency that the cadence arm above feeds.
  3. bilibili 4K HDR: the panel's colour chain is off end to end (`dspp0: pcc en 00000000`), so PQ/BT.2020 is flattened to
     SDR today. Take the first HDR baseline (a frame plus the DSPP and colour state during playback), then wire the metadata
     to the DPU's PA/HKRC and grade tone-mapping against the same clip.
  4. `presentedTime` (the HOLD experiment in `docs/drivers/presented-time.md`) and the `tu_cs_alloc` WindowServer crash that
     parks a boot at the login panel.



## 2026-12-11 midday: the pace is a wait, and Finder has a name

- The three GPU arms graded with the same-boot three-run median (the run log is `logs/gpu-ab.log`): installed default
  28.17 Hz target / 26.88 Hz shown, `piano_gpu_fence_event=1` 26.86/25.25, `piano_gpu_ac_floor=900` 25.45/24.04,
  `ac_floor=900` plus `native_gop_late_boost=1100` 28.54/26.75. None of them beats the default, so GPU clocks, the fence
  wait and the late boost are not what paces the display link. The default stays.
- The CPU ceiling is not the pacer either: at the same virtual skin (46.6-48.0 C) `machdep.piano_cpufreq_skin_policy=0`
  lifts c0 from the envelope emergency rung 384 MHz to 960 MHz and moves the median only 26.33/24.75 to 28.67/27.40 Hz
  (`logs/thermal-ab.log`, `logs/thermal-ceiling.log`). The envelope stays as shipped; a 2.5x CPU clock buys 9%.
- The panel itself is at 121 Hz while the content updates at 29 Hz: `machdep.piano_dpu_snapshot` intf counters read
  196796 frames in 1621 s (period 0x144d80 = htotal 576 x vtotal 2310), and its `shown` counter moves 352 in 12 s.
- `sample` on the Finder that HANDOFF reported twice at 98.8% (unexplained then): 44/44 samples on the main thread inside a
  SkyLight datagram callback -> `DockCallback` -> `-[NSView layoutSubtreeIfNeeded]` -> `DesktopServicesPriv`
  `TGlobalNodes::CryptexApplicationsNode()` -> `TFSInfo::FetchProperties` -> `TCFURLInfo::TranslateCFError`, and 23 of the 44
  samples are inside that error path, in `PaddedBacktrace`/`SplitFrame`/`std::regex_match` (`logs/finder.sample.txt`).
  `fs_usage -w -f pathname -t 3 <pid>` shows the failing lookup: `getattrlist [2] /System/Volumes/Data/System/Volumes`,
  about 62 calls/s walking `Preboot/Cryptexes -> App -> System -> Applications` (`logs/finder-fsusage.txt`,
  `logs/finder-pathname.txt`). A real Mac (mac-lan, 27.2.1) has the same missing `/System/Volumes/Data/System/Volumes` and
  the same `/System/Cryptexes/App` symlink, so the ENOENT is normal and the per-message re-walk is the anomaly. The owner's
  desktop carried 285 icon files, which multiplies every relayout.
- Tools worth keeping in mind: `/usr/bin/sample` and `/usr/bin/fs_usage` exist on the board (`fs_usage` takes the pid
  positionally, not `-p`; `spindump` does not exist). `/bin/ps -M <pid>` gives per-thread CPU. `rg` needs a directory plus
  `--glob`, never a wildcarded path (PowerShell passes the glob through and rg reports os error 123).
- The desktop icons were copied off the board first (`logs/desktop-board-20261211/desktop-20261211.tar`, 287 entries) and
  moved to `/Users/piano/Desktop-stash` for the bare-desktop arm, then restored.

Superseded above by `docs/results-2026-12-11-the-display-link-runs-at-119-8-hz-...md`: the pace is not a driver wait at all.
A quiet desktop reads 119.6-119.8 Hz on the display link, so the 26-28 Hz figures in the section above were the desktop
recomposing itself continuously (Finder relaying out 285 icons, 62 failing `CryptexApplicationsNode` lookups per second).

## 2026-12-11 afternoon (owner-visible faults, three beliefs corrected)

See `docs/results-2026-12-11-reduce-transparency-does-not-move-the-100-ms-gap-and-a-quiet-panel-still-runs-the-120-hz-plan.md`.
Short form: the glass A/B moved the animation but not the gap (one 100 ms no-frame window in both arms), so vibrancy is out as
the cause of both the hitch and the invisible controls; the c17.8 Metal bridge is already installed on the board
(`CDHash=1b91e2af...`), so nothing is pending there; and a missing `WidgetRenderer` binary is Apple's layout, not our hole
(the control Mac has none either). Idle load measured with `top -l 2`: `duetexpertd` 71.6% with ~53 CPU-minutes in 82
minutes of life, `WindowServer` 53.9%, `kernel_task` 94.3%; the panel is genuinely still at idle (`latched` 0/s) yet the
120 Hz plan keeps running because `machdep.piano_dpu_idle_state` reports `state=refused armed=0 content_frames=0`.
Next: (1) find what `gop-shot` watches, since it refuses every shot while a page is open at 0 latches/s - the ink-ladder
retest of `mask-image` depends on it; (2) then re-grade the primitive family on the installed line; (3) the idle down-shift
that never arms; (4) `duetexpertd` as standing idle load, with a recorded policy file before any launchd change.

Cold-boot rounds 2026-12-11: m1211c1 clean (auto power-on, marker read back, store resumed); m1211c2 PARKed once (launchd
reboot opt 0) and its own failover recovered it. Restart verdict and park wait now also read the board's boot epoch
(8c523350, 13465686). duetexpertd 71.6% was instrument churn, not idle load - do not chase it.
Round m1211c3 was still running when this turn ended: collect logs/m1211c3.log and logs/cold1211-r23.out.txt before claiming three cold boots; the PARK rate so far is 1 in 2.

## 2026-12-11 13:44 three cold boots complete, then the tablet went back to HyperOS

Round m1211c3 PASSED at 13:38 (logs/m1211c3.log, logs/cold1211-r23.out.txt): marker 118b5eea250a3a82d67321b911b238be read back, boot epoch
1796967350 after 1796967114, store state 2 resumed, Dock running, Wi-Fi joined. With m1211c1 clean and m1211c2 PARKed-then-self-recovered,
the three-cold-boot acceptance is met on ul237, and the launchd opt-0 PARK rate stands at 1 in 3 (the board's own restart failover ended
that one, nothing was asked of the owner).

Switch leg to Android: tooling/native/switch-round.ps1 -To android -ReadMarker ul224-sw3-android -WriteMarker ul237-sw1-android, PASS at
13:44:01 (logs/switch-rounds/1211-134323-to-android-ul237-sw1-android.md). The console reset took macOS to ABL after a clean flush
(dirty=0), slot A needed --set-active=a (retry had fallen to 1), boot_a took the pinned stock image
(7c444a2d...), and HyperOS OS3.0.309.0.WPYCNXM came up on slot _a in 23 s. The 03:53 marker read back byte-identical through the macOS
detour, which also covered the four ESP writes (ul234-237) and the three cold boots in between, so /data survived all of it.
The ESP was untouched by this leg, so the way back is switch-round.ps1 -To macos with the ul145 selector boot_a: that pair is exactly
what booted ul237 all afternoon.
Correction 2026-12-12 02:50: the m1211c2 PARK was a harness false positive (the console's USB dies before PSCI SYSTEM_RESET, so the handler line never arrives). See docs/results-2026-12-12-the-opt-0-line-is-not-a-park-the-console-dies-before-psci-system-reset.md. Cold-boot acceptance on ul237 is 2 graded clean + 1 mislabelled; re-run three rounds with the fixed grader.
2026-12-12 03:15: primitives cleared on the installed line (15/15 ink, 12/12 icon, mask-image fine); shot path fixed (live flip target + exit 4); cold doors c1/c2/c4/c5 PASS; widget plate shows a cached snapshot so ink proves nothing - identify the plate whose content never arrives, then the control layer over the video plane, then the 100 ms fullscreen gap.

## 2026-12-12 04:00 motion capture built; the Mac reference closed two beliefs

Mac WebKit reference (5dbe9bd9, out/shots/{ink,icon}-ref-mac.png) matches the board cell for cell, bili full max=204 ink=586 on
both, so WebKit painting is out for the invisible controls. Correction: /System/Library/PrivateFrameworks/WidgetRenderer.framework/
WidgetRenderer exists on the board at the Mac's own path, so the empty plates are not a missing renderer (12-11 was wrong).
Controls plus glyphs do reach the panel over a playing clip (red 16112 / green 16960 sampled px), but an MSE page refused all 60
shots because scanoutRead demanded flips unchanged across a 27 MB read. f79ce07f splits quiet from unchanged and adds
machdep.native_gop_display_shot_motion (gop-shot --motion, overlay-controls-check.ps1 -Motion, widget-host-check.ps1 -Motion,
source=torn); host tests green on mac-lan (gop-shot CLI + all NativeGopDisplay host tests). ul238-motion.img
13c577fcfff48cdcb0431300e40fea9e8f44bb3c3e56d40eaae7501f88c637ba from kc-ul238.bin (74aaad1d...) on the ul237 base; being installed
through the android door (logs/ul238-door.log). Next: -Motion on the MSE leg, then the plate host, then the 100 ms window.

## 2026-12-12 04:40 motion capture, three rounds deep, and what the driver said each time

ul238 (13c577fc, motion knob + source=torn) booted 04:05 with the arguments matching the record, and motion mode still
refused; so did the tool on the board until /usr/local/bin/gop-shot was replaced with the new build (the ESP never carried
it - it lives on the data volume, which also means it survives an ESP write). ul239 (0ae37b2f, DpuFlip split into sound and
quiet, plus piano-dpu-snapshot=1) was written by the maintenance fetch path in 3.5 min and hashed back byte-identical, and
motion mode still refused - but with the diagnostics on the driver named the reason, and it was never the DPU:

    reason=odd-epoch  count=51 epoch=5983/5983 bytes=0            the composed state was mid-write before the read started
    reason=final-epoch count=53 epoch=6000/6001 bytes=983040       it moved during the copy; target=boot ... flips=1665

So NativeGopDisplay's own capture epoch was the blocker, not the flip engine: a desktop that composes continuously never lets
fCapture.epoch sit still, and the shot asked it to. 3b86634d makes the motion path keep only the test that what it reads
exists (ENXIO), ignore odd/moved epochs, and copy an in-flight chunk instead of losing the frame; the DPU keeps its sound
rule. ul240-motion (base ul239, same args) is building on mac-lan as kbuild-240.log.

Side observations: the board came back on HyperOS after the ul239 write because the once-android flag was still armed, and
switch-round.ps1 -To macos brought it back (marker written, PASS, logs/switch-rounds/1212-043041-to-macos-ul239-sw1-macos.md);
`slot-retry-count:a` read 7 after that write - Android slot A is not being marked successful by these macOS boots and the
firmware's own limit has to be checked before the switch acceptance can be called safe. Upstream lenzhang/main is at
db63836a and fully merged, nothing to take.

## 2026-12-12 05:40 the round tools were blind, and fixing them changed two verdicts

`piano-fs-loop -E` never fired (`performSelector:afterDelay:` is inert here), so no round had ever read a page's
own control rects; the harness log had two writers on one path; `control-on-panel-check` read its layout file
18 s after a launch whose first timer fires at ~17 s; `overlay-controls-check` does not parse under 5.1 and passed
its motion flag where ssh would eat it. Fixed and pushed (2ef1e874, d42f2752, 88ce3953, 41bc4643, cd526600).
With those fixed, on ul241: `overlay-controls-check -Mse -Motion` PASS (bars 16112/16960 solid, glyphs 23310/22201,
MSE 23277/22159); `widget-host-check -Motion` PASS for the calendar plate, whose dates are on the panel - the stale
baseline 2367 is now 4285 and the grader should be re-baselined against a shot where the plate is covered.
The plate under it is an empty shell with a 处理完 label, `WeatherWidget`/`CalendarWidgetExtension` alive,
`-Fix` took seservice 0->1 with no change in three minutes: that is a content/timeline question, not a drawing one.
`gop-shot` now prints `allzero=1` for a torn read of an unwritten page (14 of 44 frames in ul240-ctl4).
Open: capture-vs-glass for white-on-translucent - the capture says drawn, the owner's eye says invisible; see
docs/results-2026-12-12-the-panel-checks-could-read-the-page-all-along-they-were-not-waiting-for-it.md.

## 2026-12-12 05:50 the transition gap is not the swap rule and not the GPU clock, and the reporter is suspect

Three runtime arms on ul241 (no rebuild, knobs restored): defer=2 / defer=1 / dcvs_display_bound=0. GPU went 160 MHz
to 832 MHz in the third arm and the transition got longer (966 ms against 883 ms); under defer=1 the deferred-swap
counter did not move at all. The 100 ms blank bucket survived all three, and it comes from the harness's own
CVDisplayLink buckets (0 next to 32 on a 120 Hz panel). Redo the measurement from the driver's counters
(`machdep.native_gop_cursor`, `piano_dpu_idle_state frames`) before touching `NativeGopDisplay.cpp` again.
Details and the two real findings (23.3 ms mean copy wait at defer=2 with a `pool=0/0M` GPU copy pool; idle shift
permanently `refused` under direct scanout) are in
`docs/results-2026-12-12-neither-the-swap-rule-nor-the-gpu-clock-moves-the-transition-gap.md`.

## 2026-12-12 06:30 the retry budget had one boot left, and the rounds' address came from the neighbour table

`slot-retry-count:a` read **1** with `slot-successful:a = no`: every macOS boot since the switch leg landed was spending a
retry of Android slot A, and at 0 ABL refuses the slot and waits in fastboot - the park shape. One unattended
`slot-rearm.ps1` pass refilled the budget with `--set-active=a` (1 -> 7) and wrote bit 54 of boot_a in both LUN 4 GPT
copies: 9 bytes computed to differ (entry 13's attributes plus the two CRCs, protective MBR untouched), three writes each
read back equal, `sgdisk -v` "No problems found", final `boot_a attributes 0x7f000000000000: bit 54 set`, rollback
`maint-session.py rollback slot-success-crc`. No image written; board back in macOS 06:30:33. Write-up:
`docs/results-2026-12-12-the-retry-budget-was-one-boot-from-refusing-the-slot-and-every-macos-boot-was-spending-it.md`.

Acceptance queue (3 cold boots, then two Android<->macOS rounds) runs as queue2: cold1 PASS 06:44:45
(`logs/ul242-cold1.log:43`, marker `f5e35eda...` read back, healthy console). Two tooling faults ate the first two
attempts, both fixed and pushed: the root-pipe helper opened COM6 with no marker handshake (d80e61c5), and a capture
killed by `Stop-Process` left `.busy` naming a dead pid, so the resident capture kept the ports by its own staleness rule
(6ba2080b adds the neighbour-table route - MAC `02-50-49-41-4E-*`, no port handover at all).

`gop-flip-sampler` now samples `machdep.piano_dpu_idle_state`'s cumulative `frames=` beside the driver's flips
(f1e47102): that is the DPU's own shown-frame count, so the transition gap can be measured against what the panel
presented instead of the harness's display link. Still open, unchanged from the last handoff: capture-vs-glass for
white-on-translucent, the GPU copy pool (`pool=0/0M`), and the idle shift stuck at `refused` under direct scanout.

## 2026-12-12 07:16 the acceptance legs finally ran clean: 3 cold boots, 2 full Android<->macOS round trips

Table in `docs/results-2026-12-12-three-cold-boots-and-two-android-macos-rounds-passed-and-the-retry-budget-stayed-put.md`.
Short version: cold1/2/3 PASS (shell, detached, shutdown) with the markers read back; android/macos/android/macos all PASS
with HyperOS `OS3.0.309.0.WPYCNXM` on `_a` and `sys.boot_completed=1`; the three cold markers unchanged after both round
trips; `slot a` retry 6 -> 6 across two macOS boots (the drain is gone). Person-required items unchanged: hard-reset
recovery, the in-tablet menu, touch polarity, white-on-translucent controls.

## 2026-12-12 07:30 silent transition probe: what does not work, so the next attempt starts from here

The DPU counter question (`machdep.piano_dpu_idle_state frames=` on a static desktop reads `frames=0` while
`native_gop_cursor` reads `flips=1037 swaps=130`) is still open: on an idle desktop that counter does not move, so whether
it is an idle-refresh counter or a general presented-frame counter can only be settled during motion.
`/tmp/gop-flip-sampler` (the f1e47102 build, selftest passes on the unit) is the instrument.

Tried at 07:26 without the owner present and without sound: `nohup` will not start the sampler over ssh
(`nohup: can't detach from console: No such process`), so the sampler needs its own ssh session held open (or `ssh -f` from
the host) while the harness runs in another. And `piano-fs-loop -w file:///Users/Shared/video-overlay-repro.html?pause=9000
-n 6 -p 6000 -d 60 -o ...` came back `fs: done toggles=6 entered=0 exited=0` with `gpu=?` and `pos=-1.00`: without `-F` the
harness never asks the page for its fullscreen state, and without `-P` there is no bucket scope, so nothing was measured.
`fullscreen-leg.ps1:293` is the invocation to copy (`-n N -p MS -d SEC -P -F`, plus `-C fx,fy` when element fullscreen is
what is being graded). Silent is possible: the harness's own audio is `-s` (opt in), the repro page's `<video>` is
`muted`, and its `new Audio` only appears with the `audio=` query parameter - so a page URL without `audio=` and no `-s`
plays nothing, which is what quiet hours need.

## 2026-12-12 07:37 `piano-touch-flip=0` never reached PianoTouch: it sits at 1062 of a 1101-byte ADT tail whose clip is 1023

`kern.bootargs` answers 1016 bytes ending at `piano-thermal=1`, and `grep -c 'touch-flip|dpu-snapshot|restart-failover'` over
it answers 0 - the three ADT arguments past the clip are inert, so this unit runs **flip=auto** (panel-detected), which is
exactly the shape of the 上下反了 reports. `touch-presence-check.ps1` now prints `flip=0 (at 1062 of 1101, kext clip 1023)
effective=auto`, so a round catches the difference between an ADT that looks pinned and a driver that is not pinned.
Write-up: `docs/results-2026-12-12-the-flip-and-the-snapshot-args-sit-past-the-1023-byte-clip-so-they-never-reached-a-kext.md`.
The same edit is where `piano-dpu-flip-ring=1` has to go, and `tooling/native/gop-flip-ring/` is ready for it. Next: one ADT
edit that (a) moves the load-bearing args inside the clip and (b) adds the flip pin the owner accepts plus the flip ring,
then the ESP write with marker read-back.

## 2026-12-12 07:48 correction to the 07:37 note: k27 0066 merges the ADT tail into a 4096-byte buffer, so nothing was past a clip

The driver's own lines say `flip 0 (none)` / `orientation: flip X 0, Y 0 (piano-touch-flip; panel BOE by gpio100)`, and
`flip ring: piano-dpu-flip-ring=1: machdep.piano_dpu_flip_ring registered (8192 records of 32 bytes)` - the flip is pinned and
the ring is already live on the installed set. `kern.bootargs` answers 1024 because userland wants a fixed buffer
(`piano_bootargs_policy.h:129`), which is what misled the morning reading. Write-up:
`docs/results-2026-12-12-the-arguments-past-1023-do-reach-the-kexts-the-morning-reading-was-wrong.md`. If the owner's finger says Y is
reversed, the fix is `piano-touch-flip=2` in the same property and it takes effect. First ring numbers: `latch_us` p50 5.1 ms
/ p99 8.3 ms, latch lands in the same hardware frame (mean frame delta 0.07); an idle desktop presents ~11/s, so the paused-clip
transition run measured background rather than a stall - redo it with the clip playing and separate log files.


## 2026-12-12 08:30 the WindowServer crash class has a name, and a session that is gone now comes back by itself

Ten parseable WindowServer reports, all on 2026-11-25..12-12, are the same crash: `native-metal-encode` writing through a
pointer that is not in any mapped region, inside Turnip's command stream (`tu_cs_add_entries` from `tu_CmdExecuteCommands`,
`tu_cs_alloc` from `tu_emit_input_attachments` / `CmdPushDescriptorSet`, `_platform_memmove` from
`metal2vulkan_runtime::copied`). The dylibs are upstream inputs pinned by tree hash, so this is not patchable from here.
The park after it is ours to fix, and it is fixed: `piano-session-heal` reboots the unit when the Aqua session has been
gone for 60 s, budgeted 3 per boot. Proven on ul241: killed WindowServer 08:17:22, heal at 08:23:36, desktop back
08:25:07 with console=piano and Finder up, nobody near the unit. A loginwindow restart does *not* re-run auto-login
(measured, log shows `setAtLoginwindow to 1` and no auto-login attempt), so the reboot is the heal. Write-up:
`docs/results-2026-12-12-the-windowserver-crashes-all-land-on-the-metal-encode-thread.md`. Consequence for the flip-ring
work: a crash during a fullscreen leg now costs about ninety seconds instead of the owner's evening.

## 2026-12-12 08:55 fullscreen cadence measured from the panel's side, and it disagrees with the 12-04 at-the-glass number

The flip ring during a clean fullscreen leg holds 15.5-16.5 presents/s (gap p50 58 ms, p95 133 ms, max 200 ms), an idle
desktop reads 15.7/s, and the client's CVDisplayLink reads 120/s in the same seconds with 140/83 swings around each
toggle; the `fs: profile` buckets for one enter read `31 33 10 24 21 1 22 6 26 24 19 23 1 29 25 24 21 21 0 30` - the
hitch is lumped delivery, not a lost frame budget (`fs: transition enter 1201 ms frames 144 of 144`). 12-04's
at-the-glass counter called the same pipeline 70-80 Hz, so the two instruments disagree by four times and
`piano-frametime` has to run over one leg before `NativeGopDisplay`/`PianoDpu` is touched. Write-up:
`docs/results-2026-12-12-the-flip-ring-says-fullscreen-presents-about-sixteen-a-second-and-the-transition-buckets-burst.md`.
Tooling lessons in that file: submit jobs die with `EX_CONFIG` on a root-owned output dir, `submit` respawns the harness,
and legs must write under `/Users/Shared` because `/private/tmp` does not survive the self-heal reboot.

## 2026-12-12 09:20 the flip-rate question reversed: nothing is submitting, and the submit-load probe is itself broken

The DPU cadence sampler (8.9-19.0/s) and the flip ring (8.96/s) agree over one 45 s leg, so the morning's 16/s is demand,
not a ceiling; the 61.45 Hz of 2026-11-29 was measured with `piano-frametime` submitting. `piano-frametime` no longer runs:
it blocks in `-[CAMetalLayer nextDrawable]` → `_dispatch_semaphore_wait_slow` (9/13 samples) with the GPU idle and no crash
report, so every presentation-rate number of the last two weeks is unreproducible on ul241. The probable shared cause is
`native-gop-display-frame-info`, default 0 at `NativeGopDisplay.cpp:2243` and absent from the installed ADT: the driver never
tells CoreAnimation a frame landed (`presentedTime=0` per BACKLOG B1d), and a CAMetalLayer client never gets a drawable back.
Next round is one argument: `native-gop-display-frame-info=1` through `tooling/adt/boot_args.py` → ESP write → read the
`frame info:` line → does `nextDrawable` return. Write-up:
`docs/results-2026-12-12-two-panel-counters-agree-the-low-flip-rate-is-demand-and-the-app-probe-never-gets-a-drawable.md`.
Also: the session heal fired unasked for the second time (09:11:06, desktop back 09:12), and fullscreen legs are 3-for-3 on
the WindowServer crash today.
## 2026-12-12 09:55 the frame-info round is void (it is already on), and the client stalls before the GPU, not at the glass

The installed set reports `frame info: mode 1 phase 500 us send 1` with 4285 swaps carrying their latch and 0 send errors, because
the default is `frameInfo = 1` at `NativeGopDisplay.cpp:2240` - the stale comment at `:672` is what read as "off" and is fixed
here. With the probe started as a `gui/501` LaunchAgent the display link fires and 27 of 28 ticks sit in `nextDrawable`, while
`metal2vulkan-queue-wait-0` waits 36 of 38 samples in `dw_wait_fence_locked_free` and `PianoA830` keeps the GPU asleep: the
drawables never come back because the submission never reaches the GPU. The panel meanwhile latches 1,840 new surfaces in 30 s. And
`build-turnip-a830.sh` builds both Turnip and the Metal bundle from source under our own 19-patch series, so the encode-thread crash
is patchable after all. Next: boot `ul237-flip0` (last image before the motion-snapshot line) and see if `nextDrawable` returns.
Write-up: `docs/results-2026-12-12-frame-info-is-already-on-the-panel-keeps-presenting-while-the-metal-client-starves-and-turnip-is-ours-to-patch.md`.

## 2026-12-12 10:15 the tick is not the cap: ul243-vbl is installed, native-gop-display-vbl=1 arrived, and the client link is still 33 Hz

On one boot of the probe (`--fps 60`): submitted/gpu-completed 1981/1981 with 0 errors, callbacks = submitted + 1, link-target 33.02 Hz
against ul237's 32.49, panel latches 23.24 against 23.19, and `presentedTime` still 0 on every completion. The argument is in
`kern.piano_bootargs`, so this is a measurement of the driver, not of a clipped tail - and it does not reproduce the 12-11 claim that
the idle-stopped tick was the 30 Hz cap. Write-up:
`docs/results-2026-12-12-vbl-1-reached-the-driver-and-moved-nothing-so-the-stopped-tick-is-not-the-33-hz-cap.md`. Next: give the swap
completion the latch time the driver already computes (frame info publishes it to the display, nothing passes it to the drawable), then
re-grade with the probe in the same boot. Installed set: `ul243-vbl` (ul237 base + that one inert word).

## 2026-12-12 10:40 the refused capability: WindowServer's relbuf enable fails on every boot, so no drawable ever gets a time

`NativeGopDisplay: gop-relbufinfo=1: inactive` plus `WindowServer: Display 1 relbuf info notification enable failed: 0xe00002c7`, and the
refusing term is `!fDirectEnabled` (frame info and the job path are both live). Added `GopRelbufInfo.h` (gate + named blocker) with
`native-gop-relbuf-direct=1` as the opt-in, host test 8 checks 0 failures on the Mac. Not built into a collection or run yet: the round
is `--arg native-gop-relbuf-direct=1` on the daily base, graded on `relbuf info: active`, the disappearing WindowServer refusal, and
`zero_presented_time` / link 33.02 Hz / latches 23.24 Hz. Write-up:
`docs/results-2026-12-12-windowserver-asks-for-the-release-buffer-callback-on-every-boot-and-is-refused.md`.

## 2026-12-12 11:00 ul244-relbuf is installed and it moved the numbers: 33.02 -> 37.53 Hz client link, 23.24 -> 28.61 Hz panel, `presentedTime` on 1710 of 2250 frames

`SupportRelbufInfoCb` is published (`ioreg -rc NativeGopDisplay`), WindowServer's `relbuf info notification enable failed: 0xe00002c7`
is gone from this boot, 2250 submissions and 2250 GPU completions with 0 errors, one link callback per submission, client presented
interval p50 16.667 ms. `defer` is not testable (frame info needs `kDeferAlways`), so the next word is
`native-gop-display-frame-info-phase-us`; and before the opt-in becomes a default, run the fullscreen legs and the Bilibili in/out on
this set. Write-up: `docs/results-2026-12-12-the-release-buffer-callback-with-the-direct-route-raises-the-client-link-to-37-5-hz-and-1710-of-2250-frames-now-carry-a-time.md`,
artifact row in `artifacts/ARTIFACTS.md`.

## 2026-12-12 11:20 the phase sweep is void and the rate claim is unconfirmed: the harness needs three runs and the GPU band recorded

Same build, same phase 500, one boot: 2250 submissions / 37.53 Hz / 28.61 Hz latches at 10:47, then 1266 / 21.12 / 6.82 at 11:05, and
three back-to-back runs in between spread 6% on counters but 40% on latch cadence. `machdep.piano_gpu_state` moved from
`cap=14 cap_mhz=1100 bind=top` to `cap=13 cap_mhz=1050 bind=skinband` - the skin-band governor took a notch after hours of tests.
Rules going forward: record `machdep.piano_gpu_state` per run, compare only same-band runs, three runs per arm. What survives unchanged
is the categorical one: `SupportRelbufInfoCb` published, no `enable failed` in the log, `zero_presented_time` 1981/1981 -> 540/2250.
Write-up: `docs/results-2026-12-12-three-runs-of-the-same-build-differ-40-in-latch-cadence-and-the-unit-was-thermally-banded-between-sets.md`.

## 2026-12-12 13:30 the present pacer is between the swap and its report: not defer, not the clean path, not the panel

Two files carry today's afternoon. [The release-buffer A/B](docs/results-2026-12-12-the-release-buffer-ab-stamps-forty-five-percent-of-presents-and-costs-a-third-of-the-client-link.md)
matched the callback against the same kexts (100.0% of presents unstampable without it, 50-72% with it, and a link that drops from
32-39 Hz to 21-26 Hz), so `native-gop-relbuf-direct` is refused for the daily set and `ul245-control.img` is the installed set.
[defer is not the pacer](docs/results-2026-12-12-defer-is-not-the-present-pacer-and-the-dpu-latches-120hz-while-the-link-sits-at-37hz.md)
added only the boot argument to the same kernel cache and matched the control to 1% on submissions and link, while the DPU scanned at
120.4 Hz with 89 of its 120 slots per second empty and zero underruns, refusals or failures.

Established, and the reason the next step is chosen this way: every submission becomes exactly one DPU flip request (1619 flips +
673 no-surface requests against 37.7 submissions/s), so nothing upstream is queueing; and a client asking 60 fps on the 120 Hz mode
gets 37-38, i.e. 26.5 ms per present, just over three 8.33 ms vsync periods.

Next, in this order, no ESP flash needed for the first step:

1. Give `tooling/native/piano-frametime/piano-frametime.m` a `--size WxH` so the probe can animate a small window, rebuild it on
   `mac-lan:~/Codex/tip-main`, and run a small-drawable band beside the full-screen one. If the rate climbs, the cost is per byte
   composed or copied and the direct flip path is the thing to widen; if it does not, the cost is a fixed swap-to-report round trip
   and the chase moves to `notify_swap_done_gated`'s timing. Keep the current binary beside the new one - the published bands are
   full-screen and must stay reproducible.
2. Read the 11.2/s of `toBoot` requests (DpuFlip.h:1193) beside the same window: eleven no-surface flips a second while a client is
   drawing is either the cursor plane being bounced through the flip path or a second client, and either would explain a present
   costing more than one vsync.
3. Only after those two: a leg of `daily-checks.ps1` that runs the band so a cadence change cannot ship unnoticed, and the four
   owner-present items that are still owed (touch axis, glass content, hard reset, in-tablet boot menu).

## 2026-12-12 13:45 step 1 is answered: the bytes are not the cost, so price the round trip

The small-drawable leg ran and is written up in
[the round-trip file](docs/results-2026-12-12-a-drawable-five-times-smaller-presents-no-faster-so-a-round-trip-not-a-copy.md): 3.45 MP
per present down to 0.61 MP and the rate fell 17% instead of rising, all nine runs in one band on the installed control set. So the
remaining steps are now:

1. Measure one swap end to end on the board - the request, the DPU latch, and the moment `notify_swap_done_gated` runs for that swap -
   in one 60 s window, and say which of the two gaps owns the ~30 ms. The flip ring in `tooling/native/piano-frametime/flip_ring.c`
   and the driver's existing flip timestamps are the parts to reuse; a band of these numbers belongs next to the cadence band.
2. Read the 11.2/s of `toBoot` requests beside the same window (DpuFlip.h:1193) - eleven no-surface flips a second while a client
   draws is either the cursor plane or a second client, and either can explain a present costing three vsyncs.
3. Only then decide the fix, and keep the four owner-present items (touch axis, glass content, hard reset, in-tablet menu) in view;
   the harness change means `daily-checks.ps1` should grow a band leg so a cadence change cannot ship unnoticed.

## 2026-12-12 (late) three of the open items closed, one replacement opened

The no-flash sweep, the presenter question and the presentation-time question are answered in
`docs/results-2026-12-12-the-display-link-lands-on-the-third-vsync-and-the-kext-is-not-what-waits.md` sections 5-7: no runtime knob
moved the cadence, `offered=0` is the correct state while flip mode owns the frame, and the app receives no presentation time whether
the driver sends one or not. Item 1 of the previous list (one swap timed end to end) is therefore superseded: the per-frame columns
already show the wait as a 45 ms park inside the app between `addPresentedHandler` and the next `nextDrawable`.

1. Replace the inferred park with a measured one: stamp `nextDrawable`'s return separately from the command-buffer commit in
   `tooling/native/piano-frametime/piano-frametime.m`, keep the existing columns, and add the park length to the band output.
2. The 11.2/s of `toBoot` requests (DpuFlip.h:1193) is still unread and is the only driver-side work known to happen while a client draws.
3. `daily-checks.ps1` still has no band leg, and a cadence regression between two boots is currently invisible to it.
4. Unchanged owner-present items: touch axis, glass content and transparent widgets, long-press hard reset, in-tablet boot menu.

## 2026-12-12 (later) the park is measured, and the floor is the family's

Item 1 of the list above is done and better than expected: `drawable_acquired_s` (schema 3) puts the median at 22.2 and 23.7 ms of
park against 0.3 and 0.6 ms of encode, so the wait is entirely `nextDrawable` and the driver completes at the latch, which is the
earliest safe point. Numbers, the vsync-quantised 58 ms ceiling of the `relbuf` sets, and what is left are in
`docs/results-2026-12-12-the-app-waits-two-and-three-quarter-vsyncs-for-a-drawable-and-spends-half-a-millisecond-encoding.md`.

1. Read the 11.2/s of `toBoot` requests (DpuFlip.h:1193) inside the same probe window; it is the only driver-side work known to happen
   while a client draws, and after the park result it is the only driver-side candidate left.
2. `daily-checks.ps1` still has no band leg. `presentation-band.py` now prints park p50/p95 and encode p50, so the leg can compare on
   park as well as on link, and park is the less noisy of the two at equal conditions.
3. Anything further on smoothness needs WindowServer-side evidence, not another knob: the driver path is at its floor, and the two
   notification levers tried (`relbuf-direct`, `frame_info_send`) both made the cadence worse.
4. Unchanged owner-present items: touch axis, glass content and transparent widgets, long-press hard reset, in-tablet boot menu.

## 2026-12-12 (later still) cadence gate landed, glass content measured, live page still open

1. `tooling/native/presentation-band-check.ps1` is the cadence leg, called by `daily-checks.ps1` as leg 12 unless `-NoBand`; it refuses
   to score a run whose probe window was covered, which is the failure that made the first attempt report a perfect 60 Hz.
2. The translucent calendar's day numbers and the weather widget are on the panel on this set (`out/shots/glass-dec12-before.png`,
   ink 10.00% and edge energy 152 834 on the rectangle that measured 5.48% / 22 079 on 2026-12-06), and
   `overlay-controls-check.ps1 -Fullscreen` passes with both bars and their glyphs on the panel. Only the live bilibili page is left,
   and it needs a person to say whether a faded control bar is the page's own behaviour.
3. `gop-shot` still refuses a moving scanout (`EBUSY reason=final-epoch`), which is why the `-PauseMs 0` arm of that fixture cannot be
   graded and why no machine check exists for a frame of playing video.
4. Still owed: the 11.2/s `toBoot` attribution, and the four owner-present items (touch axis, glass content confirmation, long-press
   hard reset, in-tablet boot menu).
