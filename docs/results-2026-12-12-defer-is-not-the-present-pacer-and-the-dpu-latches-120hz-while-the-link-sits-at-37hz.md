# 2026-12-12 `native-gop-display-defer=0` is not the present pacer, and the DPU has the headroom: it scans 120 Hz while the link sits at 37 Hz

The morning file left one lever named and untested: [the release-buffer A/B](results-2026-12-12-the-release-buffer-ab-stamps-forty-five-percent-of-presents-and-costs-a-third-of-the-client-link.md)
showed an idle desktop presenting at 32-39 Hz although the panel runs 120 Hz and the client asks for 60, and `defer` could not be
lowered on the treatment set because `gopframeinfo::enabled` requires `fDefer == kDeferAlways`. On the control set neither frame
info nor the callback exists, so the lever is free to pull: the submitted, link and latch columns do not depend on either.

## 1 One word, no recompiled code

`ul246-defer0.img` (`38a330558b3eb6e119bab5c905d3550d5d31b72732829256f908add7deee5389`) is `ul245-control.img`'s build record with
`--arg native-gop-display-defer=0` and the same kernel cache (`out/k27/kc-ul245.bin`) - no kext was recompiled - built 12:21 on
`mac-lan:~/Codex/tip-main` by `~/Codex/ul246-defer0-all.sh`, `check-daily-args.py` PASS. Written 12:30-12:39 by
`esp-write-round.ps1 -Tag ul249-defer0`, first boot `1797050316` 12:38:36, `live args: MATCH`, and
`kern.piano_bootargs | grep -c native-gop-display-defer=0` answers 1.

Three idle runs with Safari killed, in the same band the control's idle runs were taken (voted 160 MHz, `why=demand`):

| 60 s window | control (defer default) | `defer=0` |
| --- | --- | --- |
| submitted | 2322 / 2211 / 2180 | 2265 / 2305 / 2224 |
| client link | 38.72 / 36.86 / 36.34 Hz | 37.75 / 38.43 / 37.10 Hz |
| panel latches | 37.19 / 35.42 / 35.01 Hz | 29.97 / 30.97 / 28.25 Hz |
| presents without a time | 100.0% throughout | 100.0% throughout |

Submissions differ by 1% and the link by 1%, both inside the run-to-run spread; the latch column sits in the control's own measured
range (21.6 to 37.2 Hz across five runs, see section 6 of the A/B file). **Deferral is not what paces presentation**, so the morning
file's second open item is closed as a non-lever, and `ul246-defer0.img` is not the daily set: it buys nothing and moves a word the
accepted baseline was graded without. The board went back to `ul245-control.img` at 13:07 (`-Tag ul250-control-back`).

## 2 Where the time is not going: the flip path has room it is not using

The DPU's own counters were read twice, 60 s apart, with the probe animating (`clean:` block, `machdep.piano_dpu_snapshot`;
DpuSnapshot.cpp:224 labels `latched` as `stats.flips` and `to-boot` as `stats.toBoot`):

| counter | t | t+60 s | delta per second |
| --- | --- | --- | --- |
| panel frame counter | 60028 | 67251 (second window: 49124 to 56345) | 120.4 Hz of scanout |
| flips (`latched`) | 13900 | 15519 | 27.0/s |
| `to-boot` (a flip asked for with no surface) | 2595 | 3268 | 11.2/s |
| maps / evictions / skip | 2377 / 5012 / 8929 | 2967 / 6282 / 9284 | 9.8 / 21.2 / 5.9 per s |
| underruns, failed, alias-failed | 0 | 0 | 0 |

Read together with the probe's own count for the same window (submitted 37.7/s), the shape is unambiguous: 1619 flips plus 673
no-surface requests is 2292 flip requests in 60 s, 38.2/s, which is the submission rate. Every submission reaches the DPU as one
request, none is refused, nothing underruns, and the panel is scanning at 120 Hz the whole time with 89 of its 120 slots per second
empty. The ceiling is therefore upstream of the flip path - it is how quickly a present is retired and reported back to the client
that owns the display link - and not the panel, not the clean/qualification path and not the deferral mode.

For contrast, with no probe running at all the same window advanced `flips` by **1** in 60 s: an idle desktop really is idle, so the
27-37 Hz figures above are the ceiling of an animating client, not something the desktop spends when nothing moves.

## 3 What this file does not claim

The 11.2/s of no-surface flip requests is noticed, not explained; `DpuFlip.h::toBoot` is the path and nothing here says why
WindowServer asks for the boot framebuffer eleven times a second while a client is drawing. The retire-to-report latency is inferred
from arithmetic (37.7/s is 26.5 ms per present, just over three 8.33 ms vsync periods) and has not been measured per swap. No
fullscreen leg, no Bilibili clip and no sound leg was run in any of these windows.
