# TASK.md - current state (2026-12-09 21:3x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, with unattended Android<->macOS switching
(no button presses, no new confirmations, no new backups). See HANDOFF.md for the running log.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset
self-heal; desktop and full-screen video without churn; input (both touch axes and the cover touchpad, including
pointer cadence and axis direction); network; audio; Data persistence.

## Now
1. A clean train reaches 0130: `K27_TREE_TOP=130 K27_SERIES_CAP=130` with `patches/armcpu` on (a train above 0089 cannot link
   without it) produced `~/Codex/kbuild-0153/k273-native-wc-0130-cap0130` kernel `1ceae75ff82ca0739f345ffccaba857a...`, `exit=0`.
   Ten native kexts link against it with 0 problem slots. See
   docs/results-2026-12-10-the-clean-train-to-0130-needs-the-armcpu-series-and-one-held-flip-no-longer-closes-the-direct-route.md.
2. The KC stops at `PianoNullEthernet: unresolved symbol __ZN19IONetworkController29_RESERVEDIONetworkController5Ev`, measured to
   the slot: the staged 27.2 `IOKit/network` header reserves slots 2-5 of `IONetworkController` and the pinned 27.3 base answers
   those four with real methods (its padding starts at 8). Every other inherited class matches the base. `tooling/kc/check-vtable-
   padding.py` now fails on that before a compile; what is needed is a 27.3 network header set (the KDK and the pinned xnu tree
   carry no families), after which the network objects must be recompiled, not just relinked.
3. A held direct flip used to close the route for the rest of the boot (`dpu-off` past 7,500 on ul202, every later frame copied
   by CPU, the pointer among them). `closeDirect()`/`directReopen()` make the closure expire; host tests green, not run yet.
4. The tablet: reachable only through the Mac (`ssh -i retained/backups/usb-dev-key/dev2 -p 2222 -J mac-lan root@192.168.31.98`;
   a direct connection from Windows times out), and it went dark mid-session with `piano-display-power = No` after the cover
   read closed. Touch is muted while dark and does not wake the panel, `caffeinate -u` did not light it, and the Wi-Fi then
   dropped, so nothing could be measured after that. The pointer cadence and both touch axes still have to be graded on glass.
5. Queued: full-screen toggle animation jank and the audio dropout after a few toggles; white controls and desktop widgets
   transparent (`bad 8` producer=0 at the direct hold); `daily-checks.ps1` leg 4d MT misread; disk3s1/UFS deaths.
