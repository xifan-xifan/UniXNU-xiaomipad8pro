# The translucent content and the fullscreen control bars both reach the panel, and only the live page is left

Date: 2026-12-12, board `7ccdd855` on `ul245-control.img`. Two owner reports say content is missing over glass: the desktop's
translucent calendar (2026-12-06, `out/shots/glass-1206-1415.png`) and bilibili's white control icons (2026-12-12 report, invisible
until the pointer forces a hover state). Both were re-measured with the instruments that exist for them.

## 1 The calendar widget

`tooling/native/widget-ink.py` on the same rectangle (60,160,180,240) of four desktop shots, oldest first:

    shot                         ink      ratio   edge energy
    glass-1206-1415.png          2367      5.48%   22 079
    glass-desk1.png              2367      5.48%   22 079
    glass01/02/03-1211-*.png     7142     16.53%  208 249
    glass-dec12-before.png       4318     10.00%  152 834

The 2026-12-06 pair is the reported failure: the plate with no numbers, a border's worth of ink and almost no edge energy. Both later
dates carry text - the 12-12 shot at 14:02:17 (`out/shots/glass-dec12-before.png`, `source=flip format=&BGA layout=8-bit allzero=0`,
7 713 905 bytes) shows the weekday header, the day grid 1 to 31 and today underlined, next to the weather widget with its
temperature and condition. Side by side, old left and new right: `out/shots/glass-widget-pair-dec12.png`.

So the calendar is not currently failing on this set, and the whole desktop shot shows nothing else missing: menu bar, Finder
sidebar and toolbar glyphs, dock icons, the notification banner and the frosted plates all render. What this does not settle is the
owner's observation from earlier today, which was made from the chair and may have been a first-draw state that a later repaint
filled; that needs a person at the panel, which is already one of the owed items.

## 2 The bars over a clip, in fullscreen

`tooling/native/overlay-controls-check.ps1 -Fullscreen` (fixture `video-overlay-repro.html`, clip parked after the fullscreen
transition) passed on this boot:

    verdict: PASS - both bars are on the panel over the clip (red 16112, green 16960, ratio 1.05), glyphs included (23623 and 22469)

The red bar has no `backdrop-filter`, the green one does, so a missing backdrop pass would show as the green block going to 0x0. It
did not, and the glyph counts inside both bars are a tenth of their area, which is what icons look like at a 2 px sample step.

One arm could not be graded at all: with `-PauseMs 0` (clip playing, the case the owner describes) the leg reports
`FAIL - gop-shot never accepted the scanout`. That is the instrument, not the panel - `gop-shot` refuses a frame whose epoch moved
under it, and the same refusals are in the console as `gop-shot EBUSY reason=final-epoch`. Anything that wants a shot of a moving
video needs that capture path fixed first; it is also why macOS-side `screencapture` is unusable over playing video on this board.

## 3 What that leaves for the live page

Neither instrument reproduces a missing control bar or missing widget content on this set, so the bilibili report is now about the
live page rather than about the compositing path: hover-only icons are also what a web player does when its own control layer has
faded. The check that would settle it is the one with a person at the panel: play a live bilibili video, do not move the pointer, and
say whether the bar is supposed to be there. Until that is answered the item stays open, and the two machine arms above are what a
fix would have to keep passing.

## 4 The cadence gate that came out of the same day

`tooling/native/presentation-band-check.ps1` runs the probe set and prints one PASS/FAIL against link >= 26 Hz and drawable wait
<= 30 ms, and `daily-checks.ps1` calls it as leg 12 unless `-NoBand`. The threshold is this morning's control set minus the measured
run-to-run spread, so a boot that loses a quarter of its cadence can no longer pass a daily run unnoticed.

The gate caught its own first false pass while being wired up. With the fixture's fullscreen Safari still covering the probe window,
the leg reported `link 60.0, 60.0 Hz, park p50 0.1 ms` and passed - an occluded layer never reaches the panel, so nothing queues and
the link free-runs at whatever rate was asked for. A covered run is now stamped `OCCLUDED` from `window.visibility_lost`, excluded
from the band comparison, and turns the leg into `UNKNOWN` with the instruction to close the fullscreen app. Cleared, the same leg on
the same boot reads `band PASS: link 33.8, 27.5 Hz, park p50 24.6 ms, voted 160 MHz`, inside the control range it was set from.
