# TASK.md - current state (2026-12-11 02:1x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, unattended Android<->macOS switching (no button presses, no
new confirmations, no new backups). Running log: HANDOFF.md, newest entries at the end. Line: `ul222-quietconsole` (kc `kc-ul220.bin`
`63edba25...`, `k27-volgrp-ids=0`, no union trace), three boots deep.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset self-heal; desktop
and full-screen video without churn; input (both touch axes and the cover touchpad, pointer cadence and axis direction); network;
audio; Data persistence. Graded so far: write/read-back across a reboot (ul222, `5858ce23...` both sides) and two cold boots that
reached the desktop. The rest is still zero.

## The bug now
Frames reach the panel zero-copy (`copies=0`, 1,712 flips in one idle 60 s window, panel 120 Hz live), but WindowServer hands over
almost nothing: a Dock relaunch produced 11 frames in 12 s, `hits` 3 against `fallbacks` 3,886 all boot, and `PianoA830` shows
`GPU SLP submitted=0` through the same window. `NativeGopDisplay: late boost` counts 105 fence waits of 3,000 us or more. The refusal
counters do not name themselves: `dpu-off=3573`, `dpu-plan=14` with no note from `requestDirect()` and the route never closed
(`toBoot` 8, no hold). Read `docs/results-2026-12-11-a-quiet-console-still-names-no-plan-refusal-and-the-marker-crossed-a-boot-for-the-first-time.md`.

## Board and habit notes that still hold
Board: macOS at the desktop, ssh through `mac-lan:~/Codex/pb.sh` (rescue bin on PATH) and `~/Codex/board-run.sh <script>`; LAN
192.168.31.98:2222, link-local address per boot from `tooling/native/board-address.ps1`. Exactly one COM5 owner at a time; a
foreground `capture-com.ps1` silences the resident through `logs\usb-console\.busy`. Wake the panel (`caffeinate -u -t 30`) before
sampling counters, or the DPU answers from a blanked panel. Content animation without a hand on the glass: `kill -9 Dock`; HID from
Windows is `tooling/native/win-hid-input.py` (`key cmd+r` into Safari is the other candidate). Audio only 09:00-22:00 unless the
owner is at the tablet.

## Slot bookkeeping
`slot-successful:a no` spends one `slot-retry-count:a` per macOS boot; ABL parks in fastboot at zero and then refuses every
`fastboot boot` with Load Error. Flashing the ESP does not refill the budget; `--set-active=a` does. `slot-rearm.ps1`
(`slot-success-crc`, 420 s maintenance shell wait) is the fix and its result belongs in the next HANDOFF entry.

## Then, in order
1. Grade `slot-success-crc`: `slot-rearm.ps1 -CheckOnly` must read `slot-successful:a yes` and a plain `shutdown -r now` must come
   back by itself with the retry count unmoved. That unlocks the self-heal and cold-boot items.
2. Find why the display barely asks for a direct base (`fallbacks` 3,886 vs `hits` 3) and why `dpu-off` answers with the route open:
   the state test in `requestDirect()` plus the display's admission in `package/NativeGopDisplay/GopDirectScanout.h`. Host cases first.
3. Measure the swap cadence against a real content animation (Safari reload over HID + `gop-shot`), then the fence waits over 3 ms.
4. The two standing owner-visible faults: group alpha drawing nothing (`docs/results-2026-12-06-group-alpha-...`, re-measure the ink
   ladder now that multi-linked opens work) and the blank desktop plates (`docs/results-2026-12-07-the-three-desktop-plates-are-blocked-in-chronod-...`).
5. Then the un-run acceptance list: 3 cold boots, 2 Android<->macOS rounds, hard-reset self-heal, pointer round with a hand on the cover.