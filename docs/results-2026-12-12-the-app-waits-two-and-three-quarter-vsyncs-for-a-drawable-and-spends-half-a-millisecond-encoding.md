# The app waits 2.4 to 2.9 vsyncs for a drawable and spends half a millisecond encoding

Date: 2026-12-12. Board `7ccdd855` on `ul245-control.img`, one boot, probe schema 3, `voted 160 MHz` for the runs that carry a band.

## 1 The question left by the third-vsync file

`docs/results-2026-12-12-the-display-link-lands-on-the-third-vsync-and-the-kext-is-not-what-waits.md` section 7 inferred a 45 ms park
inside the app from the gap between the display-link callback and the command-buffer commit. That gap also contains the encode, so the
park was an upper bound rather than a measurement. The fix was one stamp: take the time when `nextDrawable` returns
(`piano-frametime.m:454`), keep it as `drawable_acquired_s`, and report the wait and the encode separately.

## 2 What it measured

Two runs of the daily probe (`/Users/Shared/park-band`, `.shots/ft/park-band`) with a full-screen 3-drawable chain at 60 fps asked:

    run   submitted   link Hz   park p50   park p95   encode p50
    1     2015        33.6      22.2 ms    54.7 ms    0.3 ms
    2     1756        29.2      23.7 ms    56.5 ms    0.6 ms

At 8.33 ms per vsync the median wait is 2.7 vsyncs and the encode is a twentieth of one. The same stamp was not needed to see the
older sets: `submit - callback` is the park plus encode, and encode is under a millisecond, so recomputing that difference across the
runs already on disk gives the park directly.

    set                    asked   park p50   park p95   link Hz
    control-back           60      19.0-19.9  47.8-54.5  37.8-38.5
    control-daily          60      23.2-23.9  51.4-52.0  32.4-33.3
    tiny drawable          60      15.2-22.6  45.2-51.3  29.9-34.0
    fps 120 asked          120     24.5-24.6  51.9-58.0  29.3-31.4
    native-gop-relbuf-*    60      26.4-57.9  58.2-58.3  20.9-26.1

Two things in that table are worth more than the median. The `relbuf` sets sit at p50 57.9 ms with p95 58.3 ms - a hard ceiling seven
vsyncs deep, not a spread - so publishing a release-buffer time does not add variance, it replaces the queue with a fixed wait. And
the park does not fall when the drawable shrinks (tiny is inside control's range), which is the same conclusion the byte-cost run
reached from the other direction.

## 3 What follows

The driver is not holding the surfaces longer than it can avoid. A flip completes into the family at the latch
(`NativeGopDisplay.cpp:4270`, `swap_complete_gated` after `fPipe.swapDone`), 54 us after submit on the same boot, and the frame is on
the panel at the moment the family is told. Everything below the 2.4-2.9 vsync floor would mean handing WindowServer back a surface
the panel is still scanning out, which is corruption rather than a speedup.

So the remaining jank is not on the path this probe covers, and a claim about the desktop refresh rate should quote the park and the
link together: about 30 new surfaces a second at a 22 ms park. The next unexplained driver-side work while a client draws is the
11.2 requests a second that page to boot with no surface (`DpuFlip.h:1193`); the window for measuring it is the same one this probe
already opens.

The probe binary on the board is `/Users/Shared/piano-frametime`, SHA-256 `ed4d55f464eb62a3bd70ddfb26a64315bafadb94f3c9cb410e507ab505719c40`
(schema 3); the schema-2 copy it replaced is `/Users/Shared/piano-frametime-schema2`. Host tests (`make test` in
`tooling/native/piano-frametime`) pass, and `presentation-band.py` prints the two new columns and scores `park_p50` across sets.
