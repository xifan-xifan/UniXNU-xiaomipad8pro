# TASK.md - current state (2026-12-09 20:1x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, with unattended Android<->macOS switching
(no button presses, no new confirmations, no new backups). See HANDOFF.md for the running log.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset
self-heal; desktop and full-screen video without churn; input (both touch axes and the cover touchpad, including
pointer cadence and axis direction); network; audio; Data persistence.

## Now
1. `b6e2978b` fixes the cover pointer cadence (a closed hall reading no longer slows the poll unless it gates input).
   Built, host-tested, to be run.
2. ul206 rebuilds k273 native from a clean tree with the recipe the flashed kernel came from
   (`PIANO_K27_GPU_TIER_WC=1`, `K27_TREE_TOP=89`): Mac `~/Codex/ul206.log`. The kernel gate must then read the whole
   series present, because ul202-ul204 only restaged the ESP over ul188's macOS.
3. Blocked on the owner for the write path: no USB device on either host (no COM, no fastboot), so nothing can be
   flashed and the serial console is dark. Wi-Fi ssh works at 192.168.31.98:2222 through the Mac.
4. Queued: full-screen churn and the audio dropout after a few full-screen toggles; white controls and widgets
   rendering transparent; `bad 8` producer=0 (`package/PianoDpu/DpuFlip.h:1696`); disk3s1/UFS deaths.
