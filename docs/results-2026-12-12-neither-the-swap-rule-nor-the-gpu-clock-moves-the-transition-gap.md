# 2026-12-12 - three runtime arms against the transition, and the instrument that reported the gap is the one to distrust

Board ul241-motion, no rebuild: `machdep.native_gop_display_defer` and `machdep.piano_gpu_dcvs_display_bound` are
writable at run time, so each arm is a `fullscreen-leg.ps1` against the installed line. Both knobs were put back to
the values the ESP record carries (defer=2, display-bound=1) before this was written.

| arm | swap rule | GPU seen during the churn | transition | the reported gap |
|---|---|---|---|---|
| installed | `defer=2` | level 1 (160 MHz), 3 of 5 samples at level 2 or below | 883 ms, 106 of 106 frames | one 100 ms blank bucket |
| `defer=1` | at once unless the copy thread is mid-read | level 1 (160 MHz) | 886 ms, 107 of 106 | one 100 ms blank bucket |
| `display-bound=0` | `defer=2` | **level 10 (832 MHz)** | 966 ms, 116 of 116 | one 100 ms blank bucket |

Unbinding DCVS from the display does raise the clock during the churn (160 to 832 MHz) and the transition got 83 ms
*longer*, so the wait is not the GPU running out of clock. Under `defer=1` the swap counter did not move at all - it
still reported the 170 swaps at mean 23332 us, max 30576 us accumulated while the machine ran `defer=2` - so no swap
waited on the copy thread during that arm either, and the swap rule is not the gap.

That leaves the instrument. The gap comes from the harness's own display-link profile: `fs: profile enter` buckets
the frames *this process* sees per 100 ms, and the same rows contain buckets of 0 next to buckets of 32 on a 120 Hz
panel, with the client cadence line reading min 115 / median 120 / max 138. A process whose window is being resized
can stop and burst its own callbacks without the panel doing anything. So the standing claim that the panel shows
nothing for 100 ms during a fullscreen transition is not evidence about the panel, and it should not be chased as one.

The measurement that would be: the driver's own presented-frame counters
(`machdep.native_gop_cursor` flips/copies, `machdep.piano_dpu_idle_state` frames) read at tens of milliseconds across
a transition, because those count what was programmed into the DPU rather than what a client happened to be told.

Two real numbers came out of the same lines, independent of the gap argument:

- With `defer=2`, every swap that completed after the copy thread waited a mean 23.3 ms (max 30.6 ms) *after being
  programmed*, and the GPU copy pool reports `pool=0/0M flips=0` - the copies are CPU copies of a 27 MB scanout.
- The idle down-shift never arms on this line: `machdep.piano_dpu_idle_state` says `state=refused armed=0
  content_frames=0` with `why="direct scanout owns the flip path (piano-dpu-direct-scanout)"`, so the panel keeps its
  120 Hz plan while the desktop is genuinely still.
