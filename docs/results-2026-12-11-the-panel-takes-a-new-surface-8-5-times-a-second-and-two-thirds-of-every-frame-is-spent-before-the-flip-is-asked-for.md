# 2026-12-11 - the panel's own record: a new surface 8.5 times a second, and two thirds of every frame is spent before the flip is asked for
> Correction (same day): the paragraph \"The CPU picture, with the stray \\log show\\ readers killed\\ says \"sample\" cannot run on this boot. It can - run as root with \"-file\" it wrote two full samples. See \"docs/results-2026-12-11-nothing-in-the-driver-is-late-so-the-30-hz-the-clients-see-is-the-tick-we-stop-when-nothing-moves.md\".


Read on `ul227-fencewhy` (ESP `210b9d4275cbc29e`, KC `cf92dac00a727679`, head `0d111997`), one boot, no rebuild beyond the probe tool.

## Why the ceiling probe had gone quiet

`piano-frametime` answered `capture invalid / presented cadence unavailable` with no panel line because the binary on the
board predated the DPU flip ring, and the Makefile could not rebuild it: `SDK = macosx27.3` names an SDK this Xcode
(27.2, build 27B52) does not have, so `make` failed at `xcrun --sdk macosx27.3 --show-sdk-path` and left the December 3
product in `out/`. The Makefile now defaults `SDK` to `macosx27.3` when present and `macosx` otherwise. Built with the ring
and deployed, the same run says `panel capture complete (no drawable timestamps)`, and the panel line is the one the whole
jank question has been waiting on.

## What the panel recorded

Quiet desktop for 60 s, nothing running: `machdep.piano_dpu_flip_ring` total 20993 before and 20993 after. The idle desktop
does not touch the panel at all, so the boot-wide flip counts are all activity, not churn.

60 s of a real frame source (`piano-frametime`, its own Metal window, 120 fps requested, no hand on the glass):

```
panel new-surface flips 7.896 Hz (7.900 Hz over full window), 474 in window, 0 lost, 6715 skipped refreshes,
p50/p95/p99/max 83.336/275.004/450.009/566.672 ms, 0 off-grid, 472 stalls > 50 ms
```

474 new surfaces in 60 s on a 120 Hz panel that ticked 7189 times, with every present exactly on the 8.333 ms grid
(`0 off-grid`; p50 is exactly ten periods). The panel side is clean. The owner's complaint - a cursor that drags, an
animation that stutters, a full-screen video that flickers - is 8.5 changed surfaces a second.

The DPU's own `piano-dpu-cadence=10` line for the same window splits that 83 ms:

```
cadence 57: 10075 ms: 86 flips (8.5/s), 0 again, 34 gaps; iv p50 83354 p95 83354 p99 83354 max 83354 mean 82052 us; bands 0/0/0/1/0/51; thr 4
cadence 57 cpu: clean p50 8500 p95 8750; latch p50 6750 p95 7500; work p50 10500 p95 11000; arrive p50 67171 p95 67171 us
```

`arrive` is the gap from one latch to the next request reaching the flip *after the caller's GPU fence wait*: 67 ms of the
83 ms. Our own flip is the remaining 10.5 ms (8.5 ms of cache clean plus a 7 ms latch). The missing frames are upstream of
this driver, in whatever decides to hand over the next surface.

## Two readings from the morning that this retires

Copies are not the cost. `machdep.native_gop_flip_lossless` reads `flips=24584 lossless=21519 copies=4` over the boot: the
presentation is lossless flips, four copies in total. The morning's "about 85 % of the frames of a live animation are
copies" read the `dpu-fence` and `lease` refusal counters as if a refusal were a copy; it is a refusal of the *direct*
route, and the frame goes through the same lossless flip of the composed surface.

The GPU is not parked either. Mid-window `machdep.piano_gpu_state` reads `lvl=9 mhz=734 cap=12 cap_mhz=967 why=demand
want=9`, against `mhz=160` when the same read lands between runs. The demand ladder climbs when there is a frame to draw.

