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

## Settled the same night: the driver path latches 56 flips/s on a two-frame interval, and the animation starves upstream

`piano-dpu-cadence=10` was on all along, and a 90 s piano-frametime run at 04:49 put its lines on the console
(`logs/usb-console/resident/com-1209-0444.log`):

    cadence 77: 10000 ms: 559 flips (55.8/s), 0 again, 0 gaps; iv n 559 p50 16750 p95 25250 p99 25250 max 33338 mean 17889 us; bands 0/0/481/74/4/0; thr 4
    cadence 81: 10025 ms: 560 flips (55.8/s), ... p50 16750 p95 25250 ... bands 0/0/483/71/6/0; thr 4

The interval percentiles are whole multiples of the 8.33 ms period (p50 16.75 ms = two frames, p95 25.25 ms = three) and the
<=9.5 ms band is empty at every period: **no flip ever lands on the frame after the previous one**. With a 55.8/s rate that is
the two-frame pipeline working as well as it can, so the DPU side holds 60 fps, not 120, and what it needs to do better is
take a swap that arrives after the last latch and still make the next deadline - the idle line's `arrive p50 10750 p95 46750`
is the frame being handed over 10.75 ms after the previous latch, one deadline late, every time.

The animation is a different limit again: 55.8/s is what the driver does when a presenter keeps frames ready, and the
fullscreen animation only got 12.6/s. Between them sits the producer: `piano-frametime` never waits on anything but the
display link, while the transition makes WindowServer hand over a frame every 78 ms with the CPU at ~97 % of a core and no
hot user-space leaf - the shape of waiting on the GPU rather than computing. That is the next thing to measure, not the flip
path: the fence waits, not the latch.

One correction to this note's own open question. The counter `vsync interrupts N (live)` is not the panel's frame rate:
`DpuFlipRing.h:27` says it counts "vsync interrupts that woke the latch wait", which is why it moves about once a second on
an idle desktop (one flip per minute) and 88/s under a 38-flip/s load. The VBL tick and the refresh contract are not in
question by that number, and the panel's own 120 Hz is separately held by the DPU snapshot (`mode: live 120 Hz`,
`intf1 frame 14389` advancing at the panel rate).

## Correction the same hour: the animation runs at 60, not 13, and the two-frame pipeline is the whole story

Two of this note's measurements were taken while nothing was animating, and the 12.6/s was averaged over a stage in which the
animation only occupies part of the time. Both are corrected here, and the corrected reading is simpler.

The runs that reported a quiet WindowServer (the 04:43 `sample` and the first GPU-read attempt) never animated: `piano-fs-loop`
has to run inside the GUI session, and started as root it dies at `nohup: can't detach from console`, which its own log showed.
Started the way the ladder starts it (`launchctl asuser 501 sudo -u piano sh -c ...`), the loop reports 10 fullscreen toggles, and
over the following 25 s WindowServer held 5.48 s of CPU (49.6 to 94.4 % as read by `ps`, 22 % averaged) while
`machdep.piano_gpu_busy` moved 1.50 s across 277 submits. Nothing is saturated; the machine is about 78 % idle during the animation.

With that run going, the driver's own cadence lines say what the animation costs (`logs/usb-console/resident/com-1209-0444.log`):

    cadence 87 cpu: latch p50 5250 p95 8000; arrive p50 18500 p95 45500 p99 75470 us
    cadence 88 cpu: latch p50 6750 p95 14000; arrive p50 17250 p95 50514 p99 50514 us

and the same window's `NativeGopDisplay: 226 swaps from submit to programmed mean 1024 us max 26160 us`. So one frame from submit to
latched is about 7 ms of driver time; the producer's next frame arrives 17-18 ms after the previous latch (p50), 45 ms at p95.

The arithmetic the ladder's 285 presentations really carries: the stage ran 22.6 s with six transitions of 785 ms, so the animation
itself held the panel for 4.7 s. 285 flips over 4.7 s is **60.6 flips/s**, and the idle desktop outside the transitions supplies the
rest of the window. The animation is not running at 13 Hz, it is running at **60**, on a panel latched at 120 - the same ceiling the
synthetic presenter hit (55.8/s, latched-flip interval p50 16.75 ms = exactly two frames, the <=9.5 ms band empty in every period).

So one thing explains the pointer, the animations and the transition: **every flip lands two frames after the one before it**, because
the next frame is handed over ~10.75 ms after the previous latch - past the 8.33 ms deadline - and `clean_queue_gated()` takes one swap
at a time (`if (kCurrentSwap ...) return false`), so a late arrival waits a whole extra frame. What to change is that handshake, in
descending order of cheapness: tell the producer its frame is done at the vsync rather than after the 5-7 ms latch wait finishes; let a
queued swap be programmed for the next vsync while the current one is still on screen; and only then look at the timed-present estimate
(`native-gop-display-timed-present`, default 2) that paces the present stamp.

`vsync interrupts` stays as corrected above: it counts the interrupts that woke a latch wait, not the panel's frames.
