# The icon family paints to the quantum on this boot, and two of its three first-round FAILs were the probe page grading itself

The owner's note stayed open: bilibili's white controls stay invisible until hover, the calendar plate shows no content,
and a panel shot from the desktop was the suggested place to start. The plate is already answered in
`docs/results-2026-12-07-the-panel-is-fresh-at-one-hertz-white-at-0-8-lands-to-the-pixel-and-the-real-page-arm-was-grading-a-login-wall.md`
(ChronoCore placeholder, supply stops at PlugInKit), so this pass went after the controls with a lab page instead of the
real one, and found that the ladder this board has been using never carried the SVG-at-alpha cell the page needed.

## 1. The fresh desktop shot says the same thing the 23:32 shot said

`logs/alpha-desk-0903.png` (gop-shot 3200x2136, `source=flip`), taken after the board came back at 08:5x panel time:
the calendar plate carries the title pill, the date pill and the dashed minus grid - placeholder art, translucent, on
the panel, unchanged from `out/shots/crop/cal` in the 12-07 pass. The vibrancy under the plate is up and reads the
wallpaper through it, so the owner's glass-effects guess is out for both symptoms: glass composites, and the plate's
missing content was never a painting gap.

One capture fact worth keeping: the restored Safari tab replays the trial clip, which makes the scanout a moving frame,
and `gop-shot` refuses moving frames by design - `scanout kept changing`. A desktop shot means `killall Safari` (or any
still page) first; five retries against a playing tab buy nothing.

## 2. The icon ladder: every mechanism the bilibili bar uses lands, at the exact alpha

`tooling/native/assets/icon-ladder.html` is a 4x3 static grid - the red/blue corner fiducials of the web ladder and
twelve cells: plain square; text, `rgba` fill, SVG `currentColor`, `fill-opacity`, `symbol+use`, stroke, all at .8;
the two known-suspect cells from the web ladder (`opacity:.6` leaf, `mask-image`); a .8-alpha PNG; canvas 2d at .8; and
the full bilibili composite (`span` inline-flex > CSS-sized `svg viewBox="0 0 1024 1024"` > `path fill=currentColor`
at `rgba(255,255,255,.8)`). Graded with `ink-ladder.py --spec`, leg `icon01` (`logs/icon01-ink-ladder.log`):

    cell  2 text .8 max=204   cell  3 bg rgba .8 max=204   cell  4 svg currentColor max=204
    cell  5 fill-opacity max=204   cell  6 svg use max=204   cell  7 stroke max=204
    cell  8 leaf opacity .6 max=153   cell  9 mask-image max=255   cell 10 png alpha .8 max=204
    cell 11 canvas .8 max=204   cell 12 bili full max=204
    verdict: all 12 primitives reach the panel

204 = 0.8 x 255 over black, so the alpha arrives to the quantum; 153 = 0.6 x 255. Two facts beyond the page's purpose:
the `opacity:.6` leaf and `mask-image` cells, which the web ladder recorded as ink 0 (`ink-ladder02`), paint correctly
on the installed line now - whatever closed that family is in the set this board runs. And the composite cell that
reproduces the bilibili button shape for shape, at the same size and the same alpha, measures 586 ink where a 24 px
triangle should have about five hundred. There is no missing-icon mechanism to find in a static page.

## 3. What disqualified itself before it ever measured the board

The first two rounds each reported missing cells and none of them were real. The web-ladder CSS styles the cell label
with `.cell span{position:absolute;...}`, and the probe's own wrapper spans matched it: a `<span>` holding an SVG was
absorbed into the corner-label style, yanked to the cell corner and out of the grade box. Text inside a `<span>` also
"went missing", which is the tell - the page graded itself before the board could. The asset now styles labels with a
dedicated `.lb` class. Recorded because it is the shape of bug that will recur: any probe page whose CSS reaches past
its labels into its cells invents board defects.

## 4. What the row needs now, and what it does not need

The panel side of this row is closed with three independent measurements (the 0.2-0.8 alpha ramp exact, the bilibili
label at 207 where arithmetic says 206, and this ladder). What is left is whether the live page still hides its icons
on the installed line: scripted presses cannot raise the bar on this line (the injection argument `ln=1` is excluded
from the installed boot args by design), the unlogged page drops its controls at the 30 s trial and substitutes the
login wall, and gop-shot will not grade a playing clip. That combination is exactly why the real-page arm is
disqualified; the honest remaining evidence is the owner reopening the page on this boot and saying what the bar shows.
