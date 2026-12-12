# 2026-12-12 18:00 - the cursor plane has never had a glyph rectangle: macOS 27 answers the origin-and-extents words with zeros

Board `7ccdd855`. Two probe images, both written through `esp-write-round.ps1 -ViaFastboot` and both booting to a graded desktop
(`shot: source=flip format=&BGA allzero=0`, `live args: MATCH`): `ul251-probe.img` (`976a6256...`) carries the geometry in
`machdep.native_gop_cursor`, `ul252-words.img` (`0146807a...`) adds the six words themselves. `origin/main` at `c36ba004`.

## 1 What the plane is actually being given

After a `piano-pointer hover` sweep (100 points, 2 rounds) on `ul252-words`:

    plane=on shown=1 glyph=0,0 128x128 pitch=512 at 2190,1790 falls=0,1258,0,0 words=0,0,0,0,0,0
    swaps=205 moves=198 surface_changes=5 seed_changes=0 cache_mode=0x400 refused=0 none

`words=0,0,0,0,0,0` and `falls` with its 954th..1258th entry in the **second** slot, which is `GlyphFall::absent`:
`IOSurface::getImageOriginAndExtents` returns six zero words, so `glyphRect` has taken its "the whole surface" fallback on **every one
of 1258 cursor jobs this boot** and never once a glyph rectangle. The quad is therefore the full 128x128 surface at pitch 512 (128 x 4,
so the pitch itself is tight and right), placed at the layer origin. Whatever the cursor surface holds beyond the glyph is on the panel,
and this is the first time that has been readable: it was not readable on any earlier boot because the driver only logged it once per
shape, in the boot's first seconds, before the log daemon could keep it.

## 2 The surface itself is clean, so the fragments are not leftovers in it

With the plane switched off at runtime the pointer goes through the CPU composition, which is in the memory the panel scans. A 300-point
sweep across the wallpaper (100 points, 3 rounds, 12 ms apart) and a park, then `gop-shot`: **267 lit pixels, in one cluster** - the same
single 21x36 arrow as a single parked move, no second arrow and no trail anywhere in the 6,835,200 pixels. So the surface holds one clean
arrow after a long slide, `listPages` enumerates the surface's pages in byte order (`getPhysicalSegment` walked by offset,
`DpuFlip.cpp:296`), and the programmed pitch matches the allocation. The composition path is exonerated end to end.

## 3 Which leaves the plane's own read of those pages

The glass shows the arrow's leading edge repeated as parallel diagonal bands, and no register disagrees with what was asked
(`cursorPipe` read-verifies every write, and `refused=0 none`). Two ways remain for the plane's copy of a byte-perfect surface to come
out as a diagonally repeated image, and they are now the only two: the D-cache clean gated on `pixelsChanged` (`DpuFlip.h:1365`) letting
an image the CPU rewrote in place reach the panel uncleaned - `seed_changes=0` says we have never seen an in-place rewrite announced, which
is exactly the case that clean skips - or the DMA4 pipe's `kCursorFormat`/`kCursorUnpack` pair (`DpuCursorPlan.h:7`) describing a byte
count per pixel that does not match BGRA8888, which drifts each row sideways by a fixed amount and repeats the picture diagonally, the
same signature. `DpuFlip.h`'s clean path and `DpuCursorPlan.h`'s two constants are where the next round starts.
