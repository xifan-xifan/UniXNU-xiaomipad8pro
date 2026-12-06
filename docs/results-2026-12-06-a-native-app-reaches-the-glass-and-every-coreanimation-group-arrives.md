# A native app reaches the glass, and every CoreAnimation group arrives (2026-12-06)

The belief this file retires: a program of ours cannot be put on the panel from a shell session, so
anything that has to be CoreAnimation rather than a browser was unanswerable. It is answerable, it took
about twenty minutes, and the answer is that our own layer tree arrives perfectly - which moves the four
missing web primitives up out of the display stack for good.

## 1. The door is `open`, not `exec`

A binary started over ssh runs and never appears; an **app bundle opened through LaunchServices** appears:

    launchctl asuser 501 open /Users/Shared/InkHost.app
    layer  1000  pid  13482  alpha 1.00  1600x1068 at    0,0     InkHost  -     (tooling/native/piano-pointer.c, run as uid 501)

and `gop-shot` measures the middle of that window at `(219.0, 0.0, 0.0)` - the colour the app asked for,
on the panel, in this boot. What had been tried and did not work was exec'ing the binary, `sudo -u piano`,
`launchctl asuser` around the binary, and a bare run loop: the missing piece is that LaunchServices starts
the bundle with the GUI session's port rights, so `open <bundle>.app` is the one shape that draws.

## 2. InkHost, and what it asks

`tooling/native/ink-host/main.m` (new) fills the screen with black, puts a red mark at the grid's top-left
and a blue one at its bottom-right, and lays out 8x2 cells. `tooling/native/ink-host-check.ps1` (new)
pushes, opens, shoots, grades with `tooling/native/ink-ladder.py --spec ... --cols 8 --rows 2`, and closes
the app on every path - the plate sits at the screen-saver level, so an instrument that left it open would
cost the owner the desktop. Build it on the Mac with `tooling/native/ink-host/build-on-mac.sh`.

Row 0 is CoreGraphics painting into the window's own backing store, which is the surface the window server
will scan: plain, fill colour at .6, `setAlpha` .6, a transparency layer at .6, a transparency layer with a
rect, `CGContextClipToMask`, a screen blend, an image at .6. Row 1 is the same alpha questions as the layer
tree WebKit hands the render server: a group at .6, two nested groups at .8 each, a mask layer cutting the
plate, a screen blend isolated inside a .6 parent, a plain layer, a layer at .6, a shape layer, and a
zero-radius image filter.

`-Tag ul140ink3`, on the set that ships, same boot as everything else tonight:

    verdict: all 16 primitives reach the panel

and the numbers are the arithmetic, not approximations: 153 for every single .6 group, 153 for the screen
blend isolated in a .6 parent, 163 for nested `.8 x .8`, the mask cutting the plate exactly where the path
says, the shape layer and the filter fine.

Minutes apart on the same boot, the web ladder is unchanged:

    verdict: 4 of 15 primitives never reach the panel: 2 opacity .6, 3 parent .6, 10 mask-image, 15 blend screen

## 3. What that settles

Group alpha, nested group alpha, masking, and blend isolation all survive CoreGraphics into a real window
surface, CoreAnimation's layer tree, the render server, this GPU, the flip path and the panel - the whole
native chain, measured on the glass rather than inferred. With the CPU rasteriser already known good
(`docs/results-2026-12-06-the-cpu-paints-every-group-on-this-board-into-malloc-and-into-a-surface.md`),
the four web primitives are lost inside WebKit's content path, and no further probe belongs on the display
side for this symptom.

## 4. An instrument bug, found because it lied

`ink-host-check.ps1` first wrote `SH 'launchctl ...; sleep ' + $WaitSeconds + '; echo ...'`. That is argument
mode, not an expression: the function received only the first quoted chunk, the settle sleep never ran, the
shot caught the desktop instead of the plate, and the grader answered
`verdict: unreadable - marker found red=None blue=None`. A harness fault in an evidence costume. It now builds
one string with `-f`, and `tooling/native/tests/test-leg-paths.ps1` scans every leg under `tooling/native`
for a call that concatenates onto a bare quoted argument.

## 5. What this file does not claim

The four web losses are still unexplained: this file says where they are not. Bilibili's own control bar is
still unmeasured (`tooling/native/control-on-panel-check.ps1` owes its first real run), and the WebKit GPU
process is still sandboxed out of our Metal driver, which is a defect whether or not it turns out to be the
cause here.
