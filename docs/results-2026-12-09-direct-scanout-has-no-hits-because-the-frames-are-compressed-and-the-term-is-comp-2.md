# 2026-12-09 - direct scanout has no hits because the frames are compressed, and the named term is compression type 2

Read live off the 03:18:24 boot of `ul189-cursorstats` at 03:31, unattended, with nobody at the panel:

```
machdep.piano_dpu_direct_scanout: hits=0 fallbacks=2343 ... format=1740 ... cursor=603
  quiet-glyph-off-stage=45 quiet-overlay-damage=558 ... layout-miss-allocation=1740
  layout-last=&BGA planes=1 tiled=0 tile=0 comp=2
machdep.native_gop_cursor: plane=on shown=1 swaps=579 moves=0 surface_changes=569 seed_changes=0 cache_mode=0x400
  refused=44 mapping=5,shadow=3,route-bonded=36
```

2026-12-08 established that a `format` refusal in this path is one condition, `s.layout != Layout::linear`
(`docs/results-2026-12-08-the-pointer-glyph-never-reaches-the-dpus-cursor-stage-and-the-refusal-would-not-name-its-term.md`), and that the cost is
a whole-panel copy per frame at a mean 20.6 ms against an 8.3 ms budget at 120 Hz. What was not known is *which* term of `readableLinear` fails.
`gopdirect::readableLinear` asks four things (`GopDirectScanout.h:162`): queried, not tiled, tile format 0, compression 0. The surface reports
`tiled=0`, `tile=0`, **`comp=2`** - the IOSurface `getCompressionTypeOfPlane(0)` of the surface WindowServer submits. So 1740 of 2343 fallbacks,
every one that reached the layout test, is refused because the frame is Apple-compressed and there is no decompressor between the surface and the
DPU: `NativeGopDisplay` cannot scan it out and copies it instead.

Consequences worth naming, because they all read as one complaint (`too laggy`):

- the base plane cannot ever be scanned out directly (`hits=0`), so every frame is composed by the copy thread;
- with a cursor on the panel the copy also has to blend it, which is what `quiet-overlay-damage=558` of `cursor=603` counts, and the plane itself
  latched nothing this boot (`moves=0`, 36 of its refusals `route-bonded`);
- a 20.7 MB panel written at about 1 GB/s through the write-combined mapping (`kIOMapWriteCombineCache`, `NativeGopDisplay.cpp:1840`) is the
  ceiling on animation smoothness, and 120 Hz needs 2.5 GB/s.

So the performance question is no longer clocks, refresh or the copy loop: it is that the surfaces handed to the display are compressed. Two
candidates, in the order worth testing: get the producer of the display surfaces to allocate without compression (the plugin and the IOMFB
default-surface path both sit above the allocation, and `PianoVideo` already builds `IOSurfaceProperties` dictionaries to copy), or hand the DPU
what it can read. Nothing in this tree, the boot args or the seed mentions compression today, so the first probe is to ask the live board what a
surface WindowServer did *not* pick looks like before writing code against either theory. Untouched here: the `route-bonded` term, which the
2026-12-08 note already measured as a counter that disagrees with itself mid-frame.