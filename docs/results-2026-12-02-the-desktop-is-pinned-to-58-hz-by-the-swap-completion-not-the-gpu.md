# 2026-12-02 04:25 the desktop is pinned to about 58 Hz by the swap completion, not by the GPU

`docs/swap-cost-experiment.md` asked for three numbers in one reading. `tooling/native/swap-cost-probe.ps1` now gives them
(`265d5789` fixed its histogram and its snapshot parser), and all three point at H3.

## What was measured, on the installed set (ul47-backlight 42f09c84..., boot_a df6d5a18...)

| Run | browsers | load | GPU clock during | composite cadence | interval p50 / p99 | off grid | clean check per shown frame |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `swap1` 04:10 | killed | 16 | 222 to 900 MHz | 58.37 Hz | 19.096 / 27.466 ms | 3393 of 3501 | not parsed (parser fixed after this run) |
| `swap2` 04:14 | already dead | 16 | 222 MHz held | 57.85 Hz | 19.080 / 27.526 ms | 3348 of 3470 | 81 us (297052 us over 3748 frames) |
| `swap3` 04:17 | already dead | 16 | 222 MHz held | 57.56 Hz | 19.076 / 27.516 ms | 3942 of 4028 | 79 us |
| `load1` 04:22 | already dead | **1** | 222 MHz held | 57.50 Hz | 19.070 ms | 3311 of 3449 | 79 us |

Four runs, one of them with a single surface instead of sixteen, land on the same 57.5 to 58.4 Hz with the same 19.07 ms median
interval. The GPU sat at its 222 MHz floor in three of the four and reached 900 MHz in the first, and the cadence did not move
by more than a percent. The DPU's clean check costs 79 to 81 us per shown frame, about two hundred times less than the
8.333 ms period. So neither the GPU's throughput (H1) nor the clean-skip check (H2) is paying for the frame.

The driver's own report says where the time goes (`logs/gop-report-swap3.log`, NativeGopDisplay's ten-second lines):

    587 swaps completed once the copy thread was done (native-gop-display-defer=2), mean 15381 us max 18516 us after
    they were programmed; 710 times a newer swap was queued behind the one waiting (not stalls)
    37 swaps from submit to programmed mean 1303 us max 3030 us
    scheduling: 0 copy wakeups over 20 ms (longest 0 ms), 0 VBL ticks over 20 ms late (latest by 0 ms)
    flip mode: 10978 swaps flipped (no copy, no refresh copies; 10978 '&BGA' plane 0), 0 copied

Every swap is a flip and every flip is deferred, and the deferral is 13.6 to 15.4 ms mean, 18.9 ms worst. Submit to programmed
is 0.5 to 1.3 ms and no VBL tick is late, so the panel period is not the shortage: the swap gets programmed, and then its
completion takes about two panel periods to come back to WindowServer. 8.333 ms plus 15.4 ms is 19.1 ms, which is the measured
p50. This is H3, and the change belongs where the flip is acknowledged: `waitLatch` in `package/PianoDpu/DpuFlip.h` is woken by
INTF1's vsync in slices of at most 10 ms, and `piano-dpu-cadence=S` is the instrument that reports `latch p50/p95` with the
interrupt count.

What it licenses and what it forbids: do not spend the next round on DCVS or the decoder's colour path, and do not blame the
clean-skip policy. The panel scans 120 Hz while the compositor has never been able to ask it for more than about 58 frames a
second, which is what the owner feels as the desktop and the fullscreen enter/leave animations being slow. The
flicker-between-pictures fault is the other item (`display-watch`).

## The round that would name the wait, and the wall it hit

The round was one ESP argument, `piano-dpu-cadence=5`, on top of ul47-backlight, built on the Mac in `~/Codex/upstream-tip`.
It refused to build:

    a Data store on linux_data needs data-store-lba=117998394 (its window for this 25769803776-byte seed),
    not 117735999: the binding keeps it from opening any other place

That is the store guard doing its job. `PIANO_UNIT_PROFILE` was not in the shell's environment, so `common.py` took the
reference unit's `DATA_LAST` instead of this unit's, and the window it computed is not the one the store on `linux_data` is
bound to (117735999 to 124027647, seed b2583ea5..., generation 6). An ESP written from that line would open the store
somewhere else. Nothing was written, and the board still runs the set above.

So the next ESP round has to carry this unit's profile file the way `tooling/k273/recipes/esp-k273.sh` does. Until that file
is found, no ESP can be rebuilt from a bare shell, which also means the touch axis still cannot be re-measured on a new set:
the axis row in the acceptance table stays `missing` for the same reason the cadence round is blocked.
