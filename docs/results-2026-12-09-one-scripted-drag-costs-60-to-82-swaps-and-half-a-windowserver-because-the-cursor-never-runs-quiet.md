# 2026-12-09 - what one scripted drag costs: 33 pointer reports a second answer as 60 to 82 swaps and half a WindowServer

The owner's complaint is a pointer that lags on the touchpad. The pointer is now driven without a hand (HID over COM7,
`tooling/native/win-hid-input.py`), so the cost can be read rather than described. Twelve back-and-forth drags of 12 steps (336 reports in
about 10 s, all acknowledged: `ok 246` to `ok 568`), sampled one second at a time by `tooling/native/pointer-lag-probe.ps1` on
`ul193-inject` (`logs/ul193-drag.out`):

    06:03:20 d_mv=58 d_sw=67 ws: 79.9 WindowServer
    06:03:22 d_mv=70 d_sw=82 ws: 77.1 WindowServer
    06:03:23 d_mv=65 d_sw=74 ws: 84.1 WindowServer
    06:03:24 d_mv=51 d_sw=59 ws: 50.9 WindowServer

`d_mv` is `machdep.native_gop_cursor` moves (the DPU cursor plane latching the glyph) and `d_sw` the swaps: they track each other one to
one, so **every pointer update costs WindowServer a swap of its own**, at 50-84 % of a core, and the panel can only present the result at
the two-frame interval measured this morning (p50 16.75 ms on a 120 Hz latch, so about 60 presents a second). A 33 reports-per-second drag
therefore reaches the glass as about 60 swaps a second of recomposited desktop, and the cursor plane is not what carries it.

That is the number behind the complaint, and it names the path that would remove it: the quiet cursor update, where the glyph moves on the
plane and the driver repairs the two rectangles without a swap. It cannot run because direct scanout never takes the base
(`hits=0 fallbacks=5063 format=4632 cursor=431`, `quiet-overlay-damage=409`), and the term of the refusal is the morning's layout finding -
the base is submitted compressed (`comp=2`) and the direct path's gate is `readableLinear(..., compression == 0)`
(`package/NativeGopDisplay/GopDirectScanout.h:162`, `NativeGopDisplay.cpp:295`).

Two things this does not say. It does not say the DPU cannot read a compressed surface: PianoDpu flipped 5547 frames this boot with
`refused: format 0 planes 0 size 0 stride 0 align 0 memory 0 slots 0`, so the ordinary flip path has been showing these surfaces all along.
And it does not say a copy is involved: 4156 swaps flipped against 21 copied. The cost is the recomposite, not the blit.
