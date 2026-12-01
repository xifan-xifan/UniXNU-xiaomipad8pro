# What one swap costs when something fills the screen

Design only, written 2026-12-02 before measuring, because this lane's rule is that the experiment gets decided before any
driver is touched. It is the follow-up to
[the 120 Hz composite baseline](results-2026-12-02-the-desktop-composes-at-120-hz-and-only-a-saturating-windowserver-pulls-it-to-58.md)
and to the presentation-timestamp HOLD in [drivers/presented-time.md](drivers/presented-time.md), which stays on HOLD:
nothing here asks for a presented timestamp.

## What is already measured on this machine

| State | Composite cadence | p50 / p99 interval | off-grid | missed vsyncs |
|---|---|---|---|---|
| Restored Safari tabs playing full-screen video | 57.63 Hz | 16.679 ms / - | - | 3729 |
| Safari and WebKit killed, 20 s at rest | 119.42 Hz | 8.333 / 8.333 ms | 34 / 7164 | 0 |
| `daily-checks` animating its own probe, no video | 120.00 Hz | on grid | 0 / 7198 | 0 |
| `ul65d` with the tabs restored again (02:00) | 54.87 Hz | 19.12 / 27.6 ms | 3099 / 3292 | 3948 |

So the panel and the flip path are not the limit: an idle desktop and a self-drawn animation both hold 120 Hz. The cost
appears only when something keeps presenting a full-screen surface, and it costs exactly about one extra vsync per frame -
which is either a throughput wall or a deterministic serialization, and the two want opposite fixes.

## The three hypotheses and the number that separates them

H1 throughput. Compositing a 3200x2136 layer plus the decoder's output does not fit in 8.333 ms. Prediction: GPU busy near
its ceiling with clocks at the top rung, WindowServer CPU at or over one core, and the interval histogram *broad* (16.7,
19.1, 22, 25 ms, the `ul65d` row is already shaped like this with p50 19.12).

H2 our swap path. `NativeGopDisplay` completes a swap on the work loop only after `PianoDpu` returns, so every swap waits on
the DPU side; if the clean-skip check plus the pixel work exceeds one frame, the next vsync is already gone. Prediction: GPU
busy moderate, WindowServer CPU moderate, and the histogram *narrow at two vsyncs* (a spike at 16.667 with few misses
beyond pairs), while the DPU snapshot's `clean: pixel-us` and `check-us` per shown frame exceed 8.33 ms.

H3 late completion. The swap's done-callback lands after the following vsync, so WindowServer never gets two slots in a row.
Prediction: same narrow 16.667 ms histogram as H2, but `pixel-us` / `check-us` well under a frame and `underruns`/`pending`
quiet - the time goes somewhere else, and the place to read is where the completion is signalled rather than the copy.

## The measurement (read-only, about four minutes, one boot)

1. Stop the screen: `pgrep -x Safari` and kill Safari plus `com.apple.WebKit.WebContent`, wait 20 s. This is the 119 Hz
   reference, taken on the same boot as the load case, not from memory.
2. Start the load with something the machine draws itself rather than a website, so the content is stable and silent:
   `/Users/Shared/piano-frametime --fps 120 --seconds 60 --load 16`, which is what both rows above used.
3. During those 60 s, sample three things at 2 s - `tooling/native/display-watch.ps1 -Minutes 2 -Seconds 2 -Tag swap1` for
   the swapping layer's size and the INTF counters, `tooling/native/gpu-fill-watch.ps1 -Minutes 2 -Seconds 20 -Tag swap1`
   for the BO pool and clocks, and `sysctl -n machdep.piano_gpu_state machdep.piano_gpu_busy` alongside them.
4. Read `sysctl -n machdep.piano_dpu_snapshot` before and after and take the difference per second: `shown`, `passes`,
   `skip`, `failed`, `pixel-us`, `check-us`, `underruns`, `pending`, `serving`.
5. Read the probe's own JSON (`/tmp/ft-*.json`) for the *interval histogram*, not just p50: the H2/H3-versus-H1 call lives
   there. `tooling/native/daily-checks.ps1` prints the summary line; the file has the distribution.
6. Take WindowServer CPU from the fixed read in `daily-checks` (it was silently broken until today: PowerShell ate awk's
   `$1`, so the classifier saw a path name instead of a number).

## What each outcome licenses

- Broad histogram with the GPU pegged (H1): this is a throughput item, and the first knob is DCVS/clock ceiling or the
  decoder's colour path, not the flip path. Do not touch `DpuFlip` first.
- Narrow two-vsync histogram with an expensive check (H2): the clean-skip policy is paying per frame - the fix is in the
  check, and `clean: fallback forced` / `mode` fields say which mode it is serving in.
- Narrow two-vsync histogram with a cheap check (H3): the swap's completion timing is the item, and the change belongs
  where the flip is acknowledged, with the flip-loss counter (`machdep.native_gop_flip_lossless`) as the guard.

The owner-reported symptoms this is meant to explain are the fullscreen enter/leave stutter and the desktop that flicks
between a few pictures; a third fault (the panel scanning a surface the compositor stopped updating) is what
`display-watch` was built to catch, and if the INTF counters keep running while the swapping surface id stops moving,
this experiment stops and that becomes the item.
