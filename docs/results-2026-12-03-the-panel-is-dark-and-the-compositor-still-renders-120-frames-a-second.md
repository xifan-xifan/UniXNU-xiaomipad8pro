# The panel is dark and the compositor still renders 120 frames a second, none of them latched

Boot set `ul84-nocontract` (ESP `c5d688bd1a3ba2b09c0c2c39be7a86e5ce6f2c9a5f5a4b13e0b0b3d9a4d9c8e1`, plugin
`7fdff98d` / CDHash `134946df`), the same set that read 59.99 Hz at 13:20. About ten minutes after the last touch the
panel blanked by itself (`pmset -g log`: powerd `com.apple.powermanagement.delayDisplayOff`, `TimeoutActionTurnOff`;
the AC plan had `displaysleep 10`), and it never came back. `piano-frametime --list-displays` still calls the display
`active 1, asleep 0, online 1`, so nothing asks it to wake, while the display driver is plainly down: the DPU snapshot
at 2002984730 us reads `254 loads, 0 stores`, `flush 00000000`, `top intr en 00000000 status 28000300`,
`mdss intr 00000000`, and `clean: shown` sat at 24023 through a 5 s window - zero presentations at the glass.

With the panel in that state a `--fps 120 --seconds 60 --load 16` leg reads (`logs/ft-ul85link.json`):

```
display_link_target 119.92 Hz (7195 callbacks in 60.0 s), submitted 7194, gpu_completed 7194, gpu_errors 0
zero_presented_time 7194, presented cadence unavailable, glass 0 latches
link before the leg: duration 8.3333 ms = 120.000 Hz, preferred range 120/120/120
mode 12 3200x2136 reported_hz 120, and all 13 advertised modes report 120 Hz
```

So when no latch is required, CoreAnimation submits 120 frames a second through our own VBL arming and the GPU finishes
every one of them. This is the same window in which the driver takes the early exit in
`NativeGopDisplay::swap_begin_gated` (`fPowerPublished && !fPowerPublishedOn` stops the tick), which is why the
completion path never runs. Read against
[the earlier result](results-2026-12-03-the-display-thread-waits-in-our-own-commit-and-nothing-on-the-dpu-side-is-late.md),
where the glass took 116 refresh ticks a second and the compositor handed it something new on 58 of them, the
difference between 60 and 120 is now narrowed to the work a real latch asks for: not the CG timing publication
(every mode says 120), not `displayMinRefreshInterval` (0x2222222 = 1/120 s), not the VBL arming
(`fVBLDue = goprefresh::nextDeadline(...)` at one `fRefreshHz` period, `NativeGopDisplay.cpp:1569-1573`), and not what
CoreAnimation is willing to do with a 120 Hz link.

## Keep the panel lit during unattended legs

`pmset -a displaysleep 0` and `pmset -a sleep 0` are set on this install, and a `caffeinate -u` does not bring a
blanked panel back (`clean: shown` unchanged 6 s after it). There is no wake source until the touch path works again,
so a blanked panel means a reboot. Any cadence reading that disagrees with the driver counters should be checked
against the new `display.asleep` / `display.active` / `display.online` fields and the `glass shown` delta before it is
read as a rate.

## Instrument changes in `tooling/native/piano-frametime`

`display_identity` now carries `asleep`, `active` and `online`; the report carries `link.before` (the link's own
`duration` and `preferredFrameRateRange`) and `available_modes` (every advertised mode with its `reported_hz`); and a
leg that latched nothing can be told from a leg that ran at 60 Hz. Note for the build host: the installed Xcode
carries the macOS 27.2 SDK, so `make MACOS_SDK=$(xcrun --sdk macosx --show-sdk-path)` overrides the Makefile's pinned
`macosx27.3`; `maximumFramesPerSecond` does not exist on macOS and `CGDisplayModeGetMinimum/MaximumRefreshRate` do
not exist either, so those facts are read as `duration` plus the per-mode `reported_hz`.

## After a reboot, the lit baseline, and what the tick counter says

`shutdown -r now` over ssh brings this boot set back into macOS in about 100 s, and the panel comes up lit. The same
leg on the fresh boot (`logs/ft-ul85lit.json`): link target 59.95 Hz (3598 callbacks in 60.0 s, p50 18.77 ms,
3602 missed vsyncs), glass 3812 latches in 66 s = 57.8 Hz, mode 12 still `reported_hz 120`. The driver's own 10 s
report over the same period says `8386 swaps submitted, 8382 shown, 0 dropped, 0 ticks stalled`, `0 copies`,
`at most 61 frames in a second`, and while the desktop is idle `period 42501 ms: 230 VBL ticks, 243 times the tick
stopped while nothing moved`.

So there is no free-running metronome to miss: with `piano-dpu-flip=4` the tick stops whenever the queue is empty
(`swap_begin_gated` passes `fFlipMode || fVblIdleStop`, which is why `native-gop-display-vbl=0` cannot hold it, as
[2026-12-01](results-2026-12-01-the-30-second-budget-made-real-time-playback-read-as-7-slow-and-the-vbl-tick-turns-out-to-follow-the-client.md)
already found), and the tick count equals the swap count. A frame's period is therefore one round trip - submit,
program, completion, swap-info notification, the next compose - and 16.6 ms of round trip is exactly the 60 Hz that
both the link and the glass report. Nothing in the DPU, the publication, or CoreAnimation's willingness is at 60: the
loop is serialised, and the dark-panel control above is the same loop with the round trip removed.

That puts the next change where `docs/display-hold-on-piano.md` already points - let a second frame be composed while
the first is still owned - and the open problem is the one the hold patch hit: getting WindowServer to run the plugin's
hold code at all.
