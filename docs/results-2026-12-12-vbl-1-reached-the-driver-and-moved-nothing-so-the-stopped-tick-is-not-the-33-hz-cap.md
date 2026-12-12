# 2026-12-12 `native-gop-display-vbl=1` reached the driver and moved nothing, so the stopped tick is not the 33 Hz cap

The next round after `docs/results-2026-12-12-the-app-probe-was-never-broken-it-paces-in-nextdrawable-and-reports-a-32-5-hz-client-link.md`
was one word on the daily base. It is installed and it is inert.

## The round

`ul243-vbl.img` (`fb76ec629e56bf127d05755060ed34391b756fc7f40e5f55d8007081beec45ec`, 1 GiB) - `ul237-flip0`'s record plus
`--arg native-gop-display-vbl=1`, built on `mac-lan:~/Codex/upstream-tip` with
`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json tooling/k273/build-k273-esp.py`, written 10:05 by
`tooling/native/esp-write-round.ps1 -Tag ul243-vbl`: first boot `1797041130` at 10:05:30, `live args: MATCH`, and
`sysctl -n kern.piano_bootargs` contains `native-gop-display-vbl=1`, so the argument is in the merged line a kext reads
(`docs/results-2026-12-11-the-words-beyond-the-legacy-clip-do-reach-the-kexts-...`). The board is on this set now.

## What it measured, against the ul237 baseline of the same morning

Same harness (`gui/501` LaunchAgent, `--fps 60 --seconds 60`, `/Users/Shared/p17/ft.json`, copied to
`.shots/ft/ft-ul243-vbl.json`), same panel mode 3200x2136@120, `visibility_lost false` -

| | ul237 (vbl 2, default) | ul243 (vbl 1) |
| --- | --- | --- |
| submitted / gpu_completed / errors | 1950 / 1950 / 0 | 1981 / 1981 / 0 |
| display-link callbacks | 1951 | 1982 |
| client link-target cadence | 32.49 Hz | 33.02 Hz |
| missed vsync of those intervals | 1484 | 1619 |
| panel latch cadence | 23.19 Hz | 23.24 Hz |
| completions with `presentedTime = 0` | 1950 of 1950 | 1981 of 1981 |

The driver's own period line during this run still reads `798 VBL ticks, 296 times the tick stopped while nothing moved`. So the
2026-12-11 06:3x entry's "the tick really was the 30 Hz cap, 30.5 -> 119.93 Hz" does not reproduce under the probe, and that entry's
panel-side number (2.974 Hz from `flips` and `clean: shown`) is a counter this file and the 12-11 06:3x correction both distrust. That
entry stands as written; this is the measurement against it.

## What the instrument does say the cap is

One display-link callback per submitted frame (callbacks = submitted + 1) at 33 Hz, while the panel scans at 120 Hz and every Metal
completion carries a zero presentation time. The `sample` of the same binary shows those callbacks arriving through
`UpdateCycle::continueProcessing -> stepTransactionFlush -> CA::Display::DisplayLink::dispatch_deferred_display_links`, i.e.
CoreAnimation's own heartbeat on the app's run loop rather than a vsync-locked source, and
`link.before.preferred_range_*_hz` is 60 on a 120 Hz mode. The thing still missing per frame is the timestamp: the driver computes each
latch and publishes it through the frame-info schema (946 swaps with their latch, 0 send errors), but nothing carries it to the
drawable, so `presentedTime` is 0 on 1981 of 1981.

The next change is therefore in this tree rather than in a boot argument: take the latch time the driver already has and put it on the
swap-completion path that a CAMetalLayer client reads, so the presentation time is non-zero and CoreAnimation can lock its link to the
panel. `package/NativeGopDisplay/tests` is the host gate for it.

## Also closed by this round

`out/persistent/ul237-flip0.img` booted at 09:46:57 and the probe ran there exactly as well as it does on ul243 - so the bracket
hypothesis that the ul238/ul239/ul241 motion-snapshot line broke the probe is void, and the daily base stays on this line. Nothing
else from ul238-241 was lost: those rounds added snapshot diagnostics and a `piano-dpu-snapshot` rule, and the installed line keeps
`piano-touch-flip=0` as ul241 did.
