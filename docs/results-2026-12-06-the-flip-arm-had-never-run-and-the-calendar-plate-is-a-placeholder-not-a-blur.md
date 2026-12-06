# The instrument for the invisible controls had never run, and the calendar plate is a placeholder rather than a blur (2026-12-06)

Two of the owner's complaints are still open on the running desktop: bilibili's white player buttons reach the panel only
under the pointer, and the calendar's translucent plate shows no content. This file records what the frame and the harness say
about both, and fixes the two instruments that had been reporting nothing while appearing to run.

## 1. The calendar plate carries ChronoCore's placeholder, measured off the frame

Measured on `out/shots/glass-1206-1415.png` (3200x2136, the 14:14 desktop): inside the plate at x 40..190 the marks form six
rows at a 38.6 px pitch and columns at 40 px, and every mark is a solid 10x3 px bar with square ends - the month grid's cells
with no day number in them, the header as two rounded capsules, and the today circle holding a bar instead of a date. The same
plate measured with `tooling/native/widget-ink.py` earlier in the day gives ink 2367 (5.48 %), which is this grid. It is the
fallback ChronoCore puts up when there is no content host
(`docs/results-2026-12-06-the-calendar-plate-has-no-content-host-chronod-and-every-widget-extension-are-alive-and-widgetrenderer-is-not.md`),
so it is a widget-timeline question and not a rendering one.

## 2. The glass setting is not what the white controls turn on

`logs/ul138accovl-overlay.log`, 16:46 on this boot: writing `reduceTransparency=1` and re-shooting the staged page changed
102 sampled pixels out of 3200x2136, all in a band between y 20 and y 244, and both staged bars still graded PASS with their
glyphs (solid block 16112 red / 16960 green, glyph pixels 40689 and 22499) on both sides of the switch. A control that is
invisible until the pointer arrives cannot be caused by a switch that moves 102 pixels.

## 3. The A/B that would decide it had never run

The explanation with evidence behind it is
`docs/results-2026-12-04-flip-mode-already-counts-the-thing-the-owner-describes-and-one-sysctl-separates-it-from-the-copier.md`:
the driver composes a frame itself while a cursor is on the panel and flips WindowServer's surface to PianoDpu otherwise, so a
layer one path carries and the other does not reads from the chair as invisible until the pointer arrives. Its arms are
`daily-checks.ps1 -FlipAB`, and `logs/*-acceptance.md` from `ul102` to `ul137` reports the row as
`missing ... only 0 did` in every round, for two harness defects:

- the verdict was read from `'logs' + $fTag + '-ctlpanel.log'`, a file in the working directory, while the board leg writes
  `logs\<tag>-ctlpanel.log` (`tooling/native/daily-checks.ps1:543`);
- the invocation itself had been split across two lines, `& tooling` and `ative\control-on-panel-check.ps1`, so neither arm
  ran at all (`:545`).

Both fixed in `f9d0bf58` and pinned by `tooling/native/tests/test-leg-paths.ps1`, which also scans every leg for the
split-invocation signature. The `ul138acc` chain's daily leg is the first that will execute both arms, so the row will carry
`flips=` and `cursor-copies=` read from the driver's own line. How to read it: a flip arm that FAILs while the copy arm PASSes
names the flip path as the one losing the page's bar, and `machdep.native_gop_flip_lossless` is the lever a fix is judged
against; if both arms PASS, the page's own drawing (an icon font, or a glyph drawn through a mask) is the remaining suspect and
the next instrument is a staged page that puts each primitive over a playing clip and measures them box by box.

## 4. Two rows in the same shape

- `tooling/native/gpu-device-probe.ps1` read its tool's output through a `Board` helper that joins lines with spaces, so
  `verdict:` never matched at a line start and every run recorded `verdict: unreadable (…)` with `devices = []` - today's
  `logs/ul138acc-gpudev.json` is one of them. Fixed in `533ac7ff`, so the next run names the devices instead.
- The low end of the alpha ramp (`-Ramp`: white at 0, .2, .4, .6, .8 and 1 over a flat strip) has not run on hardware since
  `docs/results-2026-12-04-a-page-toggled-control-reaches-the-panel-at-the-alpha-it-asked-for-and-a-stop-before-the-harness-was-no-evidence.md`
  settled only that 0.55 is applied once, and the suite's daily leg did not ask for it. It does now.
