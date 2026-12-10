# 2026-12-11 - the present round trip is 45 ms, and 25 of those milliseconds are a swap waiting for a copy thread that never copies

Measured on the installed set `ul227-fencewhy` (`210b9d4275cbc29e`), boot at 06:28, one frame source
(`/Users/Shared/piano-frametime --fps 120 --seconds 90 --load 16`) started 06:48:38. The console reached me over ssh this
time (`log show --start ... --end ... --predicate "sender == \"NativeGopDisplay\""`), which is why every counter of the
window is quoted below and none of it needed the serial port.

## What the three ends of the chain counted

| end | what it counted | rate |
| --- | --- | --- |
| the app's display link | 1998 callbacks, 1997 frames submitted in 90 s | 22.18 Hz against a 120 Hz target |
| our driver | 216-219 swaps submitted per 10 s report period, "at most 24 frames in a second" | 21.6-21.9 Hz |
| the panel | `machdep.piano_dpu_flip_ring`: 854 new surfaces in the window, p50 83.335 ms | 9.493 Hz |

So the client is not free-running at 120 Hz and losing frames on the way down: the app's link is *paced* to 22 Hz, which is
the rate at which the driver completes presents. That also explains the 06:3x boot of this same image, which read 119.90 Hz
at the client while presenting 1.774 Hz - with nothing ever completing, nothing paces the link, and the two ends of the
number line are unrelated. Client cadence is only a measurement while presents are completing.

## Where the 45 ms per present sits

One 10 s period, 219 swaps:

```
219 swaps from submit to programmed mean 1752 us max 9448 us, 0 unmatched PROGRAMs
219 copies waited for the GPU's fence, mean 4160 us max 6362 us, 0 gave up after 1000 ms
219 swaps completed once the copy thread was done (native-gop-display-defer=2), mean 25369 us max 32307 us after they were
  programmed; 169 times a newer swap was queued behind the one waiting
at most 24 frames in a second
0 copies mean 0 us (prepare 0 read 0 convert 0 write 0)
flip mode: 3472 swaps flipped (no copy, no refresh copies; 2282 '&BGA' plane 0), 3 copied
```

The swap is programmed in 1.8-4.2 ms and then held for 25.4 ms on average before it is completed. `fDeferStart` to
`jobDoneAction` is what that line measures (NativeGopDisplay.cpp:4203), and the wait ends only when the copy thread reports
the job the swap was admitted against (`fDoneSerial >= fWaitSerial`, `:4153`, `:3764`) - although in this same period the
driver made no copies at all: 3472 of 3475 swaps flipped, and the report's own copy line reads `0 copies mean 0 us`.
A flipped swap whose completion waits for a copy that was never queued is the shape of a fixed 25 ms tax on every present.

The tax is paid twice over because of how 27.3's CoreAnimation recycles a page
(`docs/drivers/m120-throughput.md:167`): a page becomes free when the swap *after* it is finished. Two completions at 25 ms
plus the fence and the program is the ~45 ms round trip, and 1/45 ms is 22 Hz - the link cadence to two decimal places.
`swap_wait(...) = 0xe00002d5 (13000 failures)` is that polling meeting a still-current swap, the Busy the same document
expects (`:255`).

Two other lines from the period, recorded so they are not mistaken for the cause later: the fence waits that pass do so in
4 ms (`max 6362 us`), while the fence *watch* runs out 606 times against 195 ready; and the VBL tick counts 697 ticks per
10 s with 134 "stopped while nothing moves" - neither is on the swap's completion path, which is `jobDoneAction`.

## The A/B, pre-registered before the flash

`ul229-defer0` (`ea921a45284555f5c874b8657a6744306b5df6f71368c0a0acf7f6f94f346dc4`): the installed set, same `kc-ul227.bin`,
same kexts, one added word `native-gop-display-defer=0` (a swap completes at once, NativeGopDisplay.cpp:1593-1597). Staged
by `mac-lan:~/Codex/ul229-esp.sh` off base `ul206-net188`, `arg_edits {"add": ["k27-volgrp-ids=0",
"native-gop-display-defer=0"], "drop": []}`.

Graded on four numbers from the same 90 s frame source, against 22.18 Hz / 219 swaps per period / 9.493 Hz / "at most 24
frames in a second":

1. the frame source's display-link cadence;
2. `swaps submitted` in a 10 s period;
3. the ring's new-surface cadence, which is the only present count that works while `presentedTime` is 0;
4. that the defer line is gone, since defer=0 never defers.

If the cadence stays at 22 Hz, this file's claim is wrong, the defer path is not the tax, and the next suspects in order are
the fence watch's 606 safety timeouts and the CA page rule with a deeper queue.

## What it risks

`native-gop-display-defer` exists because a swap that completes at once lets the client draw into a surface the copy thread
may still be reading (NativeGopDisplay.cpp:605). With 3472 flips against 3 copies the read is rare on this board, and the
exposure is a torn frame in the run, not damage: the word is one boot argument and the restore round is already written.

## Corrected at 07:1x: the treatment never arrived

