# The alpha family that vanished on 2026-12-06 arrives at the panel correctly now, and mask-image is ignored (2026-12-11)

Question: the owner sees bilibili white controls and the desktop plates as empty until the pointer is on them. The 2026-12-06
answer (`docs/results-2026-12-06-group-alpha-is-what-disappears-element-opacity-masks-and-blend-isolation-reach-the-panel-as-nothing.md`)
was that primitives needing an intermediate buffer - element `opacity`, `mask-image`, blend isolation - reach the panel as
*nothing*. That verdict is stale on `ul224-keeprace`, and the shape it predicted for the control bar is not what this boot does.

## The instrument

`tooling/native/assets/glass-ladder.html` (new): 12 white probes in a 4x3 grid pinned by the same two corner markers the icon
ladder uses, so `ink-ladder.py` lays the grid out from the panel shot itself. Every cell whose answer depends on what is behind it
sits on a 45-degree checker of #787878 over #101010, chosen so the backdrop cannot contribute a single pixel at the grader
threshold (140): an alpha, blur or sprite that fails to paint then reads ink 0 instead of hiding inside a white backdrop, which is
what the first version of this page did and why only the third run counts as a verdict.

    tooling/native/ink-ladder-check.ps1 -Tag glass03 -Page tooling/native/assets/glass-ladder.html -Cols 4 -Rows 3 -InkFloor 300 -WaitSeconds 12 -Spec "control,opacity .8,parent .8,promote .8,filter blur2,bd panel text,blend screen,mask linear,mask radial,vibrancy text,sprite use,sprite in bar"

## Measured on ul224-keeprace at 04:35, in `logs/glass03-ink-ladder.log`

| cell | primitive | max | ink | 2026-12-06 |
|---|---|---|---|---|
| 1 | solid white | 255 | 16384 | ok |
| 2 | opacity .8 on a leaf | 204 | 16384 | **max 0, ink 0** |
| 3 | opacity .8 on a parent | 204 | 16384 | **max 0, ink 0** |
| 4 | opacity .8 with translateZ(0) | 204 | 16384 | correct at .6 |
| 5 | filter: blur(2px) | 255 | 16276 | ok |
| 6 | white text in a backdrop-filter blur(14px) panel | 255 | 2134 | backdrop ok |
| 7 | mix-blend-mode: screen over #808080 | 255 | 16384 | **isolation lost** |
| 8 | mask-image linear-gradient(black,black) | 255 | 16384 | **max 0, ink 0** |
| 9 | mask-image radial-gradient(circle,black 60%,transparent 61%) | 255 | 16384 | **max 0, ink 0** |
| 10 | white text in a blur(30px) saturate(180%) panel | 255 | 2174 | - |
| 11 | sprite use xlink:href, white on black | 255 | 2380 | - |
| 12 | the same sprite in a translucent bar with backdrop-filter blur(10px) | 223 | 2379 | - |

Group alpha is honoured and exact: three cells that read *nothing* in December arrive at 204, which is 255 x .8 to the pixel. Blend
isolation, backdrop-filter panels, and an SVG sprite inside a translucent bar all arrive too. Nothing in this round closed that
gap - it was closed somewhere between ul203 and ul224 - but the December file should no longer be quoted as the explanation for the
control bar.

What is still wrong in this family: cell 9 equals cell 1 exactly (ink 16384, mean 28.96), so the radial mask did not cut the
corners. mask-image is not applied at all; cell 8 cannot tell the two cases apart, because an opaque mask and no mask look alike.
That is a fidelity gap for masked marks rather than a vanishing one, and it is the only defect this ladder finds: everything that
paints, paints.

## What that leaves for the two owner-visible faults

The control bar is not a missing drawing primitive. The candidates left are the damage path - content drawn once and then not sent
to the panel again until something dirties it, which is exactly the kind of thing a pointer move would fix - and the page's own
idle-opacity behaviour. A damage probe needs a control that changes on a timer with no pointer input, then a panel shot at a known
phase; that is the next leg and not this one.

The desktop plates are unrelated to this family: chronod never gets a content host (WidgetRenderer is a broken symlink in this
root, `posix_spawn(): 2`), so that is the thing to fix if the plates are wanted.