# Flip mode releases a surface while the panel is still scanning it

Found while looking for the mechanism behind the pointer-drag flicker
(`docs/results-2026-12-03-dragging-the-pointer-flickers-and-every-swap-of-this-boot-was-a-direct-flip.md`,
`docs/results-2026-12-04-the-flicker-is-a-state-and-a-posted-drag-never-reaches-windowserver.md`). Written up as a
design note, **not implemented**: the flicker is intermittent and must be caught red-handed before a change to the
completion contract is worth flashing.

## The contract, as the code actually keeps it

A swap completes from the work loop, in `jobDoneAction`, once its own job is done
(`native-gop-display-defer=2`, the only value flip mode uses). In flip mode the job is the flip, and a flip does not
return until the DPU has latched it: `DpuFlip.cpp:382-389` programs `CTL_FLUSH` with the vsync interrupt armed and
comments "current follows only a latch", `DpuFlip.h:357` `waitLatch()`, and `cfg.latchMs` (default 50 ms) is the
timeout on that wait. So the sequence for a swap of surface B while A is on the panel is:

    flush B -> INTF1 vsync -> latch: current = B -> dpuFlip() returns kPianoDpuFlipShown
    -> the job is done -> jobDoneAction completes B's swap

`docs/drivers/native-gop-display.md` §5a is explicit that this is the intended reading - "Flip mode has always used
`=2` (the surface it replaces is free once the new one latched)" - and that sentence is about **A**, the surface B
replaced. Freeing A at that moment is right. What the same completion also tells WindowServer is that **B's** swap
is finished, and WindowServer's recycler then treats B as drawable again while `current` is B: the panel reads B out
of memory for the whole rest of that frame period and every following period until something replaces it.

In the copy path none of this matters: WindowServer's surface is only ever read by the copy thread, and what the
panel scans is our own backing store. In flip mode the scanned memory *is* WindowServer's surface. A surface that
is written while it is being scanned shows up as a band of new-frame pixels inside the old frame, and when
WindowServer is cycling a small pool fast the same few surfaces alternate in and out of that state - which matches
both reports from the owner: strobing while the pointer is dragged, and "a stretch of frames keeps repeating".

## Why this is only a hypothesis, and what would confirm it

Nothing measured tonight reproduces it: on the flickering boot the counters were clean (38,953 flips against 1
copy, 0 dropped, 0 stalled ticks, no `flip refused`), which is what the code would show whether or not
WindowServer wrote into a displayed surface, because from our side the flip is simply the next flip. Two things
would move it from hypothesis to fact:

1. Catch a transient still. `tooling/native/panel-drag-shots.ps1 -NoDrag` takes scanout stills through
   `gop-shot` while the pointer moves, and `tooling/native/panel-shot-diff.ps1` reports the bounding box of the
   difference. Two stills of a *still* desktop must diff to zero; a difference that covers the whole panel, or a
   band outside the rows the pointer swept, is a frame the panel showed half-drawn. Pointer motion has to come
   from a finger (a CGEvent drag posted over ssh never reaches WindowServer: before/after stills diff to 0), or
   from `piano-touch-inject=1`.

`tooling/native/flicker-catch.ps1` now plays that motion itself: it drives back-and-forth slides through `machdep.piano_touch_inject` on a boot that carries the argument, runs `panel-drag-shots.ps1 -NoDrag` over them in both stages, and prints the worst idle and drag-pair difference as a share of the panel. Steps 1 and 2 therefore need no eyes on the glass, only a diagnostic line with `piano-touch-inject=1`.
2. Cross-check the copy path, which is immune for the reason above: `machdep.native_gop_flip_lossless=0` makes
   every frame a copy, live, no reflash. If the flicker is gone in that stage and back when it is restored to 1,
   the flip path owns it. This is stage S3 of `tooling/native/display-flip-ladder.ps1`.

## The change, when it is ready

Complete a flip's swap when the *next* latch replaces it, not at its own latch: keep the swap pending with its
target, complete it on the latch of a different target, and fall back to a timeout of a couple of frame periods so
a still desktop does not hold a swap forever. Two things to watch while doing it, both of which the tree already
measures, because the cost of this rule is that a swap completes later:

- `piano-frametime` (the 120 Hz contract) and `piano-dpu-cadence=10`'s latch percentiles: the queue
  (`fWaitingSwap`, one waiting swap) must not start stalling, and WindowServer draws at most as fast as swaps
  complete.
- `NativeGopDisplay`'s own period line: `N times a newer swap was queued behind the one waiting` should stay near
  zero, and `0 dropped` must stay zero.

Land it behind an argument so one boot can A/B it (the tree's pattern: a boot arg with the current behaviour as the
default until the flicker is caught, e.g. `native-gop-display-flip-release=own|next`), and only after step 1 or
step 2 above has said the flip path owns the artifact.