`ul229-defer0` was written at 06:56, booted with `live args: MATCH`, and the driver still reported its default
(`256 swaps completed once the copy thread was done (native-gop-display-defer=2), mean 22256 us`). The word this record
added sits near byte 1100 of the ADT tail and the arguments the kernel actually reads stop at 1016 bytes, so the A/B
compared the installed set with itself: 216-256 swaps a 10 s period, `at most 24 frames in a second`, ring 8.836 Hz against
9.493 Hz - boot spread. The 25 ms reading above stands, because it came from the driver's own counters rather than from an
argument, and so does the pacing claim: this boot's frame source read 22.18 Hz of link against 21.6 Hz of swaps again.
Why the word cannot arrive, and the gate that now refuses such a round, is
`docs/results-2026-12-11-the-boot-argument-tail-past-byte-1024-reaches-no-driver-and-forty-two-recorded-words-have-been-living-in-it.md`.
The next step is therefore a code change on the flip route, graded by a runtime sysctl of its own, not a boot argument.

## Measured at 07:2x, without any argument: the 10 ms is the per-flip surface map

The probe now reads the ring's own `workUs` (the flip thread's cost before the flush), so the present decomposes without a
boot argument:

```
flip-thread work before the flush mean/p50/p95/max 10.026/10.325/11.353/12.114 ms, 860 wakes by vsync
latch mean 6.496 ms max 8.156 ms; panel new-surface flips 9.554 Hz
display link cadence 22.36 Hz, p50 57.248 ms; counts.submitted 2012 of 2013 callbacks; backing_surfaces 3
219 copies waited for the GPU's fence, mean 4160 us        (the same window's fence term)
```

So a present is about 10 ms of map-plus-clean, 6.5 ms of latch and 4 ms of fence, serialized in one worker, and 1/(10+6.5+4+queue) is
the 22 Hz the client is paced to. The clean is not the cost: `machdep.piano_dpu_clean_skip` is already 1, which is the policy
that took pixel-clean from 3864 us to 0.95 us per shown flip (`docs/drivers/m120-swap-frameinfo-analysis.md:305`). What is
left in those 10 ms is the map - and the driver's own report says the prepared fast path is unused: `surface maps: 0
prepared read-only, 0 failed`, while the probe counts only 3 backing surfaces in the whole run. Re-mapping the same three
client surfaces 860 times, at ~10 ms each, is the choppiness.

The fix to try is a map cache: a flip of a surface the driver mapped before reuses that mapping instead of tearing it down,
with the existing repair and eviction counters as the guard (`gopgpu::needsRepair`, `maps`, `evictions` in
`machdep.piano_dpu_snapshot`). Graded on this probe alone: `work_ms` p50 from 10.325 toward under 1 ms, and the display
link's cadence from 22.36 Hz toward the 120 Hz it is asked for.

## 07:4x The 10 ms has a name: the windows thrash, so a client surface is mapped again every other flip

Same board, same image, 60 s of the same frame source, reading `machdep.piano_dpu_snapshot`'s clean line before and after:

| counter | before | after | delta over 60 s |
| --- | --- | --- | --- |
| `shown` (flips latched) | 4279 | 5746 | 1467 |
| `maps` (and `passes`, `init`) | 896 | 1618 | **722 - a map every two flips** |
| `evictions` | 2733 | 4208 | **1475 - one per flip** |
| `to-boot` | 1504 | 2244 | **740 - back to the boot framebuffer twelve times a second** |
| `pixel-us` | 6654544 | 12308094 | 5653550 us / 1467 = 3.85 ms a flip |
| `check-us` | 943458 | 1349517 | 0.28 ms a flip |
| `skip`, `forced`, `handoff`, `attrs`, `backing`, `failed` | - | - | 6, 0, 0, 0, 0, 0 |

The clean policy is not refusing (every fallback reason is 0), so the 10 ms of `workUs` is the window work: with the boot
log's `B1b: serving flips ... 4 windows` and a frame source that holds 3 backing surfaces, the four keys that have to live
in four windows are the three client surfaces plus the boot base - and the direct route asks for a window without looking
for one it already owns. `flipDirect` (`package/PianoDpu/DpuFlip.h:1737-1760`) tests only `slots.shown`:

```cpp
const int old = slots.shown;
if (old >= 0 && (slots.slot[old].key == r.surface || slots.slot[old].key2 == r.memory))
  return r.result = kPianoDpuFlipStale;
const int s = slots.victim();          // never asks slots.find(r.surface, r.memory)
...
if (slots.slot[index].key && !evict(index)) ...
```

so a base whose window exists in a slot other than `shown` evicts whatever `victim()` picks and maps its 6672 pages again.
Twelve base changes a second therefore cost twelve evictions, six full maps, and the 3.85 ms pixel-clean that follows a
fresh window (`cleanEpochs[s] = {}` on every map, `:1070`).

## The change to make, and its grade

1. Ask for the window before taking one: in `flipDirect`, `const int have = slots.find(r.surface, r.memory)`, reuse it when
   it is not `shown` or `pending` (skip `surfaceMap`/`mapPages`/`slots.take`, and keep the epoch only when the backing
   changed), and fall back to `victim()` when there is no window. This is the map the ring measured, so the grade is
   direct: `maps` per 60 s from 722 toward 0, `evictions` from 1475 toward ~0, `work_ms` p50 from 10.325 toward under 1 ms,
   and the display link from 22.36 Hz upward. Host test: `package/PianoDpu/tests/dpu_flip_host.cpp` covers the slot table.
2. If `to-boot` twelve times a second survives that, the base handoff itself is the next subject - the panel should not be
   asked for the boot framebuffer while a client window is flipping.
