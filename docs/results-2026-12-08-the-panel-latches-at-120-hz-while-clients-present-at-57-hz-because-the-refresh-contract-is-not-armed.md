# The panel latches at 120 Hz while clients present at 57 Hz, because the fixed refresh contract is not armed

The owner's complaint on 2026-12-07 was choppiness, specifically the fullscreen-to-window animation. The instruments that
`daily-checks.ps1 -FlipRate` and `-Fullscreen` wrote at 18:58-19:01 of 2026-12-08 put the two halves of that complaint on
different clocks, on the installed set `ul182-cursor-flip` (`6be20d2dfd522ab8...`, booted 18:30:54).

## 1. What was measured

| reading | value | where |
| --- | --- | --- |
| DPU timing words | `mode: live 120 Hz (every timing word matches the plan on both links)`, plan 120 Hz `intf clock 159667200 Hz` | `logs/ul182acc-daily-daily.log` 18:58:25 |
| DPU frame counters | `intf1 frames 28748 -> 29850 over 9.189 s = 119.93 Hz (board clock)`, same on intf2 | same file 18:58:34 |
| DPU latch intervals | `cadence 23 cpu: ... latch p50 7750 p95 8250 ... us` - 8.3 ms grid | `logs/usb-console/resident/com-1208-1833.log` |
| client presentation | `display-link target cadence: 57.64 Hz over 3458 intervals, p50/p99 16.72/27.68 ms, 2848 off the vsync grid, 3750 missed vsyncs, 0 duplicates` | `logs/ul182acc-daily-daily.log` 19:01:35 |
| at the glass | `glass shown 3760 presentations in 66 s = 57.01 Hz at the glass` | same file 19:01:35 |
| load | `cadence context: WindowServer CPU 1.9 % before the probe, 1.1 % after` | same file 19:01:36 |

So the panel is scanned at 120 Hz and the DPU latches on the 8.3 ms grid, and what animates is paced at 16.7 ms with nothing
drawing: a 120 Hz panel fed by a 60 Hz pacing clock. That is the whole "choppy animation" story in one line: the compositor
believes the vertical blank is 60 Hz.

## 2. Why, and which argument carries it

`native-gop-display-vbl` is documented as "the VBL tick (60 Hz)", and `native-gop-display-120=1` is the argument that replaces
that contract: the timing element at 120 (or `native-gop-display-hz`), `get_timing_attributes_gated` answering one period as
both minimum and maximum instead of "the family's answers 1/60 s whatever the mode", the `IOMFBDisplayRefresh` registry
dictionary published before the service registers, and the VBL tick on absolute deadlines
(`docs/drivers/native-gop-display.md` row for `native-gop-display-120=1`, `package/NativeGopDisplay/NativeGopDisplay.cpp:378`).
The installed line carries `native-gop-display-hz=120` and `piano-dpu-modes=120` but not the contract, which is why the panel
runs at 120 and the clients at 60 - the timing element alone does not move the slot the family answers from.

`docs/results-2026-11-30-the-refresh-contract-did-not-give-night-shift-its-120-hz-back.md` put `native-gop-display-120=1` in
the ADT tail and measured 59.9333 Hz, and left the question open because the driver's only credential - the console line
`refresh contract: 120 Hz ...` - was never seen, so nobody knew whether the argument had been read at all. That is the part
this round closes: the argument goes through `build-k273-esp.py --arg`, into the entry's merged line, and the run is not
believed unless the console prints the contract line.

## 3. The two leaves, built and waiting

```
python3 tooling/k273/build-k273-esp.py --base out/persistent/ul182-cursor-flip.json --entry macos --name ul183-contract120 \
    --out out/persistent --root-part linux_rootfs --arg native-gop-display-120=1
python3 tooling/k273/build-k273-esp.py --base out/persistent/ul182-cursor-flip.json --entry macos --name ul184-diag120 \
    --out out/persistent --root-part linux_rootfs --arg native-gop-display-120=1 --arg piano-touch-inject=1
```

Both are ESP-only changes on the same bound store (`linux_data` LBA 117735999-124027647, seed `b2583ea517732505`), both
reassemble the split base line (1742 B) and split it again, and neither touches `boot_a`. `ul183-contract120` is the daily
arm. `ul184-diag120` adds `piano-touch-inject=1`, which `docs/drivers/touch.md` marks TEST ONLY and "never in a daily
profile", so it exists only to run the legs that need a synthetic finger - the flip-rate A/B and the tap-driven element
fullscreen are SKIPPED on a set without it (`logs/ul182acc-daily-daily.log` 19:04:56: "flip rate leg: SKIPPED -
machdep.piano_touch_inject is not on this boot") - and the daily leaf goes back on afterwards.

## 4. What would confirm or kill it

- confirms: `refresh contract: 120 Hz ...` on the console of the first boot, and the same probe reading a display-link target
  cadence near 120 Hz with p50 on the 8.333 ms grid and the missed-vsync count falling with it.
- kills it: the contract line present and the cadence still near 58 Hz, which would put the ceiling below the family's slot -
  in the flip path's completion timing (`piano-dpu-flip=4` with `native-gop-display-flip-lossless=1`) rather than in what
  WindowServer is told - and the next arm is `machdep.native_gop_flip_lossless` on the same boot, which needs no reflash.
