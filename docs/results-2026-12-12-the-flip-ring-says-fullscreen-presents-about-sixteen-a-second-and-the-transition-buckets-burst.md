# 2026-12-12 the flip ring says fullscreen presents about sixteen a second, and the transition buckets burst instead of flowing

Machine: ul241-motion, board `7ccdd855`, macOS 27.3 (26C5035r), booted 08:31:59 after the session-heal reboot below.
Legs: `/Users/Shared/p7` (single clean run, dumped 08:45:24) and `/Users/Shared/p9` (same leg plus `-T 9 -E media.js`),
harness `/Users/Shared/piano-fs-loop` with `-w file:///Users/Shared/video-overlay-repro.html -f piano-1080p30.mp4
-n 6 -p 6000 -d 60 -P -F`. The page's own element is
`<video src="piano-1080p30.mp4" autoplay loop playsinline muted>`, so the clip is presented by WebKit, not by the
harness: the harness's `-f` player is the audio leg and stays at `pos=-1.00` unless `-s` starts it.

## The panel's own record

`machdep.piano_dpu_flip_ring` (8192 records, no wrap in these legs) mapped onto the leg's own clock
(`kern.boottime` plus the harness's `fs: start epoch`):

| window | records | rate | gap p50 | p95 | max |
| --- | --- | --- | --- | --- | --- |
| idle desktop, 20 s before the leg | 313 | 15.7 /s | 33 ms | 233 ms | 1250 ms |
| fullscreen held, 5.6 / 5.9 / 5.8 s | 87 / 96 / 95 | 15.5 / 16.3 / 16.5 /s | 58 ms | 133 ms | 200 ms |
| windowed held, 6.2 / 6.3 s | 67 / 57 | 10.8 / 9.0 /s | 33-41 ms | 241 / 425 ms | 625 / 650 ms |
| each 3 s window around a toggle | 44-56 | 14.7-18.7 /s | - | - | 175-791 ms |

Fullscreen is the steadiest window of the three (p95 133 ms, max 200 ms) and the fastest, but it holds at about
16 presents per second, which is the same rate an idle desktop reaches. The client's `CVDisplayLink` in the same seconds
reports `dl=120.0`, and in the seconds bracketing a toggle it swings to 140/83, 152/91, 140/94 - bursts then deficits,
while the AppKit span itself is complete (`fs: transition enter 1201 ms frames 144 of 144`). The `fs: profile` buckets say
the same thing per 100 ms: `enter 100ms min 0 med 23: 31 33 10 24 21 1 22 6 26 24 19 23 1 29 25 24 21 21 0 30`. A 100 ms
bucket of 0 or 1 next to one of 30 is what the owner feels as a hitch, and it is not the animation dropping its frames
overall - it is the delivery arriving in lumps.

This is the same deficit measured from the other side on 2026-12-04
(`docs/results-2026-12-04-the-flip-path-latches-two-thirds-of-the-vsyncs-and-the-copy-path-halves-again.md`): at-the-glass
70-80 Hz against 120 offered, repeating gaps `8.3 8.3 14.1 19.2`, blamed on a flush that misses the imminent vsync and
blocks in `DpuFlip`'s `waitLatch()`. That instrument counted vsync callbacks; this one counts the driver's own flip
records, and 16/s against 70-80/s is too large a gap to call the same number. Before anything is changed in
`package/NativeGopDisplay` or `package/PianoDpu`, run `piano-frametime` over the same leg so both counters describe one
run, and let the at-the-glass count decide whether the ring under-records (a copy-path present, which the 12-04 table
already calls counter-blind, would look exactly like this).

## What the legs cost, and what they taught

- The 07:42 and 08:30 WindowServer crashes both happened inside these legs (`tu_cs_add_entries` from
  `tu_CmdExecuteCommands`, same signature as the 2026-12-12 07:42 report), so fullscreen toggling is a reliable route to
  that crash. The session-heal reboot turned the 08:30 one into ninety seconds of downtime instead of a parked panel.
- `fs.out` also carries `TU: error: NativeAdreno: BO clear early (under the retire lock), from the default` twice per
  leg. That line has been on the unit since 2026-12-01, recorded three times as a lead and never chased; it names the
  buffer-object lifetime, which is the same object a `tu_cs_add_entries` fault would ride on.
- `launchctl asuser 501 launchctl submit` answers `last exit code = 78: EX_CONFIG` when the job's `-o`/`-e` path is in a
  root-owned directory: launchd cannot open the output files as the target user. The leg directory needs
  `chown piano:staff`. `submit` also respawns the job when it exits, which is what produced the double `fs: start` in the
  08:41 log; `launchctl remove` before the leg ends.
- `/private/tmp` is gone after a reboot, so a probe that measures there loses its evidence exactly when the unit self-heals.
  Legs now write under `/Users/Shared`.
- `-E @file` with a page probe came back `fs: eval at 9964 -> (nil) error=A JavaScript exception occurred`, so the page's
  own `currentTime` is still unread; `piano-frametime` or a `-s` audio leg is the way to prove the clip advanced.

Left on the unit: `/Users/Shared/p7` and `/Users/Shared/p9` hold `fs.log`, `fs.out`, `ring.txt`, `clock.txt` for the two
legs; `/usr/local/bin/gop-flip-ring --selftest` passes on the unit and the ring is registered
(`piano-dpu-flip-ring=1` in the installed ADT).