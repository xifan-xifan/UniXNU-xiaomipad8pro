# 2026-12-12 - the same WebKit reference on a real Mac puts the same numbers on every bilibili control mechanism

The open question after the primitive family cleared on the board was whether "reaches the panel" meant "as macOS draws it" or
only "as we draw it". `tooling/native/mac-ink-reference.swift` settles that: it renders the two probe pages through WebKit
offscreen on the reference Mac (mac-lan, macOS 27.2.1) at 3200x2136 and writes PNGs graded by the same grader, same spec,
same floors (`out/shots/ink-ref-mac.png` e784c828..., `out/shots/icon-ref-mac.png` 68c8a915...).

    ink-ladder   reference: 15/15 ok. Board ul237: 15/15 ok. Largest per-cell gap is cell 10 mask-image, 8576 against 8448 ink.
    icon-ladder  reference: 12/12 ok, cell 12 bili full max=204 ink=586. Board ul237: 12/12 ok, bili full max=204 ink=586.

The composite cell that reproduces a bilibili control icon - inline-flex span, CSS-sized 24 px SVG, viewBox 0 0 1024 1024,
`fill:currentColor` at `rgba(255,255,255,.8)` - is byte-identical between the Mac's WebKit and the panel. A painting
difference inside WebKit is therefore out for the invisible controls, as is vibrancy (2026-12-11) and the hardware video
plane: `overlay-controls-check.ps1` with the clip playing put both control bars and their glyphs on the panel over the
video (red 16112, green 16960, glyphs 23228 and 22092 sampled px, backdrop-filter bar 1.05x the plain bar), and it landed
after 6 refusals.

Two things this round actually blocks on. First, a correction: `/System/Library/PrivateFrameworks/WidgetRenderer.framework/
WidgetRenderer` is on the board at exactly the path the real Mac uses, so the empty calendar and weather plates are not a
missing renderer as recorded on 2026-12-11. Second, the same overlay check during MSE playback never captured a frame -
60 consecutive "scanout kept changing" - because `scanoutRead` (package/PianoDpu/DpuFlip.cpp:899) requires
flips+reshows+to-boot to be unchanged across a 27 MB read, and MSE never leaves a gap to read in. Continuous playback is the
one state the panel cannot be photographed in, and it is the state the owner is describing, so a motion-tolerant capture
mode is the next thing worth building.
