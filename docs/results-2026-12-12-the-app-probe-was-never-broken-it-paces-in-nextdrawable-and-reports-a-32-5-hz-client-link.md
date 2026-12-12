# 2026-12-12 the app probe was never broken: it paces inside nextDrawable and writes once, and what it reports is a 32.5 Hz client link

Two verdicts from this morning are withdrawn, and the numbers the probe gives instead point at one thing.

## 1 `piano-frametime` runs; the harness was reading it before it finished

`docs/results-2026-12-12-two-panel-counters-agree-the-low-flip-rate-is-demand-and-the-app-probe-never-gets-a-drawable.md` said the
submit-load probe blocks for ever in `-[CAMetalLayer nextDrawable]` and that the last two weeks of presentation numbers are
unreproducible. It runs fine. Two things made it look dead:

* the report is written **once, at the end** of the window (`piano-frametime.m:625`, `ft_write_json` after the loop), and `--seconds`
  will not go below 60 - every check made at 25-40 s was reading an empty `ft.json`;
* `nextDrawable` *paces* by waiting for the next target presentation, so a healthy 60 fps client spends most samples in
  `CAMetalLayerPrivateNextDrawableLocked -> _dispatch_semaphore_wait_slow -> semaphore_timedwait_trap`. That is what the 27 of 28 and 9
  of 13 sample counts were measuring; the `metal2vulkan-queue-wait-0` thread parked in `dw_wait_fence_locked_free` is the idle queue
  worker, not a stuck fence. `PianoA830: row0 GPU SLP` between runs is the GPU at rest, as it should be.

Booted on `ul237-flip0` (boot `1797040017`, `live args: MATCH`), started as a `gui/501` LaunchAgent with a 70 s window
(`/Users/Shared/p17/ft.json`, 289,551 bytes, copied to `.shots/ft/ft-ul237.json`), `--fps 60 --seconds 60` -

```
counts:   submitted 1950, gpu_completed 1950, gpu_errors 0, ticks_without_submit 1, backing_surfaces 3,
          display_link_callbacks 1951, zero_presented_time 1950, missing_present_callback 0
link:     before duration_hz 120.0 (preferred_range 60), after no_link
link target cadence 32.49 Hz over 1949 intervals, missed_vsync 1484, p50 within 20-25 ms, max 73.95 ms
panel:    latches 23.19 Hz, latch mean 4.40 ms, frame_delta_counts [1381 no-new-frame, 11 one-frame]
mode:     3200x2136@120 before and after, unchanged; window visibility_lost false
```

So the Metal path submits and the GPU completes every submission (1950 of 1950, no errors). What limits an app is the **client display
link at 32.5 Hz** while the panel scans at 120, and every completion still carries `presentedTime = 0` (`zero_presented_time` 1950 of
1950) even with frame info mode 1 on and the driver reporting 946 swaps with their latch and 0 send errors. An animation that asks for
60 gets 32.5, and the panel latches a new surface 23 times a second - which is the 卡 the owner sees, with no crash involved.

## 2 The tick that stops while nothing moved is running *during* a submitting client

The driver's own period line over the same window -

```
09:47:43 period 10007 ms: 554 VBL ticks, 185 times the tick stopped while nothing moved
09:47:53 period 10006 ms: 777 VBL ticks, 254 times the tick stopped while nothing moved
```

- the tick is being stopped roughly a third of the time (185 of 554, 254 of 777) while a client submits on every callback, which is
about the loss needed to take 60 down to 32.5. The default is `fVblIdleStop` at `native-gop-display-vbl=2`
(`NativeGopDisplay.cpp:1723`, `= vbl >= 2 && !fExternal`); `=1` keeps the tick running while the display is on and `=0` always. The
2026-12-11 06:3x round with `=1` did move the client link 30.5 -> 119.93 Hz, and called the panel side 2.97 Hz from `flips` and
`clean: shown` - counters this file and `docs/results-2026-12-12-...` both say are not presented-frame counts. With the probe working,
the same argument can be graded on `link target cadence_hz` and `panel.latches.cadence_hz` in one run.

## 3 Next

One word on the daily base: `native-gop-display-vbl=1`. Built as `ul243-vbl` from `ul237-flip0`'s record
(`build-k273-esp.py --arg native-gop-display-vbl=1`), graded on the probe in one boot: the client link should leave 32.5 Hz, and the
panel's latch cadence must rise with it rather than fall - that is the failure mode 12-11 reported, and the probe is now the instrument
that can tell a real collapse from a bad counter.
