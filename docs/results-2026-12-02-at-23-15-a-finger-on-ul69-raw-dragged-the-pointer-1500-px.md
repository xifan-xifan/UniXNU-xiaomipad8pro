# 2026-12-02 23:15 and 23:37: a finger on `ul69-raw` reaches the matrix, and macOS gets clicks and drags

The glass has been quiet for the whole native line (17,477 frames with a peak of 10 while the owner pressed it, `piano-touch-peak`
never above 11). On `ul69-raw` it is not: the controller's own plane moved by **about 1000 counts** and the driver turned that into
gestures. Two independent windows, one per boot.

Boot of 13:18 (`logs/usb-console/ul69raw-finger01-com.log`, uptime 35,741 s = 23:15):

```
PianoTouch: frames live: matrix referenced, decoded 670175, peak 9; contacts 15, in use 0, active 0; mode idle buttons 0 at 2247,44
PianoTouch: gestures at 35741 s: 5 taps, 1 right clicks, 3 drags, 0 scrolls, 1 pinches, 0 cancelled; contacts 15 (0 palms, 0 palm
  points, 0 without a slot), 4 merged peaks; 432 reports sent, 0 failed; CPU latency holds 5
PianoTouch: gesture: drag, left button down (173 ms after the touch)
```

Boot of 23:25 (`logs/usb-console/ul69raw-finger09-com.log`, uptime 745 s = 23:37), where the frame-by-frame reading is visible:

```
PianoTouch: frames live: matrix referenced, decoded 14963, peak 984; contacts 5, in use 1, active 1; mode drag buttons 1 at 1447,1227
PianoTouch: gestures at 745 s: 1 taps, 0 right clicks, 3 drags, 0 scrolls, 0 pinches, 0 cancelled; contacts 5 (0 palms, 0 palm
  points, 0 without a slot), 0 merged peaks; 562 reports sent
PianoTouch: gesture: drag ends after 3466 ms, 1500 px from its start
```

`touch-raw-envelope` grades the same two windows without being told anything: `widest delta 1027 ... MOVED` and `widest delta 1003
... MOVED`, against `-14..+14` in every quiet minute bin before and after. A touch at `peak 984` is the amplitude a Novatek matrix
is supposed to give, so the idle 10 was never a sensitivity problem.

## What changed between `ul68-cadence` and `ul69-raw`

Two things, and the attribution is still open: the kernel collection was rebuilt from `fork/main` (the collection in `ul65net`
through `ul68-cadence` predates that), and `piano-touch-inject=1` came off the line, because a synthetic slide has no business in a
round that judges the glass. Nothing else moved: same base entry, same seed `b2583ea517732505`, same store window, `piano-touch-mode=1`
kept. Which of the two unblocked the glass is worth knowing (it decides whether an injected slide can mask a real finger), so the
next round that touches the line should re-add one word at a time rather than both.

## The reset in between, and what it was not

The console died at 23:15:18 - `CLOSED COM5/6/7`, then `open failed ... Could not find file 'COM5'` for ten minutes - and the board
came back at 23:25:28 with `reset-reason: previous boot invalid (unknown reset cause)` and
`piano-boot-guard: SDAM restart reason 0x00 -> 0x04`. No panic report exists for it (`/Library/Logs/DiagnosticReports` newest is
2026-12-01), the boot guard's milestone (exec of launchd) had been reached at 1 s, and the USB function disappearing for a whole
ten minutes is what a powered-off board looks like, not what a PSCI reset into ABL looks like. Read together with the owner being
at the tablet: a power-key cycle, not a crash. Worth recording because the *first* thing the owner saw the finger do was followed by
the board being off, and that coincidence should not be mistaken for cause.

## Open, and it is the owner's eyes, not ours

`mode drag buttons 1 at 1447,1227` proves coordinates are being delivered; whether they land where the finger is, and in which
direction Y runs, is the axis question the checklist carries (`piano-touch-flip=2`, `PIANO_TOUCH_INVERT_Y` for this unit). A slow
bottom-to-top drag and a slow left-to-right drag, with the owner saying which way the cursor went, is the whole test.

## The axis, graded by the owner's hand (`piano-touch-flip=2`, so Y reversed on this BOE unit)

Asked at 23:43 whether the cursor follows and which way it goes, the owner's answer was **光标跟、方向对** - the cursor follows the
finger and both directions are right. Recorded as `logs/touch-axis-ul69raw-finger.json` with `method: owner-hand` (this is not the
`cursor-report` probe: that one needs a cursor rectangle in the driver's log and has been `inconclusive` all along, because the
slides it slides are synthetic and never reached the glass). The console of the same boot backs it up: `mode drag buttons 1 at
1447,1227`, `gesture: drag ends after 3466 ms, 1500 px from its start`, `562 reports sent` with 0 failures.

That makes `piano-touch-flip=2` the measured-good setting for this unit, which is exactly what the guard in `esp-write-round.ps1`
compares a new image against: an ESP that moves the knob away from 2 without `-AllowTouchFlip` is now refused rather than flashed.
The four times the reversed Y went back onto the board all happened while no measured-good verdict existed to compare with.
