# Flip mode already counts the thing the owner describes, and one sysctl separates it from the copier

Two complaints from the owner's bilibili session of 2026-12-04 stay open: the player's white controls arrive as nothing
until the pointer is moved onto them, and the fullscreen transition's animation is choppy while the same pointer drags the
screen through a few flashing pictures. The glass explanation was answered in
`docs/results-2026-12-04-the-page-asks-for-0-8-white-with-no-backdrop-filter-and-our-own-mute-latch-never-lets-go.md` (the page
draws no system material at all), the alpha ramp cannot make 0.8 white look like nothing, and the damage arm (`ul109-damage0`)
is queued. This file adds the one explanation that predicts *both* complaints at once, and the arm that reads it without a
reflash.

## 1. The driver turns a flip into a copy while a cursor is on the panel, and counts how often it does

`package/NativeGopDisplay/NativeGopDisplay.cpp:14` states the rule, `:1021-1028` turns it on (flip mode is the default once
`piano-dpu=2` meets `piano-dpu-flip=4`, which is what this unit boots with), and `:2325` counts the exceptions in `fFlipCopies`:

    flip mode: N swaps flipped (no copy, no refresh copies; M '&BGA' plane 0), K copied (PianoDpu refused them,
    is not serving, or a cursor was on the panel: C)

A flip hands WindowServer's surface to the DPU and nothing is composed here. A copy composes the panel in this driver - the
whole surface when `native-gop-display-damage` allows it, otherwise the plan's rectangles. So the panel's contents depend on
which path carried the frame, and the path depends on where the pointer is. A control that one path paints and the other does
not reads from the chair exactly as reported: invisible while nothing is over it, present the moment the pointer is over it.
The same switch, flipping back and forth while the pointer moves, is also a flicker whose pictures are the two frames that
disagree - which is what the owner described while dragging, and what stopped when the pointer came to rest.

## 2. One boot, both paths, no new image

`machdep.native_gop_flip_lossless` (registered at `:693`, seeded from `native-gop-display-flip-lossless=1`, which is this unit's
boot line) moves `'&BGA'` frames between PianoDpu and the copier at run time. Since WindowServer's framebuffers on 27.3 *are*
`'&BGA'`, writing 0 puts every ordinary frame through the copier and writing 1 puts them back through the flip. That is the whole
A/B, so nothing was built for it: no `ul110-flip0` image, no kc, no trust cache, and the arms share the boot, the page, the
player state and the clock.

* `tooling/native/control-on-panel-check.ps1` takes `-FlipLossless 0|1`, refuses the arm when the sysctl is absent (a boot that
  is not in flip mode measures nothing, and the ul49 defer arm is the lesson), prints `flip counters at the start:` and
  `flip counters at the end:` from the boot's own flip line, and puts the value back on every way out of the leg.
* `tooling/native/daily-checks.ps1 -FlipAB` runs the real page in element fullscreen twice, flipped then copied, and prints one
  line per arm: `flip A/B (flipped): PASS | <the driver's own flip line>`.
* `tooling/native/acceptance-summary.ps1` rows it as `the page raises its own bar on the panel, flipped and copied`. Correct
  pixels cannot depend on which path carried them, so both arms passing is the row; a flip arm that fails while the copy arm
  passes names the flip path as the one losing the bar, and the other way round names the copier.
* `tooling/native/overnight-suite.ps1` asks for `-FlipAB` alongside the other daily instruments, so nobody has to remember it.
* `tooling/native/tests/test-flip-arm.ps1` pins the three strings the parts share and feeds the verdict the six readings it can
  get, including one arm only and no arms at all.

One defect found while wiring this: `daily-checks.ps1` read the ramp verdict from `'logs' + $rTag + '-pulse.log'`, which is a file
in the working directory rather than in `logs\`, so the row `a control shows the alpha the page asked for` could never have found
its evidence. Fixed in the same commit, and it explains why that row has been reported as missing rather than as failing.

## 3. What still has to be read on the unit

Nothing here was measured on the tablet - the unit is parked below every user-space channel (2222 closed, `adb` and `fastboot`
empty, the USB user pipe silent, and the console transport itself silent since 18:33 while `ping` still answers, which says the
kernel is up and everything above it is not). The arm is queued in the unattended suite; its verdict, not this reasoning, is what
will be written into `docs/results-*.md` as a result.
