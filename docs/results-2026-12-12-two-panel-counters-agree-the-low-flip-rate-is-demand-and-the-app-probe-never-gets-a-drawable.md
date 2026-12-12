# 2026-12-12 correction: the two panel counters agree, the low flip rate is demand-side, and the app probe cannot get a drawable at all

Read this together with `docs/results-2026-12-12-the-flip-ring-says-fullscreen-presents-about-sixteen-a-second-and-the-transition-buckets-burst.md`;
that file's headline (fullscreen presents about 16/s) is not usable on its own, and this file says why and what replaced it.
Machine: ul241-motion, board `7ccdd855`, macOS 27.3.

## The ring is not under-recording: the DPU's own cadence sampler says the same thing

Measured over one 45 s fullscreen leg (ring totals read before and after, cadence lines taken from the same slice of the
resident console log):

    ring   total 14335 -> 14738 in 45 s              = 8.96 flips/s
    PianoDpu: cadence 111: 10000 ms: 90 flips (8.9/s),  0 again, 69 gaps; iv n 21 p50 99999 us
    PianoDpu: cadence 112: 10000 ms: 191 flips (19.0/s), 0 again, 56 gaps; iv n 135 p50 16750 p95 99999 us

Two independent counters in `package/PianoDpu` agree to within the window they measure, so the ~9-19/s is what the panel is
really being asked to commit at that moment. The 97.9/s line the same sampler printed at 08:33 belongs to the boot after the
session-heal reboot (`cadence 3`, 73 s after boot, while Dock, Finder and Spotlight were all drawing at once), so it is not a
steady-state capability either. What this removes is the idea that 16/s and the 2026-11-29 figure of 61.45 Hz new-surface
flips (`docs/BACKLOG-hardware.md` B1d) are the same quantity measured twice: those 61.45 Hz were reached **while
`piano-frametime` was submitting continuously**, and a rate measured with nothing submitting measures demand, not ceiling.

## The instrument that used to load the pipe now blocks on its first drawable

`/Users/Shared/piano-frametime --fps 120 --seconds 60`, run as the console user through `launchctl submit`, produced nothing
in 229 s: 0-byte `ft.json`, 584 bytes of `ft.err` (startup lines only), no crash report in `/Library/Logs/DiagnosticReports`.
The ring grew only 12.5/s while it was supposed to be presenting. One `sample` of the blocked process (30 s in) shows where:

    -[Probe tick:] (in piano-frametime)
      -[CAMetalLayer nextDrawable] (in QuartzCore)
        CAMetalLayerPrivateNextDrawableLocked
          _dispatch_semaphore_wait_slow        9 of 13 samples

The GPU was idle the whole time (`R3b WORK submitted=0 completed=0`, `errors=0`, `timeout=0`, no SMMU fault, no hang
recovery in the console), so this is not the queue being slow: the app is waiting for a drawable it never gets. That
invalidates the whole chain of presentation-rate numbers that came from this probe on earlier sets, because the probe cannot
run on this one.

## The same build never tells CoreAnimation when a frame landed

`package/NativeGopDisplay/NativeGopDisplay.cpp:2243` reads `native-gop-display-frame-info` with **default 0 (off)**, and the
installed ADT's `piano-boot-args-macos` does not set it - the full set is 68 arguments and contains
`native-gop-display-120=1 native-gop-display-flip-lossless=1 native-gop-display-hz=120 native-gop-display-shot=1`, no
frame-info argument. `machdep.native_gop_frame_info_send=1` and `machdep.native_gop_frame_info_phase_us=500` are only the
sub-switches of that off-by-default feature. `supported_frame_info` (selector 74) is implemented and would enumerate
`Presentation_time` and `Presentation_delta` (`GopFrameInfo.h:25`, `NativeGopDisplay.cpp:7084`), and the enable predicate at
`NativeGopDisplay.cpp:2253` wants the 27.3 layout, a 120 Hz panel scanout and completion at the latch - which the installed
arguments already provide.

That connects two facts this repository has kept apart. `docs/BACKLOG-hardware.md` B1d records `presentedTime` reading 0 for
every probe drawable because CoreAnimation registers no consumer; what is measured here today is a CAMetalLayer client that
cannot get its first drawable back. Both are downstream of the display driver never telling CoreAnimation that a frame
landed, and one argument - `native-gop-display-frame-info=1` - is what makes the driver say it. Nothing is claimed for it
until it runs; the enable path also has a reason to refuse (`off: needs the 27.3 layout, 120 Hz panel scanout and completion
at the latch`), and the log line at `NativeGopDisplay.cpp:2256` prints which branch was taken.

Next round, in this order, on the installed set so only the argument changes: edit the ADT with
`tooling/adt/adt-from-img.py` / `tooling/adt/boot_args.py`, rebuild the ESP image, write with
`tooling/native/esp-write-round.ps1 -ESP <img> -Expect <sha256> -Tag ulNNN`, then read the `frame info:` line out of the boot
console (`piano-console.ps1 -Port COM5 -Line log -NoReply`); if it says `on`, run `piano-frametime` again and the graded
question is whether `nextDrawable` returns and whether `zero_presented_time` leaves 100 %; only then put the fullscreen leg
back on the same boot so the ring and the app cadence describe one run.

## The self-heal worked a second time without being asked

    09:10   session lost on its own (third WindowServer crash today, again inside a fullscreen-toggle leg)
    09:11:06 heal: console=root want=piano miss=6 up=2347s heals=0 - rebooting, auto-login runs at boot
    09:12   console=piano, Finder up, nobody near the unit

Fullscreen toggling is now a three-for-three route to the WindowServer crash on this build, so any leg that uses it should be
run expecting a reboot, with evidence written under `/Users/Shared` and the console capture live.