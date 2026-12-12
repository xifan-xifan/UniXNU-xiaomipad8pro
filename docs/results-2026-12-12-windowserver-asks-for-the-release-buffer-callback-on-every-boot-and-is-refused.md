# 2026-12-12 WindowServer has been asking for the release-buffer callback on every boot and being refused, and no client drawable carries a time

## What the board says

`log show --predicate "eventMessage CONTAINS \"relbuf\""` on the unit:

```
(NativeGopDisplay) NativeGopDisplay: gop-relbufinfo=1: inactive (requires published capability and the verified fixed 120 Hz frame-info flip path)
WindowServer[160:283] [com.apple.coreanimation:WindowServer] Display 1 relbuf info notification enable failed: 0xe00002c7
```

so WindowServer *wants* the release-buffer notification per display and gets a refusal, because the driver never publishes
`SupportRelbufInfoCb`. The gate was `fFrameInfoMode && fJobDone && !fDirectEnabled` (`NativeGopDisplay.cpp:2328` before this change):
frame info is on (`frame info: mode 1 phase 500 us send 1`, 1147 swaps reported with their latch, 0 send errors) and flip mode is alive
(`flip mode: 1159 swaps flipped`), so the refusing term is the direct-scanout route, which the daily line has had since ul221.

What that costs is visible from the client's side in the same runs -
`docs/results-2026-12-12-the-app-probe-was-never-broken-it-paces-in-nextdrawable-and-reports-a-32-5-hz-client-link.md`: a 60 fps CAMetalLayer
client got 1950 submissions, 1950 GPU completions, 0 errors, and `zero_presented_time` on 1950 of 1950; ul243 repeated it at 1981 of
1981 with the link at 33.02 Hz and the panel latching 23.24 new surfaces a second. The driver's own period line for that window is
`460 swaps completed once the copy thread was done (native-gop-display-defer=2), mean 11517 us max 25460 us after they were
programmed`. The latch time reaches CoreAnimation's *display* heartbeat through frame info; nothing carries a time to the drawable.

## The change

`GopRelbufInfo.h` holds the gate and names the first term that refuses it, and the driver now logs which one instead of one generic
sentence. `native-gop-relbuf-direct=1` asks for the capability *with* the direct route, default 0 - every unit that has ever run has
been the refused arm, and nobody has measured the other one. Host test `tests/gop_relbuf_info_host.cpp`, 8 checks, 0 failures, built
clean under `-Wall -Wextra` on the Mac.

## To be run

Build the collection, write a round of the daily base with `--arg native-gop-relbuf-direct=1`, and read three things in one boot: the
driver line `relbuf info: active`, whether WindowServer's `relbuf info notification enable failed` disappears, and `piano-frametime`'s
`counts.zero_presented_time`, `display_link_target.cadence_hz` and `panel.latches.cadence_hz` (baseline 1981 / 33.02 Hz / 23.24 Hz). If
the times appear and the link moves, this is the throttle; if the link stays at 33 with real times, the limiter is elsewhere and the
`defer=2` 11.5 ms completion wait becomes the next measured suspect.
