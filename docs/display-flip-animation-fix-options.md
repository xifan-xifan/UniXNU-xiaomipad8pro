# What a latch-heavy fullscreen animation costs, and the three ways to change it (design note, 2026-12-04)

Nothing here is installed. This is the decision the hop attribution is meant to make, written down before the code so that the
board session decides it once instead of twice.

## The shape on the panel

Two board measurements define it. `docs/results-2026-12-02-the-latch-wait-eats-half-a-period-at-120-hz-and-the-glass-is-still-quiet.md`
split a flip into four numbers on `ul68-cadence`: the clean check 250 us, the CPU's own work 250 us, the wait for the latch p50
5.75-7.0 ms with p95 8.25-9.25 ms, and the arrival of the next surface p50 2.75-3.75 ms with p95 up to 32 ms. One period at
119.997 Hz is 8.33 ms, so the wait is paid in whole periods and nothing on the CPU is slow.
`docs/results-2026-12-04-the-flip-path-latches-two-thirds-of-the-vsyncs-and-the-copy-path-halves-again.md` then found the callback
gaps repeating on a five-callback 50 ms pattern (8.3, 8.3, 14.1, 19.2 - two of every three vsyncs) with the copy path at half the
flip path's rate, and `logs/ul102jank1-fsleg.log` shows the client's own display-link median holding 120 Hz straight through the
fullscreen toggles. So: the compositor produces frames at rate, the panel receives a shifting two-thirds of them, and the animation
is where that shows up.

## What the code does

`flip::flushTo()` (package/PianoDpu/DpuFlip.h, program/waitLatch/vsyncOn-vsyncOff around lines 310-385) is serial: it enables the
vsync wake-up, writes the pipe addresses and the `CTL_FLUSH` mask, and then blocks polling the flush bits until the hardware has
latched them - waking on the vsync interrupt in slices of at most 10 ms. Nothing else can be programmed while it sits there, and
WindowServer has three backing surfaces in flip mode against six in copy mode. A flush written just after a vsync therefore waits
a full period, the next flush is written just after the vsync that follows, and any slip over the margin costs a second period.
That is the 2-of-3 pattern, and it is a property of the flip path rather than of any one animation.

## The three options, and what each would cost

1. **Drain the queue inside one wait.** After a latch is observed, re-program immediately if a newer target is already queued,
   instead of returning and letting it arrive as a fresh call. The counter for how often that happens already exists and is
   printed (`fBehind`: "N times a newer swap was queued behind the one waiting"), so the headroom is measurable before any code
   is written. It keeps every completion rule intact: nothing is reported done before its latch. This is the only option that is
   a pure scheduling change.
2. **More surfaces in flip mode.** Three surfaces leave nothing to overlap with, and copy mode's six is the existence proof that
   the number matters. Raising it touches the IOMFB surface count, the memory budget the GPU pool is already near (the 2026-11-30
   loop hit the pool wall at 1280 MB) and the underrun accounting, so it is a real change rather than a knob.
3. **Complete the swap before the latch.** Ruled out by history: `docs/results-2026-11-11` and the NativeGopDisplay fix of
   2026-11-12 removed exactly this class of bug ("a swap completed while its replaced surface was still being copied"). Reporting
   a completion early would trade the measured choppiness for the invisible corruption that took weeks to chase down.

## The decision rule for the next board session

Run `tooling/native/cadence-ladder.ps1 -Churn` on the installed set and read, in order: does the `flip latched` hop own the most
time; is `fBehind` above zero in the deferred-swaps line; does either live setting (`clean_skip`, `flip_lossless`) change the
panel's presentations per second. If the hop is the latch and `fBehind` is above zero, option 1 has measured headroom and gets
prototyped behind a boot argument so `cadence-ladder -Churn` can A/B it against the installed behaviour on the same build; only a
measured gain over the S1 stage earns it a place in the daily set, and it goes in as its own set with its own acceptance record -
not folded into ul105, which is locked and mid-acceptance.
