# 2026-12-11 - nothing in the driver is late, so the 30 Hz the clients see is the tick we stop when nothing moves
> Void as an explanation (same day, 06:3x): the A/B this file pre-registered came back the wrong way round - the installed set also reads 119.90 Hz at the client on a fresh boot. See the Correction at the end of docs/results-2026-12-11-the-stopped-tick-really-was-the-30-hz-cap-and-freeing-it-collapses-presentation-to-three-a-second.md.


Read on `ul227-fencewhy` after the morning's present measurement (`docs/results-2026-12-11-the-panel-takes-a-new-surface-8-5-times-a-second-and-two-thirds-of-every-frame-is-spent-before-the-flip-is-asked-for.md`), which left 67 ms of every 83 ms unaccounted for.

## A correction first

That write-up says stacks are owed because `sample` cannot run on this boot. It was wrong: the two attempts that wrote nothing ran it as `piano` through `launchctl asuser`; run as root it works and produced a 257 KB and a 470 KB sample on the first two tries. Read this file instead of that paragraph.

## The driver answers for the time it is not holding

The periodic `NativeGopDisplay` report, read straight out of the unified log for the windows measured:

```
swaps from submit to programmed mean 35 us max 35 us, 0 unmatched PROGRAMs      (three consecutive windows; 46/41 us in others, one 17004 us)
scheduling: 0 copy wakeups over 20 ms (longest 0 ms), 0 VBL ticks over 20 ms late (latest by 0 ms)
```

and no `copies waited for the GPU's fence` line at all in those windows, which is the report's own way of saying the fence-wait count for the window was zero - although the boot total for that same line stood at 14,366 waits of 3 ms or more earlier in the day. Submit-to-programmed is tens of microseconds, no VBL tick is ever 20 ms late, and the copy threads are not being woken late. The 67 ms is not being spent in this driver.

`piano-gpu-delay=20` in the boot arguments is not a per-frame cost either: it is a one-off wait before the GPU survey or bring-up (`PianoA830.cpp:18`, `:2928`).

## What the compositor is doing during those 67 ms

A 12 s sample of WindowServer taken while the frame source ran: `com.apple.coreanimation.display.primary` spent 1858 of 1861 samples in `mach_msg2_trap`, and the IOMFB server thread body 1858 of 1861 there as well; the plugin's own `metal2vulkan-queue-wait-0` and `metal2vulkan-scheduler` were parked in `__psynch_cvwait` for 1860 of 1861. In the few samples where anything display-related was actually executing, both sides were blocked on the same mutex:

```
1 WS::Displays::SLCADisplay::render_update -> MetalContext::Flush -> -[NBCommandBuffer commitAndWaitUntilSubmitted]
    -> -[NBCommandBuffer waitUntilScheduled] -> nmb_command_buffer_wait_scheduled -> __psynch_mutexwait
3 display_timer_callback -> CA::WindowServer::IOMFBServer::vsync_callback -> _pthread_mutex_firstfit_lock_slow -> __psynch_mutexwait
```

The display thread is not computing; it is waiting for a message, and `vsync_callback` - the only thing that tells CoreAnimation what the panel's rate really is - fires rarely enough that twelve seconds of sampling caught it three times, each time queued behind that lock.

## The one place in our own tree that can turn 120 Hz into 30 Hz

```
unsigned vbl = fDamageMode ? 2 : 1;                     // NativeGopDisplay.cpp:1701
fVblDarkStop = vbl != 0 && !fExternal;
fVblIdleStop = vbl >= 2 && !fExternal;                  // :1703
```

`native-gop-display-damage` defaults to 1, so `vbl` defaults to 2 and `fVblIdleStop` is armed on the installed set. With it armed, `vblIdleStops()` sets `fVblIdle`, and the tick body then does this (`:2669`):

```
if (fVblIdle) { ... if (fVblankArmed) vblankArm(false); fVBL->cancelTimeout(); fVBLDue = 0; return; }
```

That is: as soon as the swap queue drains, the driver stops the refresh tick and disarms the vsync source, and it says so - the report line reads `stops while nothing moves (native-gop-display-vbl=2)`. A client's display link is paced by the vsync stream, so a stream that halts between frames is exactly how a panel that ticks at 120 ends up handing a visible, non-occluded window 30.5 callbacks a second. Both probe stages measured 30.5 Hz.

## The A/B this pre-registers

`ul228-vblrun` (`917051ae1faa161ce49d00a47c824fde6dc1e270b67f713474ff58cdf4adece0`): the installed base `ul206-net188`, the same `out/k27/kc-ul227.bin` kernel cache and the same kexts as the board already runs, and exactly one added word - `--arg native-gop-display-vbl=1`, which keeps the dark-panel stop and drops only the idle stop, so the tick runs while the display is on. `arg_edits` records `add: [k27-volgrp-ids=0, native-gop-display-vbl=1]`, `drop: []`.

Predicted, before booting it: the frame source's `display_link_target` leaves 30.5 Hz and moves toward the 120 Hz its own `preferredFrameRateRange` asks for, and the panel's new-surface cadence rises from 7.896 Hz. If neither moves, the idle stop is exonerated with a number attached, and the next suspect is the frame-info line that answers `Unsupported` (so CoreAnimation never registers a frame-info consumer and every `presentedTime` stays zero, `docs/drivers/presented-time.md`).