## The two lease proofs, 60 s each, one boot, same source

| 60 s window | drain proof (as installed) | owner proof |
| --- | --- | --- |
| direct flips (`hits`) | +640 | +828 |
| fallbacks | +1304 | +586 |
| lease refusals | +644, all `ring-not-drained` | +0 |
| held-lease refusals | - | **+4071 `cur-retiring`** |
| leases acquired | - | +2717 |
| requests reaching the DPU | 1944 | 1414 |

The five `cur-` terms added in `0d111997` were published but unused this morning because no lease was ever held; under the
owner proof they are not unused, and they name one term: `cur-retiring`. The owner proof lets the offer through, and one
frame later the client asks to write into the surface the display is leasing, `holdJob`/`unmap` mark the backing lease
retiring and answer `kIOReturnBusy` (`package/PianoA830/adreno830/NativeAdrenoVm.cpp:833`, `:1173`), so every later flip of
that surface refuses at `effective()`. That the stage that takes 2717 leases delivers *fewer* requests to the DPU than the
stage that takes none is the cost of that churn, and it is why `machdep.piano_adreno_display_lease=1` never moved the frame
rate. The lease line is worth nothing until a frame that is leased is also a frame the client has stopped wanting to write.

## Where the probe itself is blind

Every submitted frame came back with `presentedTime` 0 - `zero_presented_time: 1828` of `submitted: 1828` - so the drawable
series cannot be used on this build at all and only the flip ring measures a present. The same window's display link fired
1829 times in 60 s (30.5 Hz) while the mode, the preferred range and `IOMFBDisplayRefresh` all say 120 Hz; the probe's
window is not frontmost, so that reading needs a visible window before it means anything, but it is the same 30 Hz that
`display_link_target` reported in both proof stages.

## The CPU picture, with the stray `log show` readers killed

`top` at a 4 s interval, nothing running: Finder 98.8 %, kernel_task 52.2 %, and no other user process in the top six. That
is a quiet desktop, and Finder is pinned at a full core doing work that produces no log lines at all - 20 s of
`log show --predicate process == "Finder"` returns the header and nothing else.

Mid-window with the frame source running: kernel_task 53.0 %, Finder 45.9 %, WindowServer 1.9 %, the source itself 6.0 %.
The compositor is therefore not starved of CPU while presenting 8.5 surfaces a second - it is idle. That reorders the
suspects: the 67 ms in `arrive` is a wait, not a backlog, and the same two stages both measured the client's display link at
30.5 Hz on a panel that ticks at 120. A pacing source between the frame, the compositor and the swap is now the thing to
find, and Finder's silent core is the second item rather than the first.

Stacks are still owed for both: `/private/var/piano-bin` currently lays down six names (`csh`, `lick`, `lc`, `rm`, `tcsh`,
`uclick`), so `sample` answers nothing here - it is one of the multi-linked binaries the root volume will not serve, which is
also why the two `sample` attempts this morning wrote empty files.

## Next, in the order that the numbers support

1. Put `sample` (and `spindump`) on the Data volume the way `piano-bin-install.sh` does for the others, then take 10 s of
   WindowServer with the source running and 10 s of Finder on a quiet desktop. The first says which wait fills the 67 ms,
   the second says what Finder repeats a hundred times a second without logging it.
2. Ask the pacing question directly: what rate does the display's tick reach CoreAnimation with a frontmost, visible window
   (`display_link_target` said 30.5 Hz twice, and the mode, the preferred range and `IOMFBDisplayRefresh` all say 120), and
   does `fVBL`'s leash or the DPU's vsync feed it. If the tick is the limiter, nothing downstream can present faster.
3. Only then the direct lease: fix the retire-and-`kIOReturnBusy` round trip, or stop leasing a surface the client keeps
   asking to write.