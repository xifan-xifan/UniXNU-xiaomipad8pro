# TASK.md - current state (2026-12-11 02:4x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, unattended Android<->macOS switching (no button presses, no
new confirmations, no new backups). Running log: HANDOFF.md, newest entries at the end. Line: `ul223-offterms` (kc `kc-ul223.bin`
`fe44a4a8...`, `k27-volgrp-ids=0`, quiet console, direct Off terms named), booted four times today with a desktop every time.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset self-heal; desktop
and full-screen video without churn; input (both touch axes and the cover touchpad, pointer cadence and axis direction); network;
audio; Data persistence.
Graded: write/read-back across a reboot (ul222 pre marker `5858ce23...` both sides); plain `shutdown -r now` self-heal into a GUI
session (console uid 501, Dock/Finder/Safari up, no SecurityAgent); the A slot holds `slot-successful:a yes` with the retry count
steady at 3, so a restart cannot park the board. Still zero: cold-boot x3, Android<->macOS x2, hard reset, input round, audio,
fullscreen video without churn.

## The question now
The display pipeline is not the bottleneck: `direct: asks 1878, off cfg 0 state 0 smmu 0 closed 197 (state ready, smmu 1, failed 0,
holds 0)` with `copies=0` and flips at 15-27/s on a 120 Hz panel. The frames are cheap and few. Whose cadence is it - WindowServer's
production, the GPU fences (`NativeGopDisplay: late boost` counts 105 waits of 3,000 us or more), or our swap-complete path? Measure
it: the DPU now prints one `PianoDpu: direct:` line per summary window, and the display side has `fallbacks` and the `quiet-*`
misses. Read `docs/results-2026-12-11-the-direct-route-answers-off-197-times-and-takes-the-base-the-rest.md` first.
Secondary, still open: the `bad 8` producer verdict closing the route twice in the first minutes (5 s cool-down each).

## Board and habit notes that still hold
Board: macOS at the desktop with a session, ssh through `mac-lan:~/Codex/pb.sh` (rescue bin on PATH) and `~/Codex/board-run.sh
<file>`; LAN 192.168.31.98:2222, per-boot link-local from `tooling/native/board-address.ps1`. Build on the Mac: `~/Codex/ul223-kext.sh`
(PianoDpu + host tests), `~/Codex/ul223-kc.sh` (kc), `~/Codex/ul223-esp.sh` (ESP image), then scp the `.img` and `.json` back and run
`esp-write-round.ps1 -ESP <name>.img -Expect <sha> -Tag <tag> -ViaFastboot`. The Mac tree is `~/Codex/tip-main`, remote `fork` = this
fork; `git fetch fork && git merge --ff-only fork/main` after pushing here. Exactly one COM5 owner; a foreground `capture-com.ps1`
silences the resident via `logs\usb-console\.busy`. Wake the panel (`caffeinate -u -t 30`) before sampling counters. Content without
a hand on the glass: `kill -9 Dock`, and `logs/ul222-anim2.sh` is the sampler. `note()` truncates at 480 bytes - long lines lose
their tail, which is why the state word never reached the console. Audio only 09:00-22:00 unless the owner is at the tablet.

## Then, in order
1. Grade the swap cadence against a real animation: HID `key cmd+r` into Safari (`tooling/native/win-hid-input.py`) or a Dock relaunch,
   sampling the DPU `direct:` line, `flips`, `fallbacks`, the GPU's `submitted`, and the `late boost` fence counter in the same window.
   Decide whose cadence it is before touching any logic; write the host cases first.
2. Then the `bad 8` producer verdict (a race with the producer, not the panel speaking).
3. Then the owner-visible faults: group alpha drawing nothing (`docs/results-2026-12-06-group-alpha-...`, re-measure the ink ladder now
   that multi-linked opens work) and the blank desktop plates (`docs/results-2026-12-07-the-three-desktop-plates-are-blocked-in-chronod-...`).
4. Then the un-run acceptance list: 3 cold boots, 2 Android<->macOS rounds, hard-reset self-heal, the pointer round with a hand on the
   cover (the touch axis flip check is a gate in `esp-write-round.ps1`), audio in the allowed window.