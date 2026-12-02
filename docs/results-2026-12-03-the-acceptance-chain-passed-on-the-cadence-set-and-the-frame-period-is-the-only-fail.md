# 2026-12-03 05:40 the acceptance chain passed end to end on the cadence set, and the frame period is the only FAIL

`tooling/native/overnight-suite.ps1 -Prefix ul73acc` ran unattended on the installed set `ul73-cadence.img`
`7997db08882e60149beb1122faf8b08fc3ffdf00342465e5f1bd79f8b25d3a86` (`boot_a` `df6d5a18...` untouched) from 05:00:31 to 05:35:20 and printed
`suite done, failures=0`. The record built from those legs is `logs/ul73acc-acceptance.md`; what it says, requirement by requirement:

- **Three cold boots, three different paths, all PASS**: `cold1` `shutdown -r +1`, `cold2` the console's `reset`, `cold3` through ABL
  fastboot. Each wrote a marker on Data before the reset and read the same md5 back after (`8fdd8993...`, `9802247c...`, `68904c82...`), each
  boot was declared healthy by `piano-boot-guard` (`healthy after 180 s, restart reason normal`), and the store resumed every time
  (`Data store state 2 ... first LBA 117735999, 6291456 pages, seed b2583ea5`).
- **Two round trips macOS <-> HyperOS, PASS in both directions** (`sw1-android`, `sw1-macos`, `sw2-android`, `sw2-macos`), and HyperOS came up
  as the same build every time: `ro.build.version.incremental = OS3.0.309.0.WPYCNXM`, `boot_completed=1`.
- **A PMIC-level hard reset in the middle of a live write survived**: 1954 writer lines before the reset, board gone after 5 s, macOS back
  61 s after the reset, every marker still there, the writer continued to 2072 lines, `restart reason: 0`.
- Daily instruments on the same set: touch `stage: 7` with 4048 decoded frames, single-frame hardware decode of a 1920x1080 track into an
  IOSurface, class A / passd policy `PASS ... still-loaded=0`, Wi-Fi on real traffic, GPU/store/battery lines recorded.
- The slot credit did what it always does - `slot a` went `successful=no, retry=6` on the way into HyperOS - and the suite's closing
  `slot re-arm` put it back (`writing bit 54 of boot_a in both GPT copies`, then `done: re-armed and back in macOS`). Until macOS itself marks
  the slot, that re-arm is part of every chain and the counter has to be watched, not assumed.

The only FAIL in the record is `presented cadence while animating`: **60 Hz, with WindowServer at 7.3 % CPU**. That last number is new and it
kills the last excuse. Every other state tried tonight - WindowServer saturated at 111 %, idle at 0.6 %, GPU at the 222 MHz floor and pinned at
900 MHz, census writers on and census writers off, one window and several - gives 57.9 to 58.2 Hz at the glass, so the frame period is not
produced by load, by the clock, by the driver or by the diagnostic code. What remains standing is the serialized commit
(`docs/results-2026-12-03-the-display-thread-waits-in-our-own-commit-and-nothing-on-the-dpu-side-is-late.md`) and the pipeline change that
would break it (`docs/display-hold-on-piano.md`).

Three rows are open for reasons that are not failures of the tablet: `audio state` and `continuous on-screen playback` are the owner's
quiet-hours legs (09:00-22:00) and were deliberately not asked for at 05:38; the touch axes are graded from the owner's own hand at
23:45 on the previous set, and the record calls that `inconclusive` because the fresh hand test has not been repeated on this set.
