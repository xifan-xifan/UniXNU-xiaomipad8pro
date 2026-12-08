# 2026-12-09 the glass gets 13 frames a second during an animation while the client ticks at 121, and it is not the copy path

Measured on ul190-pointercadence (booted 04:12:46, board 169.254.9.199, refresh contract published:
`refresh contract: 120 Hz: timing element 120<<16, IOMFBDisplayRefresh published (min = max interval
0x2222222 32.32 s = 8333333 ns, 199999 mach ticks; step 0), VBL tick on absolute deadlines`).

## The number the owner feels

`tooling/native/cadence-ladder.ps1 -Tag ul190cad -Churn -Toggles 6 -PeriodMs 3000`
(`logs/ul190cad-cadence-1209-043800.log`), one stage 22.8 s of the real fullscreen animation:

- S1 as installed (direct flips): glass 285 presentations = **12.59 Hz**, client display-link median 121 over 18 beats,
  transition p50 **785 ms**, WindowServer CPU 96.9 -> 3.8 %;
- S2 every frame copied (native_gop_flip_lossless=0): glass **0 presentations = 0 Hz**, same 120 Hz display link,
  transition p50 766 ms, WindowServer CPU 36.4 -> 0.0 %;
- S3 restored: glass 327 presentations = **14.32 Hz**, display-link median 119, transition p50 785 ms.

A synthetic presenter that asks for 120 does better but not by much: piano-frametime --fps 120 --seconds 75 --load 4
at 04:45 moved PianoDpu to "**flips: 2004 in the last 60 s**" (33.4/s), latch mean 3966 us, max 16577 us. The idle
desktop latches 1 flip a minute.

## What this rules out

The copy path is not what the installed set does. The same PianoDpu line reads `copies avoided 14899, CPU time saved
~582670 ms (copies at **39499 us** mean minus 4511 ms of flip work)`, and NativeGopDisplay's own ten-second line at
04:35 says `0 copies mean 0 us (prepare 0 read 0 convert 0 write 0)` with 12186 swaps submitted and 12177 shown. So the
2026-12-09 03:18 note's framing - every frame composed by a 20.6 ms copy thread - is not true of this set: the
`format` refusals in machdep.piano_dpu_direct_scanout fall back to a lossless flip, not to a copy. Turning the copies
on by hand (stage S2) does not slow the panel down, it stops it: 0 presentations in 22.9 s at a measured 39.5 ms a frame.

WindowServer is not computing itself to death either. A 12 s `sample WindowServer` taken while the fullscreen loop ran
(`logs/ws-sample-0443.txt`) has the top of stack entirely in waits - mach_msg2_trap 35837, __psynch_cvwait 35832,
__workq_kernreturn 15353, semaphore_timedwait_trap 7222 - and `com.apple.coreanimation.display.primary`, the thread
that carries `CA::WindowServer::IOMFBServer::vsync_callback`, sat in `mach_msg` in 5118 of 5119 samples with one
callback seen. The 96.9 % CPU the ladder printed is spread over the worker queue; there is no hot leaf.

So the composition is waiting to be told, and the panel is being flipped about once per 30 ms: 4 ms of that is the latch
itself (cadence lines while idle: `latch p50 5250 p95 8250`, `arrive p50 10750 p95 46750`, latched-flip interval
p50 16750 us with 20 of 44 intervals in the <=9.5 ms band and 7 over 35 ms).

## What to read next, in order

1. `piano-dpu-cadence=10` is already in the boot arguments, and its `cadence N cpu:` line separates the two possible
   stories by itself: a big `arrive` (request after the previous latch) means the frames arrive late, a big `latch`
   plus small `arrive` means the flip is slow. The load-period cadence lines were not in the console capture taken
   tonight (logs/usb-console/resident/com-1209-0444.log only carries the idle ones), so the next round has to capture
   the console across the load - with the resident capture restarted first, since it rotated at 04:44:44 and missed
   the 33 flips/s window.
2. The DPU's own counter `vsync interrupts 33849 (live)` grew 1.0-2.1/s while the desktop was idle (33781 at 04:41:03
   -> 33849 at 04:42:09). At a 120 Hz panel either the counter counts only what it hands to a waiter, or the VBL tick
   is not running at one period per frame. That has to be settled before the tick, the contract, or the presenter is
   touched, because the same counter is the evidence both ways.
3. `piano-frametime` keeps reporting `link duration 0.000 Hz ... 26 advertised mode(s) at 90 Hz` and
   `presented cadence unavailable` (capture invalid) on this panel, so the client-side cadence has to come from the
   display link the ladder reads, not from the probe.
