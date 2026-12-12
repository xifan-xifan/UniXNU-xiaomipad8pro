# 2026-12-12 - the dock garbling is not in the composition, and the cursor stage blends with a constant

Board `7ccdd855`, image `ul255-probe2.img` (`8a08221ffd64c2863b34fdc943187f03e6ca5f87b4e1b4bd85b317aca07d96d2`), USB address
`169.254.203.67` at 19:49.

## 1 WindowServer composes the same dock whether the pointer is on it or not

The owner reports that icons render wrongly while the pointer slides over the dock. `tooling/native/dock-hover-shot.ps1` parks the
pointer clear of the dock, slides it along the dock row (700,2010 to 2450,2010 in points, 60 steps, two rounds, so dock
magnification is engaged), parks it again, and takes a `gop-shot` scan-out still at each state:

    slide: after the hover: cursor 360.0 1005.0
    away-vs-dock a/b: diff=128 of 6835200 bbox=1466,1924..1469,1955 (4x32)
    dock-vs-away b/c: diff=0

A 4x32 sliver in the dock band, and nothing at all on the way back. Whatever makes the icons wrong is not in the surface that
the DPU scans out. Note the coordinates: `piano-pointer` speaks points and the panel is 3200x2136 pixels, so a first pass at
`y=2010` hovered the bottom edge rather than the icons, which is how a dock-row probe can report a clean dock while never having
touched it.

## 2 The pipe dump answers the alpha triple, and the answer is the frame pipe

`ul256-alphatriple` and `ul257-blendalpha` read the component extraction triple (`0x108`, `0x130`, `0x134`, `0x138`) on both pipes
instead of guessing at it. Read on the running `ul257` desktop:

    pipe 8 (the cursor): c0-extract 00800080 a-start 00000000 a-size 0000000f a-extract 00000000
    pipe 0 (the frame):  c0-extract 08580640 a-start 00000000 a-size 0000000f a-extract 00000000

The cursor pipe already carries the alpha triple of the pipe that paints the panel correctly, word for word (only the colour
extract follows each pipe's own size). Programming it, or zeroing it, moves DMA4 away from a known-good pattern rather than toward
one: probe bits 7 and 8 stay available but are no longer the shortlist. The same read also settles `0x138`, which this tree also
catalogues as the UBWC error status - the two pipes agree there too, and neither reports a UBWC error.

## 3 Where the alpha actually goes: the cursor's own mixer stage

The same snapshot prints the blend stages of both mixers:

    cursor LM0: stage 5 fg-src 00004140 op 00000400 alpha ffff0000; stage 6 fg-src 0000c004 op 40000600 alpha 03ff0000

Stage 6 is the cursor's. `overlay::cursorStage` writes it every time the plane is staged, from `kCursorBlend = kPremultipliedBlend |
(1u << 30)` with `kPremultipliedBlend = 0x600`, and `kFullForegroundAlpha = 0x03ff0000`. Bits 9:8 of the blend op are the foreground
colour select, and 0x600 selects 2 - the stage constant - while the stage constant is the full scale value. The plane's quad
therefore reaches the panel opaque no matter what the glyph carries in its alpha byte, which is what a 128x128 surface holding
several earlier drawings of the arrow looks like on the glass. The frame's stage selects 0 (its own RGB) because its format has
SRCC3_EN clear.

Probe bit 9 (`kPianoDpuCursorProbeBlendAlpha`) asks the stage for select 1, the pixels' own alpha, and leaves every other word
alone, so the claim is tested by `tooling/native/cursor-blend-ab.ps1`, which alternates 0 and 512 on the panel while the pointer
slides along the dock row. Two states, one visible difference: an opaque quad, or an arrow.

## 4 What the instruments cannot see, restated because it decided this one

Neither `gop-shot` nor `screencapture` contains the DPU cursor plane, and `gop-shot` refuses motion. A clean diff between stills
therefore clears the composition and says nothing at all about the plane - which is why the dock complaint, whose composition diff
is zero, belongs to the plane, and why the plane is judged on the glass only.

## 5 Filed against the round that follows

`ul257-blendalpha.img` is `3359452e5cb5e63dddea800894f2101f8608be3888fbaeef8c716b4db45bbd20`, installed 20:12 with
`esp-write-round.ps1 -ViaFastboot`. `esp-write-round.ps1` logs to `logs\<Tag>-flash.log` itself, so a round launched with
`-RedirectStandardOutput logs\<Tag>-flash.log` holds the file open and every `L` line fails; redirect elsewhere or not at all.
