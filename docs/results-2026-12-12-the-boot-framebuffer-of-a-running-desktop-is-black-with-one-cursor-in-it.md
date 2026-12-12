# The boot framebuffer of a running desktop is a black frame with one cursor in it

Board 7ccdd855, installed set ul245-control. `tooling/native/screen-live-shot.ps1` gives the WindowServer view,
`/Users/Shared/gop-shot` gives the surface the DPU is scanning, and `source=boot` in its header means that surface is the
boot framebuffer.

## What was seen

`machdep.native-gop-display-cursor-plane=0` (the runtime switch from DMA4 to the software pointer), then a pointer hover
along one line, then a scan-out still: the DPU reports `source=boot format=BGRA`, and the frame is **3200x2136 of black
with a single arrow glyph** at the pointer's position - 90 KB of PNG, `.shots/sw1-bootfb.png`. The desktop is not in that
buffer at all: no wallpaper, no dock, no window. A `screencapture` a second earlier shows the full desktop, and with the
switch back on the scan-out still shows the full desktop from `source=flip`, so the desktop is fine where the DPU is
reading a WindowServer surface.

The driver's own accounting for the boot:

```
flip mode: 68263 swaps flipped (no copy, no refresh copies; 35631 '&BGA' plane 0), 23 copied (PianoDpu refused them, is
not serving, or a cursor was on the panel: 23); surface maps: 0 prepared read-only, 0 failed; cursor_plane=on
plane_swaps=4321 plane_moves=3756 plane_surface_changes=487 plane_seed_changes=78 refusals=mapping=5,direct=14,route-bonded=17
```

Every one of those 23 copies is a frame that ended with `plan.bootBack`, i.e. the boot framebuffer was put back on the
panel, and `machdep.native_gop_cursor` reads `copies=22 cursor_forced=22`. Whatever those copies drew, the buffer is black
now, so each such episode is a black panel with a pointer on it, for as long as the boot framebuffer stays presented. The
owner's reports of the screen flashing, of frames cycling, of icons showing wrong over the dock, and of translucent panels
showing nothing are all consistent with a panel that is being switched between a live surface and this stale one.

The path is `gopcompose::planJob`: for a job in flip mode with a cursor on the panel and no base to lift, the plan is a
whole-panel composition with `bootBack` set, and `NativeGopDisplay::compose` gets whatever `job.base` is. The composition
that produced this buffer drew the glyph and nothing else.

## What was tried, and what said no

`video: keep the flipped surface when a cursor-only swap has no base to recompose from` (0557d924) added
`if (panel.flipped && !fullJob && !job.base) return plan;` to `planJob` and an assertion for it. Reverted by ac914f16:
`package/NativeGopDisplay/tests/test_gop_cursor_path.py` failed the new assertion, so the job that test builds for a
refused cursor-only swap does carry a base - which is fine, but the board then composed something that leaves a black
frame anyway, and `surface maps: 0 prepared read-only, 0 failed` says the composition never mapped a base at all. Those two
cannot both be true of the same job, so the missing piece is what the real fallback's `job.base` was and whether
`compose` took its `haveBase == false` branch.

## The next measurement

Instrument the fallback rather than guess: in `NativeGopDisplay::compose`, count the laps where `plan.full && !haveBase`
(a whole composition with nothing to compose it from) next to `plan.cursorForced`, and read it after a hover with the
plane switched off. If it counts, `haveBase` is the hole and the fix is in the base, not the plan; if it stays 0 while the
buffer is still black, the copy went somewhere other than the buffer the DPU presents.

Nothing here changes what is installed. `machdep.native-gop-display-cursor-plane` is back at 1 and the scan-out still is
the desktop.
