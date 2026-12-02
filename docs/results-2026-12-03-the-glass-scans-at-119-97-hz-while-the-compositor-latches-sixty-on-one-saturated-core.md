# The glass scans at 119.97 Hz while the compositor latches sixty on one saturated core

2026-12-03, unit `192.168.31.98`, install set unchanged (ESP trust `7c5457eb...` over `boot_a df6d5a18...`, plugin hot-swapped to CDHash `6b16e05c...`). Boot at board 10:17, checks at 10:28-10:52, Safari killed so nothing else was animating. No writes to the unit: sysctl reads, `gop-shot`, and probe runs.

## What the two clocks actually say

| counter | reading | source |
|---|---|---|
| DPU interface scanout | `intf1/intf2 frames 99782 -> 100905 over 9.361 s = 119.97 Hz` | `daily-checks` leg 2, `logs/ul71m3-daily.log` |
| app display-link target | `59.96 Hz` over 3597 intervals, p50 18.81 ms, p99 19.37 ms, 3596 off grid, 3602 missed vsyncs | `logs/ft-ul71m3.json` |
| frames the panel actually latched | `31381 -> 35188` over the same 66 s probe window = 61.4/s | `machdep.piano_dpu_snapshot` `clean: latched` |
| WindowServer CPU | 0.6 % idle, then 108.2-112.3 % for the whole 120 s probe | `ps -Ao pcpu,comm` |
| GPU | `mhz=222 cap=9-10 cap_mhz=734-832 why=demand`, busy 23 % | `machdep.piano_gpu_state` |

The panel is not the limit and neither is the GPU. The compositor is: it spends a little over one core per frame and lands on the second vsync. `gop-shot` with `source=flip` two shots 3 s apart during an idle desktop gave identical md5, and a shot at 10:41 after one at 10:35 differed only in the menu-bar clock, so the glass is live and simply is not being given more than sixty frames a minute.

## Where the per-frame cost is not

The import-hold policy is not it, and this round says so twice. The animating process's own census, with `/private/var/ngpu/debug/client-mem` on:

```
ws-oom2 census held=0 count=0 dropped=3 made=3 released=0 retries=0 recovered=0 mc=8388608,4263936,12582912,14409728
ws-oom2 imports hit=0 joined=0 bypassed=0 failed=0 nocopy=0/0
ws-oom2 backend va=77926400/1073741824 largest=995745792 holes=3 heap=77295616/1073741824 cached=0 pending=0 retries
```

`piano-frametime` imports no IOSurfaces at all (`made=3` over two minutes), so the churn stays inside WindowServer, and the backend VA has 946 MiB free in three holes - nothing is being refused memory. `b99fcddf` (the idle/dead reclaim) measured neutral on the unit: 59.98 Hz before it with texture logging on, 59.96 Hz after it with texture logging off. It stays because the host tests now encode the policy and it removes a real LRU pathology, not because it moves this number.

## What to chase instead

Two things remain, and both are already named upstream: the per-frame host import in `NativeAdrenoMetal` (`docs/results-2026-12-03-the-compositor-s-core-goes-into-wrapping-the-display-s-iosurface.md`, 615 of 685 WindowServer samples inside `nmb_buffer_new_no_copy_releasing` -> `tu_AllocateMemory` -> `IOConnectCallStructMethod`), and the absent presentation completion - `zero_presented_time` on all 3597 frames, `docs/drivers/presented-time.md`, with `docs/drivers/m120-swap-frameinfo-analysis.md` already recording that no positive drawable presentation series has ever been captured. A compositor that never learns a frame reached the glass has no reason to pipeline. The recycling half of that sentence is now measured and false - see the next section.

## Instrument correction, the reason the last two rounds produced nothing

`piano-frametime` refuses `--seconds` below 60 (`usage: ... [--seconds 60..600]`) and exits, so a short run leaves a 0-byte json:

- `windowserver-hotpath.ps1` passed `--seconds ($Seconds + 6)` = 26, which is why `ft-ul71wsh3.json` was empty and the reader threw `JSONDecodeError`. The probe duration is now `max(60, Seconds + 6)`, the script waits for the probe to exit before pulling its files, reports the probe's exit code, pulls its stderr so the census comes back with the sample, and prints the frames the DPU latched over the sample window.
- `daily-checks` now prints `panel latched N frames in T s = X Hz at the glass` for the cadence leg, because a display-link number on its own cannot tell a slow compositor from a window that never reaches the screen.

## Addendum, 11:01-11:25: the drawables do recycle, and the same software also does 115.77 Hz

`piano-frametime` now records the distinct IOSurface IDs behind its own drawables (`counts.backing_surfaces`; the
probe calls the plugin texture's `iosurface`, and the Makefile gained `-framework IOSurface`). Over a 60 s run at
`--load 16` it submitted 6946 frames behind **4** distinct surfaces - a four-deep swap chain, reused the whole time.
So the compositor is not being handed a fresh allocation every frame, the import cache's miss rate is not a drawable
churn, and the pinning done by the held-import cache is not starving CoreAnimation's pool. That closes the theory this
page raised an hour earlier.

The same install, the same probe, an hour later:

| run | cadence | WindowServer CPU | frames latched at the glass |
|---|---|---|---|
| `ul71m3` 10:31 | 59.96 Hz | 0.6 % idle, 108.2-112.3 % during | 61.4/s |
| `ft-b2` 11:01 | 115.77 Hz | 47.7 % before, 55.8 % after | not counted; `gop-shot` refused every frame as changing |
| `ul71m4` 11:10 | 108.67 Hz, p50 8.33 ms on grid, p99 26.34 ms, 600 missed vsyncs | 111.4 % before, 111.7 % after | **`panel latched 2527 frames in 66.7 s = 37.86 Hz at the glass`** |

That last row is the one to work from. The app is paced at 108 Hz with its median interval exactly on the 8.333 ms grid,
WindowServer is burning a core, and the glass took 38 flips a second. Frame dropping is happening between the
compositor's callback and the DPU latch, and until the row is read as a pair - target cadence and latched rate - the
display-link number hides it. The earlier 59.96 Hz row was different in kind, not worse: there the two numbers agreed at
sixty, so nothing was being dropped and the compositor simply could not go faster.

Between the two the Finder window that had been sitting over the animation was closed. That is the whole difference we
can attribute so far: the cost per composited frame tracks what else is on the panel, and a desktop carrying another
window's layer spends about twice the core per frame and lands on every other vsync. `artifacts/ARTIFACTS.md` already
carries a 119.900 Hz reading at WindowServer 73.7 % and a 59.94-to-118.78 pair from the ul39 round, which is the same
pattern seen twice more.

Consequences for the work: the cadence row cannot be read as one number for the machine, it is a function of the
composited layer set, and the acceptance leg should record the layer set (the row now prints the latched rate; a window
count is the next addition). The remaining perf question is specific: what does an extra on-screen window make
WindowServer do that costs 5 ms a frame, and is it the same host-import ioctl path the sample shows. The build note for
the Mac is that `macosx27.3` is not installed there - the probe above built against 27.2 with `make SDK=macosx`.
