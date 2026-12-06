# The CPU paints every group on this board, into malloc and into a surface (2026-12-06)

Three layers got ruled out tonight for the four ink-ladder probes that reach the panel as nothing
(`docs/results-2026-12-06-group-alpha-is-what-disappears-element-opacity-masks-and-blend-isolation-reach-the-panel-as-nothing.md`),
and one unrelated defect surfaced next door. Nothing here is a fix; it is the bisection, so the next round starts
one layer lower.

## 1. The ladder on the set that ships, and then the display path out of the picture

`tooling/native/ink-ladder-check.ps1 -Tag ul140ladflip` on `ul140-failover600.img` (uptime 13 min) repeats the same four:
2 `opacity: .6`, 3 parent `.6`, 10 `mask-image`, 15 `mix-blend-mode: screen`, all max 0 ink 0.

The display path was the first suspect, because the flip release note (`docs/display-flip-release-period.md`) says the copy
path is immune to what flip mode can lose. `sysctl -n -w machdep.native_gop_flip_lossless=0`, ladder again
(`-Tag ul140ladcopy`), verdict identical: the same four at max 0. The value was put back at 1 afterwards. So whether the
panel is fed by a direct flip or by a whole-frame copy does not matter to these draws, and the DPU side is out.

## 2. CoreGraphics itself paints every one of them, on this board

`tooling/native/cg-alpha-headless.m` (new) asks CoreGraphics for eight primitives in a 64x64 bitmap with no window, no
panel, and no display session at all: a plain fill, a fill colour at alpha .6, `CGContextSetAlpha` .6, a transparency layer
at .6, a transparency layer with a rect, `CGContextClipToMask`, a screen blend, and an image drawn at alpha .6. Built on
the build Mac, run there and on the board:

| probe | MacBook | board |
| --- | --- | --- |
| plain fill | 255 | 255 |
| fill colour a .6 | 153 | 153 |
| setAlpha .6 | 153 | 153 |
| transparency layer .6 | 153 | 153 |
| transparency layer with rect | 255 | 255 |
| clip to mask | 255 (mean 123.5) | 255 (mean 123.5) |
| screen blend | 185 | 185 |
| image at setAlpha .6 | 153 | 153 |

Byte for byte the same answers, so the framework that draws the group is not broken here and the group is not being
multiplied twice - the same conclusion the ladder reached from the other side.

## 3. Nor is the memory kind the answer

WebKit paints into surfaces, not into malloc. `tooling/native/cg-surface-alpha.m` (new) runs six of those probes twice:
once into an ordinary bitmap, once into a `CVPixelBuffer`'s IOSurface (`CVPixelBufferGetBaseAddress` and
`IOSurfaceGetBaseAddress` are checked to be the same pointer, and a mismatch prints `DIFFERENT` rather than a number).
On the build Mac and on the board every pair reads `same`: the transparency layer is 153 in surface memory on this board
exactly as it is in a malloc bitmap.

So: the CPU-side paint, into either kind of memory, arrives. What is left between WebKit's paint and the panel is the
accelerated side - the layer tree WebKit hands the render server and the draws that need their own offscreen pass
there.

## 4. An unrelated defect, found while looking for a GPU-process question

The unified log of a WebKit page load carries:

    Sandbox: com.apple.WebKit.GPU(...) deny(1) file-map-executable /Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/...
    com.apple.WebKit.GPU[...] Error loading /Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/...

Web Content and the render server load the plugin happily - `piano-pointer`/`piano-metal-devices` run as uid 501 inside the
GUI session answers `Adreno (TM) 830` with `acceleratorPort` answered, so a user process reaches the hardware compositor.
Only the sandboxed GPU process is refused the mapping of a driver that lives outside `/System`. IOGPU's second search path
is `/System/Library/Extensions` (`docs/data-store.md`), and on this boot `/System` is a read-only APFS snapshot
(`touch` there answers `Read-only file system`), so that path cannot be used without rebuilding the system volume.
Whether this refusal has anything to do with the four probes is untested; it is written down because it is a real gap on
its own.

## 5. Two WebKit arms that changed nothing, and one knob whose state is unconfirmed

With `WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1`, and again with `WEBKIT_DISABLE_COMPOSITING_MODE=1`
(`launchctl asuser 501 launchctl setenv`, Safari restarted, ladder re-run as `-Tag ul140ladnosbx` and `-Tag ul140ladnocomp`),
the verdict stayed at the same four. Neither variable was verified to be read by this WebKit, so both arms are weak: they
say "if these knobs do anything, the loss is not behind them". Both were removed with `launchctl unsetenv` afterwards.

`/private/var/ngpu/debug/tu-debug` read `sysmem,fbflushall` through all of this, but no `TU_DEBUG=` line appears in the log
since this boot, so the mode this boot's Turnip actually runs in is unconfirmed - named here so nobody reads tonight's
`fbflushall` as a tested arm.

## 6. What this file does not claim

Nothing here was measured on bilibili's own control bar; `tooling/native/control-on-panel-check.ps1` is still owed its first
real run. And the probes above are CPU probes: they say where the pixels are not being lost, not what loses them.
