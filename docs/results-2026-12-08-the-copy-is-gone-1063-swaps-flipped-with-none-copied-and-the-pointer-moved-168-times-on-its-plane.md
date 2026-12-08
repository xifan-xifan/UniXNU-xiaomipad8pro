# 2026-12-08 ? the copy is gone: 1063 swaps flipped with no copy, and the pointer moved 168 times on its own plane

Read live on `ul181-gpu-perf` (`200f1aebfa595218ebb91e4f54bcb2c90fe932dd98481f016c01730f5693d0ac`, first boot 16:06:39, marker
`c002fce0596270386186ce4dfa8e677b` read back unchanged across the write), no reboot for the measurement itself:

```
$ sysctl -n machdep.piano_dpu_direct_scanout | tail -1
hits=0 fallbacks=1286 ... layout-miss-allocation=1063 layout-last=&BGA
# tooling/native/cursor-plane-round.ps1 -Board 169.254.188.205 -Tag ul181
flip after: 1063 swaps flipped (no copy, no refresh copies; 1063 '&BGA' plane 0), 0 copied (...); cursor_plane=on
              plane_swaps=222 plane_moves=168 plane_surface_changes=53 refusals=direct=1
route: want 00000061 1fb00000 00000009 00800020 00038061 00000044 00000002 00000800 (proved)
VERDICT: PARTIAL - the plane latches but direct scanout still takes no base
```

What that says:

- The expensive branch is gone. ul173 on the same bench was `334 swaps flipped ... 15346 copied` at `mean-us=20577` per copy
  against a ~58 Hz panel (docs/results-2026-12-08-the-lag-s-counters-say-...); this boot copied nothing at all, every swap went
  through the flip path, and the pointer moved 168 times on the DPU cursor plane instead of costing a composed frame.
- What the cursor round used to be graded on is fixed at the source: `who` pads its columns, so `piano console` never matched and
  the cold triple's session leg condemned three boots that had a desktop (Dock at 1225). `752d1e91` reads the fields.
- The one thing still missing for zero-copy presentation is the base surface layout: every direct-scanout attempt this boot
  missed on term 2, `!ioSurfaceLinear(base, ...)` in `NativeGopDisplay.cpp:4704,4715`, so the base WindowServer hands over is
  tiled and the DPU is never asked. The flip path hides the cost today; the direct path is what would stop WindowServer
  preparing a display-sized surface per frame at all.
