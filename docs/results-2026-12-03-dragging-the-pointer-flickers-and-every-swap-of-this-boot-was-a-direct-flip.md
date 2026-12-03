# 2026-12-03 23:32 dragging the pointer flickers, and every swap of this boot was a direct flip of its own surface

The owner's report on the installed set (ESP `ul95-holdend.img` `ecf61390452576a0...`, plugin CDHash
`acbc2022a955cc1b...`, frontend 0021, booted 23:13:30): dragging the mouse makes the screen flicker the whole
time it is dragged. The same report had come at 23:10 on frontend 0020 and had been blamed on 0019 asking a
frame's display hold after that frame's swap (`docs/results-2026-12-03-the-hold-end-of-a-frame-that-never...`);
0021 closes that ordering hole and the flicker is still there, so the hold ordering was not the flicker.

## What the panel side of this boot actually did

`machdep.piano_gpu_hold` (23:35, board up 22 min): `13 tunnel connection(s), 0 outstanding, 38983 tickets,
38983 ends (0 with nothing held)` - the hold path is clean, 0021 leaked nothing, and five `piano-frametime`
probes earlier in the session each held 120.00 Hz p50 8.33 ms with 0-1 missed frames.

Console `logs/usb-console/drag-com.log` (55 s captured during 23:38-23:39, cumulative counters of this boot):

    NativeGopDisplay: 38961 swaps submitted, 38955 shown, 0 dropped, 0 ticks stalled ... 0 copies mean 0 us
    NativeGopDisplay: flip mode: 38953 swaps flipped (no copy, no refresh copies; 38953 '&BGA' plane 0),
        1 copied (PianoDpu refused them, is not serving, or a cursor was on the panel: 0)
    NativeGopDisplay: damage: none of WindowServer's first 100 frames named a dirty region: every frame is composed whole

Three things follow, and they remove two of the suspects outright:

1. The pointer is not taking us onto the CPU copy path. Flip mode's stated exception ("copied ... while a cursor
   is on the panel") never fired: 38,953 direct plane-0 flips against 1 copy over the whole boot. A drag is
   therefore a run of `PianoDpu` flips of WindowServer's own surface, with no composition of ours in between.
2. Damage copies are inert on this unit - WindowServer names no dirty region, so every frame is composed whole
   and the 32-point audit never runs. A wrong dirty rectangle is not the mechanism either.
3. Nothing on our side is refusing or dropping: 0 dropped, 0 ticks stalled, and no `flip refused` / undrawn line
   in the 80 s of console taken from this boot. The fence rule that gates a flip (`NativeGopDisplay.cpp:2276`
   passes `producerComplete = frameCovered`, and `dpuFlip` returns success only on `kPianoDpuFlipShown`,
   `:2044-2046`) would have logged a refusal if a frame whose GPU work had not retired had been offered. So "the
   panel latched a frame the GPU was still writing" is not what the counters say.

What is left is the swap's completion contract. `jobDoneAction`'s own comment (`:2049-2051`) is "in flip mode the
swap's own frame is on the panel", i.e. we complete the swap when `PianoDpu` has latched it. A surface that has
just been latched is still being scanned for the rest of that period; if WindowServer recycles it on the strength
of that completion, the next frame's pixels land on glass that is still showing it. At a slow swap rate that is
one bad frame; at a drag's rate, with WindowServer's small ring of surfaces, it is exactly what the owner
described earlier in the evening - a stretch of frames repeating, and strobing while the pointer moves.

## The differential, run live (no reflash)

`tooling/native/display-flip-ladder.ps1` cycles three root-knob stages, 30 s each, and timestamps them so the
owner's "it stopped around ..." maps onto a stage. Run 23:35:27-23:37:29 (`logs/flicker-ladder-2.log`), each
stage verified by reading the sysctl back:

| stage | window | setting | what a change there would mean |
|---|---|---|---|
| S1 | 23:35:27 | as installed: `piano_dpu_clean_skip=1`, `native_gop_flip_lossless=1` | reproduces the flicker |
| S2 | 23:35:58 | `piano_dpu_clean_skip=0` (strict aperture cleans at flip step 4, `docs/drivers/dpu.md:302`) | the WC clean-skip (`piano-dpu-ln`, OWNER-0749) is letting stale rows through |
| S3 | 23:36:28 | `clean_skip=1` and `native_gop_flip_lossless=0` - no surface is offered as a flip, every frame goes through our copy into the DPU's own backing | the direct flip path (latch/completion timing), not the copy or the cleans |
| S4 | 23:36:59 | both restored to 1 | the flicker returns, which is what makes S2/S3 causality rather than luck |

All three restored and read back as installed at 23:37:29. The owner's verdict on the four windows is what turns
this table into a diagnosis, and it is the one input the counters cannot supply.

## Next

- With the owner back at the glass: rerun the ladder and take the per-stage verdict; take the finger axis verdict
  (`piano-touch-flip=2`) on this set at the same time, it has been carried since `logs/touch-axis-ul92-ud.json`.
- If S3 is the quiet stage, the fix belongs in the flip completion: hold the swap until the latched surface is
  off the panel (the next latch, or the vblank after it) instead of at the latch, and keep the direct flip.
- The acceptance chain does not grade flicker, so it runs regardless:
  `overnight-suite.ps1 -Prefix ul95fixacc -Legs all` (pid 26020, `logs/ul95fixacc-suite.log`, 23:41:52 start).
