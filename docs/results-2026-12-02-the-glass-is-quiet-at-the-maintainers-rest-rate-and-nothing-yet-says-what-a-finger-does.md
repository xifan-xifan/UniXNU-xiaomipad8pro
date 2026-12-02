# 2026-12-02 - the glass is quiet at the maintainer's rest rate, and nothing yet says what a finger does

The owner's report this morning: 触摸还是没有 (no touch at all). Nothing here contradicts it, and nothing here yet proves it either: this note records what the driver was measurably doing while the report came in, and the one measurement that separates the two possible faults still needs a finger.

## What the installed collection says it is doing

The board runs `ul50-touchfw.img` (`f3856df8...`, kernel collection `kc-ul64-touchfw.bin` `8c05e962...`), booted 09:52. `logs/usb-console/ul50fw-first-com.log`:

- `firmware CSOT: 245760 bytes (sha256 14b30bb7...)` and `firmware BOE: 245760 bytes (sha256 b7999389...)`, both parsed - the reason `kc-ul64-touchfw` exists, since the boot before it logged `firmware CSOT: not built in` and stopped before step 7.
- `firmware: lcd-id gpio100 = 1: BOE panel`; `download 1 done: attempt 1, stage 8 (rc 0), 187128 bytes written, 107 ms`; `reset state 0xa3 (calibrated after 17 polls)`; `step 7: frames: gpio162 edges latched and polled`. `piano-touch-stage" = 7`.
- Frame health over 36 minutes: `data 1443: checksum ok 1443, bad 0, inconsistent 0`, `read errors 0`, every read on an edge, `types {3:1443}`.
- Rate at rest: 39-40 reads per 60 s = 0.65/s, and `matrix referenced, decoded 248, peak 11` before the line was cut.

That rest state is what the reference machine does: touch.md's row "Frames at rest" records ~0.5 gpio162 edges a second, frame type 3, peak delta 9-12 with nobody touching. So the controller, the bus and the decoder are in their documented resting state; the fault, if there is one, is only visible under a finger. touch.md's row "Active" gives the other half of the comparison: `79 reads/s, 79 edges/s` while a finger slides.

## Why this boot could not be graded from the console

`stats()` ends its `frames at` line with `matrix ..., decoded N, peak N; contacts N, in use N, active N; mode ... buttons ... at x,y`, and `note()` cuts a line at 400 characters. The installed collection was linked at 00:53, before `4b361796` put that tail on its own `frames live:` line, so the console stops at `matrix r...` and the contact count that would name the fault never reaches the port. That is the same truncation the 2026-12-01 note asked to fix before a round that depends on it; the fix is in the tree but not on the medium.

## Instruments that do not need a schedule

- `piano-pointer` (from `tooling/native/piano-pointer.c`, rebuilt on `mac-lan`, staged at `/Users/Shared/piano-pointer`) reads the pointer state directly: `cursor 10.0 10.0 buttons left=0 right=0 held-left=0`. Over this boot the position has never moved, so no pointer input of any kind has reached WindowServer since 09:52 - the owner's trackpad included. Its `release` mode posts the missing button-ups, which is the recovery for the stuck drag of `docs/results-2026-12-01-the-display-off-mute-put-the-pointer-in-a-drag-that-never-ended.md`.
- `tooling/native/touch-passive-watch.ps1` pairs the two counters that separate the halves: the driver's `piano-touch-frames` (so: the glass announced frames) and the cursor position from `piano-pointer watch` (did macOS move the pointer). It grades whatever the owner does anyway - rounds of 30 s, a verdict per run: `alive`, `frames-without-pointer`, `pointer-without-frames`, or `no finger seen`. `-AutoRelease` posts the button-ups when a whole round finds the left button held with the glass at rest.

## What is ruled out for this boot

The desktop is up (327 processes as `piano`, Dock/Finder/Safari running), `autoLoginUser=piano` with `/etc/kcpassword` in place, and `dscl . -authonly piano 123456` succeeds, so this is not a login window in the way. `piano-touch-display=0` is in the daily line, and the console shows `pace idle` rather than `pace display off`, so the display-off mute of 2026-12-01 is not holding the driver quiet either.

## Still to measure

1. A finger on the glass with the collection that prints `frames live:`: `peak` and `contacts` say whether the controller reports the finger at all, and the cursor's own position says whether the pointer follows.
2. `piano-touch-inject=1` on a diagnostic round, so the decoder-onwards half (tracker, gestures, HID, WindowServer) can be proven with a scripted slide while nobody is at the bench; the axis verdict stays with a real finger, as `tooling/native/acceptance-summary.ps1` already insists.
