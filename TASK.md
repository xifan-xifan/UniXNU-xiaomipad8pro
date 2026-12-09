# TASK.md - current state (2026-12-09 21:3x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, with unattended Android<->macOS switching
(no button presses, no new confirmations, no new backups). See HANDOFF.md for the running log.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset
self-heal; desktop and full-screen video without churn; input (both touch axes and the cover touchpad, including
pointer cadence and axis direction); network; audio; Data persistence.

## Now
1. The capped recipe exists: `K27_SERIES_CAP=89` with `K27_TREE_TOP=89` and `PIANO_K27_GPU_TIER_WC=1` builds the recipe the
   installed kernel declares instead of dragging 0090-0141 into the train. Running now on the Mac in `~/Codex/kbuild-0146`
   (`~/Codex/ul205-0089.log`, KDK tree `d7c923e9`), after two staging fixes: the 27.2 KDK needs both payloads merged
   (KernelSupport + Kernel.framework PrivateHeaders) and the baseline patches read from `~/Codex/k27-baseline-49`.
2. Kext objects need their own inputs: the four header sets went with the deleted prepared tree. `inc-hid` is re-derived from
   the 27.2 SDK into `~/Codex/kext-headers/out/x12377/inc-hid`; the recipes come from the build root. `package/PianoKeyboard`
   only includes `IOKit/...`, so `b6e2978b` can go on the board once the recipes are in place.
3. Blocked on the owner for the write path: no USB device on either host (no COM, no fastboot), so nothing can be flashed and
   the serial console is dark. Wi-Fi ssh works at 192.168.31.98:2222 through the Mac.
4. Pointer cadence: `piano-pointer sweep` moves the cursor without a hand (720/720 steps land) and `pt-flip-check.sh` /
   `pt-skip-ab.sh` read the DPU beside it. First reading: the panel scans, the DPU shows no new content, `clean_skip` changes
   nothing. Still owed: one 20 s real swipe on the cover pad while `pt-skip-ab.sh` runs, because the cover's pointer goes out
   through the multitouch route and `machdep.piano_keyboard_pointer` stays at zero there.
5. Queued: full-screen churn and the audio dropout after a few full-screen toggles; white controls and widgets rendering
   transparent; `bad 8` producer=0 (`package/PianoDpu/DpuFlip.h:1696`); disk3s1/UFS deaths.

