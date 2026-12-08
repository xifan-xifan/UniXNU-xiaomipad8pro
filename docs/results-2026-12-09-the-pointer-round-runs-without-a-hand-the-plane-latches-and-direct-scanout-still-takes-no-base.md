# 2026-12-09 - the pointer round runs without a hand, the plane latches, and direct scanout still takes no base

## The set this was measured on

`ul193-inject.img` (sha256 `273b13d7be19562641df32953ae603848adc770e1c8a14d936f6b9807529f817`, KC `165690926801bd24`, ADT `f090e5e3`)
was staged at `mac-lan:~/Codex/stage-ul193.sh` from `ul188-contract120`, written at 05:48 and proved by its first boot
(`logs/ul193-flash.log`: `phase 5`, `shot: source=flip format=&BGA`). It carries **no** `native-gop-display-timed-present`: ul192 added it and
measured nothing (below), so the line went back to the base. It does carry `piano-touch-inject=1`, which `check-daily-args.py` arms as
TEST ONLY: this set is for pointer and cursor diagnostics, and no acceptance record may be graded on it.

## ul191 and ul192 measured the same configuration twice

Both were written with one argument in the ADT tail and both came back "no change":

- ul191-defer0 (written 05:01, first boot 05:03 `live args: MATCH`): the churn's S3 stage read `glass 326 presentations = 14.27 Hz`,
  against the 327 that was already the baseline (`logs/ul191cad.out`).
- ul192-notimed (written 05:09, first boot 05:12 `live args: MATCH`): S1 as installed `343 presentations = 14.88 Hz`, transition p50
  792 ms against 783/766 ms; S2 with every frame copied is 0 Hz as always (`logs/ul192cad.out`).

`native-gop-display-defer` and `native-gop-display-timed-present` therefore stay at their driver defaults.

## A tail argument is live but invisible in `kern.bootargs`

For both sets the record's `macos` line is 744 characters and the live `kern.bootargs` is 1018 - it stops at
`piano-wifi-iova=1`, because DarwinBoot passes at most 1023 bytes. The added word sits in the ADT's
`/chosen/piano-boot-args-macos` (1261 bytes, `native-gop-display-timed-present=0` is its last word) and reaches the kext through the
long-args merge, not through `kern.bootargs`. Proved on this boot: `machdep.piano_touch_inject` answers while
`sysctl -n kern.bootargs | grep timed` finds nothing. Two consequences: `live-args-match.py` saying MATCH proves only the record's line,
and a `--arg` that changes nothing must be read from the sysctl or the driver's own line, never from `kern.bootargs`.

## The pointer needs no finger, and the quiet counters were never an input failure

The pointer is driven over the gadget's HID function, which is **COM7** here (`tooling/native/win-hid-input.py`,
`package/PianoDwc3/HidInput.h`). Sent to COM5 the same lines are read by the kernel monitor as
`unknown command: P 0 10 8 (help lists them)`, so a round pointed at the console port moves nothing and looks like dead input.
The round on COM7 got `ok 232`, and `tooling/native/cursor-plane-round.ps1` then read 168 pointer moves on the panel plane
(`logs/ul193cp7.out`).

That is why the three sample windows of `machdep.piano_keyboard_pointer reports=0`, `machdep.piano_touch_native downs=0` and
`machdep.piano_touch_mt frames=0` (05:27, 05:31, 05:36 - `logs/pointer-lag-1209-053129.log`, `logs/ul192-input.out`) are not a regression:
they count the cover MCU and the glass, and neither was touched. `PianoKeyboard: alive at 1320 s: ... MCU running ... attaches 1` and
`PianoTouch: frames at 1345 s: 119 reads/s ... checksum ok 161401 ... contacts 0` say both links are up and idle.

## What the pointer costs, on the installed set

`cursor-plane-round.ps1 -Tag ul193cp7 -Moves 6 -Steps 16 -Port COM7`, 232 HID reports in about two seconds:

    after: hits=0 fallbacks=4770 cursor=431 quiet-glyph-off-stage=22 quiet-overlay-damage=409
    flip after: 4156 swaps flipped (no copy, ...), 21 copied (a cursor was on the panel)
    pointer moved 168 on the panel plane, direct hits +0, glyph-off-stage +0
    refusals now: latch=1,route-bonded=20
    VERDICT: PARTIAL - the plane latches but direct scanout still takes no base

The registry side is right, verified on the live board: `IOMFBNumLayers = {"MaxNumLayers"=2}` and
`IOMFBRGBSupportsCursorOnSCLregionKey = Yes`, so WindowServer does give the pointer a layer of its own and the glyph reaches the DPU plane.
`machdep.piano_dpu_direct_scanout` reads `hits=0 fallbacks=5063 ... format=4632 cursor=431`: the term that refuses the base is the layout
term of the morning note (compression type 2), not the cursor.

## What this rules out for the lag

Copies are not it (21 of 4156 swaps); the timed-present estimate is not it; the layer publication is not it; a stopped cover or glass is
not it. What is left, and what the pointer still pays, is the latched-flip interval of 16.75 ms - two frames at a panel latching 120 Hz -
and the design note's option 1 is already in the code (`swap_begin_gated()` runs at `NativeGopDisplay.cpp:4216` right after a deferred
swap completes), so `fBehind` (20, 61 and 8 per 60 s window, with deferred swaps completing 8.4-11.7 ms after being programmed) counts
waits on the copy thread rather than a missing drain. The next lever is the depth of the flip pipeline, which is the design note's option 2.
