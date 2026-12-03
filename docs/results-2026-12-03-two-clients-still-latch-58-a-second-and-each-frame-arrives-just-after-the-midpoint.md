# Two clients still latch 58 frames a second, and the driver says every frame arrives just after the midpoint

Fresh boot of the installed set (`ul84-nocontract`, ESP `c5d688bd`, `shutdown -r now` back into macOS in 100 s), panel
lit, `piano-dpu-cadence=10` on. One animating client and two animating clients give the same total at the glass:

```
one client   link target 59.95 Hz (3598 callbacks / 60.0 s), glass 3812 latches / 66 s = 57.8 Hz, WindowServer 21 % after
two clients  glass 3810 latches / 66 s = 57.7 Hz total, WindowServer 108 % before and 24 % after
```

So the ~58/s is not one app's CoreAnimation deciding to render every other tick: two independent render loops cannot
get past 58 presentations a second between them, and CPU is not the cost.

What the flip engine itself measured during the same legs (`PianoDpu: cadence N`, 5 s windows):

```
cadence 138: 5016 ms: 301 flips (59.9/s), 0 again, 0 gaps; iv n 301 p50 16750 p95 25250 max 25010 us; bands 50/0/201/50/0/0
cadence 138 cpu: clean p50 250; latch p50 8000 p95 8500; work p50 250; arrive p50 8750 p95 17250 p99 17250 us
```

That is the whole story in two numbers. `arrive` (the request measured after the previous latch) is 8.75 ms, i.e. just
*after* one 8.33 ms period, and `latch` (the wait for the panel to take it) is 8.0 ms - one more period. The frame is
there never in time for the next latch and lands on the one after it: 16.7 ms per frame, 59.9/s, with the driver's own
work at 250 us and `0 copies`. Nothing in the display path is slow; there is simply never a frame queued while the
panel is scanning, so each frame costs a full round trip instead of pipelining behind the previous one.

This is the same loop read from the other side in
[the dark-panel control](results-2026-12-03-the-panel-is-dark-and-the-compositor-still-renders-120-frames-a-second.md):
remove the round trip and the same clients run 119.92/s. Pipelining needs WindowServer to compose frame N+1 while N is
still owned, and it does not, on a boot where every app-visible presentation timestamp is zero (`zero_presented_time`
7194 of 7194 in the legs above; `presented cadence unavailable`).

## Where that zero is made, and what to change first

`docs/drivers/presented-time.md` already localised it: the DPU frame-info audit rejects the sample because the two
readings of the hardware frame counter subtract to zero (`SameFrame`, 3186 of 3187 samples, `DpuFrameInfo.h`
requiring `uint32_t(irq.frame - startFrame) == 1`), a missing physical event produces no packet at all rather than a
zero-time one, and `layer_presented` sets `presentedTime` only on a matching seed with a positive time. So the
feedback that would let SkyLight release the pending present early - and let CA put a second frame in flight - is the
one thing this stack does not deliver.

The INTF frame counters do advance at the panel rate (116 refresh ticks a second measured on 2026-12-03 pair8, and the
`latch`/`cadence` lines count 120 Hz motion), so the counter is live; the sample pair around flush and IRQ is what
comes back equal. The next change is therefore in `package/PianoDpu` sampling (`waitLatch` / `frameInfoEnd` in
`DpuFlip.cpp`, the acceptance predicate in `DpuFrameInfo.h`) - make the pair straddle one real latch instead of
sampling twice inside one count interval - and not in the composition path, the GPU clock, the DPU setup, the timing
publication, or the hold ticket work, all of which have been separately excluded.
