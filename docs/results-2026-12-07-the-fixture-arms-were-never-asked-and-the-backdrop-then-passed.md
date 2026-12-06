# The fixture arms were never asked for, and once asked, backdrop-filter passed (2026-12-07 04:0x)

Two owner reports are open on the installed set `ul141-gpuview`: bilibili's white player controls stay invisible until the
pointer is on them, and the desktop calendar plate shows only ChronoCore's placeholder art. The owner's own guess was the glass
effect, and `-Backdrop` in `tooling/native/overlay-controls-check.ps1` is the leg that measures it. That leg had graded UNKNOWN
twice (`logs/ul141-overlay.log` 00:19, `logs/ul141b-overlay.log` 01:29), each time with "the shot shows 0 thin tint boxes".

## What was actually wrong

`open -a Safari "file:///Users/Shared/video-overlay-repro.html?pause=6000&thin=1"` reaches Safari as the bare path: the query and
the fragment are both dropped for `file://` URLs. The fixture's own magenta status line is the proof, and it is readable off the
panel - at 03:44 it said `playing muted=true step=0 t=29`, i.e. the clip had been told to pause at 6000 ms and had never heard
of the instruction. So no arm was ever applied: the clip kept playing, `gop-shot` refused the moving scanout, and the tint boxes
the grader looked for had never been shown. The page was asked nothing and graded as if it had been.

Three separate failures sat under that one:

- a staged helper that logged its progress into the pipeline handed the log line to Safari as the URL ("The file 03:50:09 does
  not exist"), which is the same trap `Take-Shot` already documents;
- inside an array literal PowerShell binds the comma tighter than `+`, so the element written
  `'pause=' + $PauseMs + '&thin=1'` arrived as the bare `pause=`, and `Number('')` is not a pause;
- `tooling/native/backdrop-pixels.py` called a tint "blue up 20 and red down 6". Over the fixture's own clip, parked on a mostly
  dark frame, there is no red to take away, so even a correct pair of shots produced no candidate rows. The blue step alone is the
  signal, since the tint adds a quarter of 255 to blue whatever is underneath.

The leg now stages one copy of the fixture per arm with its parameters baked into the file (`window.PIANO_PARAMS`; a real URL
parameter still wins), and each arm's file name is distinct, so Safari cannot keep a stale tab. `osascript` was tried as the
navigation route and is not usable unattended: telling Safari to set a URL hangs on the Apple Events consent dialog.

## What the panel says now

`logs/ul144bk-overlay.log`, one round on the installed set at 03:58-03:59, both shots accepted on the first attempt because the
clip really does pause now:

| reading | number |
| --- | --- |
| page's own chrome over the playing clip | `PASS - both bars are on the panel over the clip (red 16112, green 16960, ratio 1.05), glyphs included (42763 and 24622)` |
| the plain tint, edge energy kept from the clip | 0.746 |
| the same tint asking for `backdrop-filter: blur(16px)` | 0.013 |
| blur / plain | 0.02, so `backdrop: PASS` |

So on this machine a page's overlay bar and its white glyphs do reach the glass, and a `backdrop-filter` really does frost what
is behind it. The owner's "turn the glass effect off" hypothesis is now measured rather than assumed, and it does not carry the
bilibili bar: a control layer that never arrives is not being hidden by the compositor's translucency. The two open rows keep
their meaning and move on: the calendar plate has no content host because `CalendarWidgetExtension` never starts
(`logs/ul142fix1-widget-host.log` 03:26, and `-Fix` does not start it), and the bilibili bar is a WebKit-side supply question on
the same set whose GPU sandbox door only opened with `sheng-gpu-addon=1`
(`docs/results-2026-12-06-the-gpu-sandbox-was-the-one-door-between-safari-and-the-adreno.md`).

Nothing was written to the tablet: this round opens a page and reads the panel.
