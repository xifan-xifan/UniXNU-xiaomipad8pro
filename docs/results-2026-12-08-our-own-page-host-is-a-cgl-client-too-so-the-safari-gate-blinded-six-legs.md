# Our own page host is a CGL client too, so the Safari gate blinded six legs before anyone looked at the crash directory

## The shape of the failure

ul182's page-hosted legs all came back without an answer, in three different words:

- `19:04:56 | fullscreen leg: done: INCONCLUSIVE (no fs: done within the window)`, and the same for both glass arms and both
  fence arms (four more legs, `logs/ul182acc-daily-glass-*-fsleg.log`, `logs/ul182acc-daily-fence-*-fsleg.log`);
- `verdict: UNKNOWN - the anchor was lit too rarely` for the windowed burst, the fullscreen burst and the alpha ramp
  (`logs/ul182acc-daily-plwd-pulse.log`, `-plfs-pulse.log`, `-plramp-pulse.log`);
- and behind all of it one number nobody had read: the twelve shots of the ramp burst are byte-identical
  (`Get-FileHash out/shots/ul182acc-daily-plramp-*.png` - one digest, twelve files; `out/shots/ul182acc-daily-plfs-1.png`
  has its own single-digest burst). A panel that holds one frame cannot show a page that pulses, so `UNKNOWN` was not a
  statement about alpha at all.

The first shot of the frozen burst says what the panel was holding: the desktop, and a dialog that reads
"piano-fs-loop" 的问题报告 / "piano-fs-loop"意外退出. The page host had died, so no page was ever on the panel.

## The report that had been sitting there since 19:21

    /Users/piano/Library/Logs/DiagnosticReports/piano-fs-loop-2026-12-08-192117.ips
    exception EXC_CRASH / SIGABRT
    __pthread_kill  abort  MTLReleaseAssertionFailure
    GLDDeviceRec::initWithDisplayMask(unsigned int)  gldCreateDevice  gfxInitializeLibrary
    gliInitializeLibrary  CGLQueryRendererInfo
    WebCore::collectScreenProperties()  WebKit::WebProcessPool::cachedScreenProperties()

That is the same abort as Safari's, from the same gate: `AppleMetalOpenGLRenderer` refuses to make a GLD device for a GPU
whose `supportsFamily:` answer it does not like, because the bundle on the medium stops before frontend 0015's caller half
(docs/results-2026-12-08-the-metal-bundle-on-the-medium-stops-at-frontend-0014-so-every-cgl-client-hits-apples-unknown-gpu-assert.md).
What was not known until now is that our own harness reaches that gate: `piano-fs-loop` hosts a `WKWebView`, and WebKit asks
CGL for the screen properties as soon as a web process pool starts. So every leg that needs a rendered page - the fullscreen
cadence, the pulse burst, the alpha ramp, the control boxes, the backdrop A/B, MSE - is downstream of the Metal gap, and each
of them reported its own symptom instead of that one cause.

## What the instruments do now

- `tooling/native/pulse-controls.py` folds a `frames: N read, M distinct` line into every burst, and when the burst saw one
  frame it says so plainly: `frames: 12 read, 1 distinct - the panel held one frame across the burst, so no shot of it could
  show a page that pulses`. Measured against the ul182 burst rather than imagined.
- `tooling/native/harness-crash.ps1` (new) asks the unit for the newest report of a named host written after this leg's
  launch and returns one line with the exception, the termination and the first frames. A leg that timed out can now name its
  dead host instead of saying `INCONCLUSIVE`. `fullscreen-leg.ps1` calls it on any INCONCLUSIVE round and
  `pulse-controls-check.ps1` on any burst that did not end in `verdict: PASS`.
  Validated against a fabricated report (the three branches: found, predates this launch, none) and against nothing else -
  the tablet leg that would exercise it for real is ul185 below.
  `tooling/native/tests/test_pulse_controls.py`, `test-leg-paths.ps1`, `test-fsleg-grader.ps1`, `test-fsleg-feed.ps1`: green.

## The arm that tests the gate without the Mesa pin

`piano-gpu-gl=0` (`package/PianoA830/board/PianoA830.cpp:3394`) removes `IOGLBundleName`/`IOGLESBundleName` from the
accelerator's published personality, so 27.3's renderer discovery enumerates zero GL renderers, `gldCreateDevice` is never
called and the assert path disappears for every CGL client at once. Its cost is legacy GL only (`CGLChoosePixelFormat`
answers nothing, which is what VLC's caopengllayer and mpv `vo=gpu` need); Metal and the ANGLE-backed WebGL that WebKit
actually composites with are on a different door.

- `ul185-nogl.img`, sha256 `c74b0c8b62b469d026407b238a56be1038c0c7e6906615801750e798dc7b25fb`, built on mac-lan from
  `out/persistent/ul182-cursor-flip.json` with `--arg piano-gpu-gl=0 --carried-store`: same kernel (d9091abf), ADT
  (9c3adc41), trust cache and seed `b2583ea517732505`, store still bound to `linux_data` LBA 117735999-124027647. The one
  variable is the boot line, whose reassembled ADT tail is 1034 bytes with the new argument at its end.
- Its credential is the driver's own start line: `Metal accelerator AGXAccelerator on ... CGL publication off
  (piano-gpu-gl=0)` (PianoA830.cpp:3403). If that line is absent the tail clipped the argument and the round says so rather
  than grading a boot that did not happen.
- Queued as `logs/ul185-run.log` behind ul183, and it grades four things: that start line, `set-carriers`,
  `safari-launch-probe -Launches 3`, then the pulse/fullscreen/ramp/controls legs that have been blind all day.

The pinned rebuild (Mesa at MR !31388's head, `AdrenoMetal` at `8a4ba451`) is still the real fix: with it the renderer is
published *and* answers Apple's family gate, so legacy GL clients work too. Until those inputs are on the host,
`piano-gpu-gl=0` is the difference between a tablet whose browser runs and one whose every page-hosted instrument is dark.
