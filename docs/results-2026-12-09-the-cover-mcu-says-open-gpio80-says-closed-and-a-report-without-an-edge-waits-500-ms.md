# 2026-12-09 - the cover MCU says the cover is open, gpio80 says closed, and a pointer report with no fresh edge waits 500 ms

The owner reported the cover touchpad pointer as laggy on the installed `ul188-contract120` (2026-12-08, `用触摸板，鼠标指针很卡`) and again on
`ul189-cursorstats`. 2026-12-08 already ruled out the panel: 930 injected relative reports cost two whole-panel copies and 168 plane moves
per 192 (`docs/results-2026-12-08-a-125-hz-pointer-costs-two-copies-in-nine-hundred-moves-while-the-trackpad-still-feels-laggy.md`). What the
cover itself does has never been measured, and these are the numbers that boot does give with nobody touching it
(`logs/usb-console/ul189-first-com.log`, the boot that started 02:44:41; counters over ssh from the same boot).

## The two cover sensors disagree, and the poll plan believes the wrong one

```
attach message: MCU connected byte 0x23 (connected bit 1; SW_TABLET_MODE 0; bit 1 1), link ok
hall: gpio80 CTL 00000001 (function 0, pull 1, input) IO 00000000: raw 0, cover closed at start (GPIO_ACTIVE_LOW)
hall: gpio80 edge-latched polls 0 (both edges, GPIO_ACTIVE_LOW; 0 accepted level changes)   (every 60 s all boot)
alive at 420 s: attached ... 293 reads, 107 edges ... irq high in 893 of 893 polls; hall closed; poll slow
idle: 145 wakeups in 60 s, irq 31 (52 active at 4 ms, 0 idle at 30 ms, 93 slow at 200 ms; the interrupt is live), now slow
```

The MCU says attached, link ok, `SW_TABLET_MODE 0`: laptop mode, the same bit Android reads as "keyboard in use". gpio80 says closed, has never
produced a level change, and is high in every poll of gpio97 - so the TLMM latch is not being handed a rising edge per report, and the plan
sits in `slow`: 200 ms between reads, with `idle` (30 ms) never entered once.

## The wait that a pointer report can be made to sit through

With `piano-keyboard-irq=1` (the default since 2026-12-01) `PollPlan::waitMs` returned `min(read-every, hall period)` = 500 ms in **every**
mode, on the model that a wait always ends on the edge and the timeout is bookkeeping. `irq high in 893 of 893 polls` is that model failing:
a report the MCU queues while the line is already high produces no rising edge, and the driver only sees it at the next timeout. A pointer
that stops for half a second mid-drag is what that reads as on the chair. `burst` (a read that returned reports) already waited 0 ms, so once
the driver is draining the MCU the link is as fast as bit-banged I2C; it is the *arrival* of the first report that is late.

## What changed, and what will decide it

- `input` (`67617089`): while reports flow (the active mode) the wait is the 4 ms poll even with the interrupt live. The at-rest modes keep
  the 500 ms bound, so the battery at rest is untouched; `keyboard_host` asserts both (`all passed (20124 I2C waits)`).
- `machdep.piano_keyboard_pointer` (same commit, read only): reports and reports handed to macOS, plus the min, median and max of the last 64
  gaps between two MCU reports in ms and how many gaps were 40 ms or more. A 20 s drag now answers the split that this whole note turns on:
  gaps of 8-16 ms sends the question to WindowServer and the composition (the animated-wallpaper cost is already on the record), gaps of
  60-200 ms keep it on this link, and gaps clustering at 500 ms means the edge is still not arriving.
- `video` (`db223f48`): `machdep.native_gop_cursor` also answers `flips`, `lossless`, `copies` and `cursor_forced`, which the flip A/B legs
  have been printing as `?` because the note that carries them reaches the capture clipped to 304 bytes.
- Built as `ul190-pointercadence`, **to be run**: the cadence needs a finger on the cover, and the owner's pose matters - with the folio
  folded behind the pad the magnet can sit over gpio80 while the keyboard is in use, which would make "closed" a correct reading and the
  `slow` poll a design answer to a pose the owner actually uses. That is the question to ask, and `piano-keyboard-hall-sim` is not an answer.
- Not changed on this evidence: the hall polarity or the `closed` semantics. `piano-keyboard-lid-drop` is 0, macOS is not told (
  `piano-keyboard-lid=0`), so what a stuck-closed lid costs today is the keyboard-wake (`keyboard wake off` in the policy line), the power
  key press ("the cover is closed: the press is ignored", `Policy.h:336`) and the 30 ms idle poll.
