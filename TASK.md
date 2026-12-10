# TASK.md - current state (2026-12-11 03:3x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, unattended Android<->macOS switching (no button presses, no
new confirmations, no new backups). Running log: HANDOFF.md, newest entries at the end. Line: `ul224-keeprace` (ESP
`b4a5c039...`, kc `kc-ul224.bin` `905b4e5c...`, `k27-volgrp-ids=0`, quiet console, a latched direct base kept when the producer
verdict reads 0 after the flush), written 03:03 through the fastboot door and booted into a logged-in desktop.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset self-heal; desktop
and full-screen video without churn; input (both touch axes and the cover touchpad, pointer cadence and axis direction); network;
audio; Data persistence.
Graded: write/read-back across a reboot (ul222 marker `5858ce23...` both sides, and again on every cold leg below); plain
`shutdown -r now` self-heal into a GUI session (console uid 501, Dock/Finder/Safari up, no SecurityAgent); A slot
`slot-successful:a yes` with the retry count steady at 3; `ul224-cold1` PASS (marker `72279dfa...` written before a console
`reset`, read back identical, boot epoch moved 1796929834 -> 1796929857, healthy inferred). `ul224-cold2` and `cold3` are running
in `logs/ul224-cold-chain.log`. Still zero: Android<->macOS rounds, hard reset, input round, audio, fullscreen video without churn.

## The question now
The direct route is open again - `asks 1439, off cfg 0 state 0 smmu 0 closed 48 (state ready, smmu 1, failed 0, holds 0, kept
producer races 124)`, `hits` 505 against `fallbacks` 676, 103 flips in 60 s, latch mean 1046 us against ul223's 3866 us - so the
route closure that ate every recent boot is gone. What is left in that lane is two closes by `a shadow handoff that did not latch`
(`DpuFlip.h:1474`), each costing the 5000 ms cool-down and together the whole remaining `closed 48`; both reopened on their own
(5074 ms and 32854 ms on the boot framebuffer). Grade that with its own evidence before touching the logic, and measure the
producer cadence against a real animation: `logs/ul222-anim2.sh` samples hits/plan/off/fb/flips/copies per second, and the Dock
relaunch produced nothing for 12 s, so the content source itself is the weak part of that instrument.
Secondary, still open: group alpha drawing nothing (`docs/results-2026-12-06-group-alpha-...`, re-measure the ink ladder now that
multi-linked opens work) and the blank desktop plates (`docs/results-2026-12-07-the-three-desktop-plates-are-blocked-in-chronod-...`).

## Board and habit notes that still hold
Board: macOS at the desktop with a session, ssh through `mac-lan:~/Codex/pb.sh` (rescue bin on PATH) and `cd ~/Codex &&
bash board-run.sh <file-relative-to-Codex>`; LAN 192.168.31.98:2222, per-boot link-local from `tooling/native/board-address.ps1`.
Build on the Mac: `~/Codex/ul220-kext.sh` (PianoDpu + the B1b host tests, log `~/Codex/ul224-kext.log`), `~/Codex/ul224-kc.sh`,
`~/Codex/ul224-esp.sh`, then scp the `.img` and `.json` back and run `esp-write-round.ps1 -ESP <name>.img -Expect <sha> -Tag <tag>
-ViaFastboot`, which now publishes `installed.json` from the record (the fix in `97eea945`: it was hashing the FAT boot sector).
The Mac tree is `~/Codex/tip-main`, remote `fork` = this fork; after pushing here, `git fetch fork && git merge --ff-only fork/main`
and `git checkout --` any scp'd file the merge complains about (same bytes). Exactly one COM5 owner: the `-Resident -Supervised`
capture holds it between rounds and yields to a live foreground marker; a cold round now refuses to trigger until its own capture
advertises an open port (`c338c509`). Wake the panel (`caffeinate -u -t 30`) before sampling counters. `note()` truncates at 480
bytes, which is why the summary lives on its own short line. Audio only 09:00-22:00 unless the owner is at the tablet.

## Then, in order
1. The shadow handoff that does not latch: name which flush failed and why, with a host case, before any tolerance is added.
2. The producer cadence against a real animation. The Dock relaunch is not one; build a small animation source (the board runs
   binaries built on the Mac, as `piano-wifi-join` does) and grade hits, `late boost` fence waits and flips/s inside its window.
3. The owner-visible faults: group alpha (ink ladder) and the blank desktop plates.
4. The un-run acceptance list: Android<->macOS x2 with markers (`switch-round.ps1 -To android|macos`; boot_a is
   `ul145-selector-sealed.img` `a3dd49b0`, the Android side is `retained/backups/persistent-boot-20261128-092655-v3k3hmv5/boot_a.img`
   `7c444a2d`), hard-reset self-heal, the pointer round with a hand on the cover (the touch axis flip check is a gate in
   `esp-write-round.ps1`), audio in the allowed window.
