# 2026-12-02 the latch wait eats half a period at 120 Hz, and the glass is still quiet

Two measurements on the same round (`ul68-cadence`, ESP `21bc887187a80d91c24d69c7124fb77ab3c8ea5394d839e1407d44a643460a82`: `ul66-mode1` plus `piano-dpu-cadence=5`, kernel collection `kc-ul65-net.bin`, store seed `b2583ea5…` and `boot_a` `df6d5a18…` untouched). Console: `logs/usb-console/ul68-cadence-first-com.log`.

## The presented cadence is limited by the wait for the latch, not by the CPU's work

`piano-dpu-cadence=5` reached the driver (`PianoDpu: B1b: piano-dpu-flip=4 … cadence=5 s`), and one `piano-play-probe` run (30 s of 1080p30, `played=30.00 s of 30.00 s wall=31.24 s stalls=0 rate=0.96`) filled the windows with flips of new surfaces:

```
PianoDpu: cadence 3: 5000 ms: 264 flips (52.7/s), 0 again, 5 gaps; iv n 259 p50 8500 p95 17000 p99 41750 max 83311 mean 10907 us; bands 209/0/40/3/2/5; thr 1
PianoDpu: cadence 4: 5058 ms: 270 flips (53.3/s), 0 again, 6 gaps; iv n 264 p50 8500 p95 33750 p99 75037 max 75037 mean 15057 us; bands 147/0/82/15/7/13; thr 1
PianoDpu: cadence 3 cpu: clean p50 250 p95 250; latch p50 5750 p95 8250; work p50 250 p95 250 p99 250; arrive p50 3750 p95 15500 p99 39250 us
PianoDpu: cadence 4 cpu: clean p50 250 p95 250; latch p50 7000 p95 8250; work p50 250 p95 250 p99 250; arrive p50 2750 p95 32000 p99 74401 us
```

What the four numbers say, in the order the code takes them (`DpuFlip.h`'s `cadenceFlip`): the clean check is 250 us and the CPU's own part is 250 us, so nothing on the CPU side is slow; the wait for the latch is 5.75-7.0 ms at p50 with a p95 of 8.25-9.25 ms, which is one 8.33 ms period at 119.997 Hz. The intervals between presented frames sit at p50 8.5 ms (one period) with the mass split between one period (209 of 259) and two periods (40), and `arrive` - when the next surface reached the driver - is 250 us to 13 ms at p50 with a p95 up to 32 ms.

So a surface that arrives after the latch deadline of its period cannot be presented until the period after it, and the pipeline is one-deep: the wait is paid in whole periods, which is why the desktop composes at ~53-58 Hz on a 120 Hz panel while both the clean check and the work stay at 250 us. ul48 this morning (on `ul47-backlight`) measured the same shape - latch p50 4.75 ms, work 0.25 ms, next request 13.5 ms - so the number is a property of the flip path, not of that chain.

The next measurement of this line is the four-hop split (`01827bf3`, NativeGopDisplay's `fHopTake/fHopFence/fHopHop/fHopRun`): it separates programmed-to-copy-thread, the fence wait, the flip program and the run, and says which of them holds the frame past the deadline. That code is newer than the kernel collection this round runs, so the hop line is absent here; the collection relinked at `fork/main` is building on `mac-lan:~/Codex/native-main` for the round after (`kc-ul69-head.bin`).

## The glass stayed quiet, with a fine-grained instrument this time

`piano-touch-mode=1` carried over, so the controller scanned continuously: 18 reads/s, 18 edges/s, all data frames checksum-ok, one frame type (`types {3:…}`), the reference locked on type 3 (40 x 60) - the same signature the maintainer's unit shows at rest (`docs/drivers/touch.md`'s frame rows), except that ours reads 18/s with nobody touching because op mode 1 does not let the controller idle.

`tooling/native/touch-glass-peak.ps1 -Log logs/usb-console/ul68-cadence-first-com.log` over the round: **max peak 10, max active 0**, against a rest reference of 9-12 and a contact threshold of 200. Nobody had a finger on the glass during the round, so this is a clean negative control rather than a verdict on the controller: with continuous scanning a finger now shows up inside 2-3 s, and `-Watch` will catch it whenever anyone walks past. The branch that the next finger decides is unchanged: a peak over 200 with no pointer means geometry (the unit's own `thp-calibration.json`, whose source `piano_nova_boe_thp_config.ini` sits in this unit's ODM partition), and a peak that stays at the noise floor means the controller is not detecting at all, which puts the two built-in firmware images (embedded 12-01 23:36, first flashed with `ul64-touchfw`) and an A/B against Android's own driver next.