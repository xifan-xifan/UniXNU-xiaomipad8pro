# TASK.md - current state (2026-12-09 21:3x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, with unattended Android<->macOS switching
(no button presses, no new confirmations, no new backups). See HANDOFF.md for the running log.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset
self-heal; desktop and full-screen video without churn; input (both touch axes and the cover touchpad, including
pointer cadence and axis direction); network; audio; Data persistence.

## Now
1. A clean train now yields a kernel: kbuild-0148 (armcpu applied) `bf127d4dd508efd0b20f...` and kbuild-0149 (`K27_ARMCPU_SERIES=0`,
   the recipe the installed kernel declares) `71424d21b80f46baf709...`, both `exit=0` with two layout passes recorded. Nothing booted.
2. Kext inputs: `tooling/ci/stage-kext-headers.sh` stages the kernel-variant `inc-hid` (the SDK's IOKit.framework copy is the user
   header and cannot compile a kext); PianoKeyboard builds green against it plus kbuild-0148's recipes. Do not flash a set that mixes
   these objects with the installed ones until the IOHIDDevice view is compared - see
   docs/results-2026-12-09-the-kext-header-set-has-to-be-the-kernels-own-copy.md.
3. Blocked on hardware, not on code: no USB device on either host (no COM, no fastboot) and the tablet is off the network, so nothing
   can be flashed and no sysctl can be read. Next flash target is kbuild-0149's KC through tooling/native/ul205-stage-esp.sh.
4. Pointer/trackpad lag is a presentation-path problem, not a cover problem: `native_gop_gpu_presenter` reads `offered=0 gpu_frames=0
   no_client=14`, direct scanout stops at `Reason::lease`, so every frame is copied by CPU into the GOP framebuffer. See
   docs/results-2026-12-09-one-boot-argument-removed-9252-format-refusals-...-md.
5. Queued: full-screen toggle animation jank and the audio dropout after a few toggles; white controls and desktop widgets transparent
   (`package/PianoDpu/DpuFlip.h:1696` `bad 8` producer=0); `daily-checks.ps1` leg 4d MT misread (`reports=0` on the MT route is normal);
   disk3s1/UFS deaths.