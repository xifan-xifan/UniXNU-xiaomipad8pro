# 2026-12-10 an underrun on the way back to the boot framebuffer closed the direct route for the rest of the boot

The owner reported the pointer as laggy again on `ul219-volgrp0` (`用触摸板，鼠标指针很卡`). What the counters say about
that boot, over ssh while the desktop was up (`logs/pointer-path-*` sampling and `machdep.*` reads at 10:0x-10:1x):

```
machdep.piano_dpu_direct_scanout: hits=2 fallbacks=17659 ... cursor=56 lease=247 dpu-off=17653 (everything else 0)
machdep.native_gop_cursor:        plane=on shown=1 swaps=57 moves=41 flips=17604 lossless=17602 copies=6
machdep.native_gop_gpu_presenter: offered=0 gpu_frames=0 cpu_fallbacks=6
PianoDpu: flips: 542 in the last 60 s (4278 in all: latch mean 6300 us max 12411 us)
PianoDpu: direct flip held: bad 8 flush 00000000 after 11870 us, fsr faults 00000000, underrun 00000000, producer 0, slot 2, shown 0
NativeGopDisplay: display fence watch: 21 ready, 1144 safety timeouts
```

Eleven DPU flips a second with `dpu-off` climbing at the same rate: every frame after the hold was copied to a window by the
CPU and flipped (map + clean mean 2.8 ms + latch mean 6.3 ms), which is what a pointer and a Dock animation feel like at
eleven frames a second. The GPU fences are not the bottleneck on this path: the copies waited a mean 2.1 ms and none gave up.

## Which gate answered off, and why the reopen that exists in the tree never ran

`requestDirect` answers off at `state != ready || !smmuOn || !directReopen()`. `state` is ready and the SMMU is on (the boot
measured its own translation), so `directReopen()` was saying no. Its first term is `directFaulted`, the "the panel itself
spoke, never reopen again" verdict. On this line there is exactly one way to set it: `retireDirect()` passes
`shadowFaults || shadowLate != 0`, so **an underrun seen while the handoff back to the boot framebuffer latched** - this
round's timing, with the boot framebuffer already on the panel - was promoted to a permanent verdict. `closeDirect()` also
only prints when the holds reach `directReopens + 1`, which never happens once `directFaulted` is set, so 17,653 off answers
carried no reason at all. The same shape hid ul202's 7,500.

Two further asymmetries fell out of reading the terms in order: the four post-flush checks (`bad 1` no latch, `bad 2` SMMU
fault, `bad 4` underrun, `bad 8` producer verdict 0) all called `holdDirect(r)` with `faulted = false`, so a real SMMU fault
after the direct flush was *not* permanent while a timing miss on the way out was; and the watch's `closeDirect(true)` said
nothing about what it had seen.

## Changed

`dpu` (63ea8f80): the panel keeps its own verdict and loses none of it - an SMMU fault after the direct flush and either term
the watch sees with a direct surface on the panel stay never-reopen; an underrun on the shadow handoff, a shadow handoff that
did not latch, and the no-latch and producer-verdict holds close the round and let the cool-down offer a base again. Every
close names its term once (`direct route closed by an underrun on the shadow handoff: hold 1, 5000 ms of cool-down...`), and
the first refusal per term names the gate that is holding the route closed with the holds, the slot states and the cool-down
elapsed, which is what neither ul202 nor ul219 could say.

Host side (`tests/dpu_flip_host.cpp::testDirectCloseReasons`, run against both headers on `mac-lan`): the underrun case
reopens after the cool-down (`requestDirect == kPianoDpuFlipShown`) and the watch-fault case does not, in either direction.
The pre-change `DpuFlip.h` fails six of those checks, including the reopen itself; the changed one passes the whole B1b suite
(`PianoDpu B1b host tests: all passed`) and `build-native-piano-dpu.sh` runs the other eleven suites before the objects.

## To be run

`ul220-directreopen` - the same kernel as ul219 and the same `k27-volgrp-ids=0`, with the PianoDpu objects rebuilt from
63ea8f80. Grades: the console carries the close and reopen lines; `hits` climbs instead of stopping at 2;
`dpu-off` stops growing; the DPU flips a second go from eleven towards the mode's 120 (or 60) with no whole-panel copies per
frame. Not addressed by this change, and the next question after it: why `bad 8` spoke at all - the producer verdict reading
0 on the second direct base, with `piano_gpu_refusals` showing WindowServer resident on slot 0 and
`display fence watch: 21 ready, 1144 safety timeouts`.
