# Touch is published and silent on this boot, and the axis is set by an explicit boot argument

Date: 2026-12-12, board `7ccdd855`, boot up 1:21 at the time of reading. Read-only sysctl reads, no arm, no flash.

## 1 What the driver says with nobody touching the panel

    machdep.piano_touch_native: native=1 published=1 driver=IOHIDEventDriver on=1 want=-1 axes=panel displayintegrated=1 builtin=1
        collection=1 reports=0 errors=0 downs=0 ups=0 cancels=0 palms=0 maxfingers=0 irq_events=0 irq_live=1 irq_storm=1
    machdep.piano_touch_mt:     mt=1 published=1 driver=AppleMultitouchHIDEventDriverV2 amd=1 gets=5 sets=3 unknown=0
        by=00:1,01:2,02:0,d1:0,d3:0,d0:0,a1:0,d9:0,7f:0,c8:1,db:1,other=0 surface=23680x23680 frames=0 gestures=0 pointer=0

Both services published, the MT side has read its device information (`c8:1`, `db:1`), and nothing has arrived since: no reports, no
frames, no IRQ events. An untouched controller is silent, so this boot is consistent with both a healthy panel nobody touched and a
panel that stopped talking, and the counters cannot tell them apart. That is the same limit the owner's report hits - it worked, then
it did not - so the check has to be a finger, and the counters above are what to read before and after one swipe: `reports` and
`frames` rising is a live panel, `irq_events` rising with `frames` flat is a controller that interrupts but is not read.

## 2 The axis is not being decided by the panel

`kern.piano_bootargs` carries `piano-touch-flip=0`. `TouchMatrix.h:537` makes that an explicit override (bit 0 X, bit 1 Y), and
`package/PianoTouch/tests/touch_host.cpp:897` is the host test for the consequence: an explicit `piano-touch-flip=0` wins over the
build's `PIANO_TOUCH_INVERT_Y` override and over the calibration's `invert_y`. The default is `auto`, which follows the panel
(`piano-touch-flip=B`: BOE as the processor gives it, CSOT Y reversed).

The owner has reported the Y axis reversed on this install more than once, and the current set is exactly the configuration that
disables the panel's own answer. So the axis report and the boot argument agree, and the candidate fix is a one-word boot-argument
change (`piano-touch-flip=0` to `auto`, or `=2` to reverse Y by hand) rather than new code. It is not applied here: a boot-argument
change means a new image, and the axis has to be judged by a finger, which is the owed owner-present check
(`tooling/native/touch-presence-check.ps1 -ExpectFlip`).

## 3 What a person at the panel has to answer, in order

1. Does one swipe produce anything at all: `machdep.piano_touch_native` `reports` and `machdep.piano_touch_mt` `frames` before and
   after.
2. If yes: does a drag follow the finger up and down, and left to right.
3. Only then the arm: `auto` on the next install set, and the same two answers again.
