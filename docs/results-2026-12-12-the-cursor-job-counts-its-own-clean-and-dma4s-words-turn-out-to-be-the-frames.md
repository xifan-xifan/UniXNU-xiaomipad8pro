# 2026-12-12 - the cursor job's own numbers, and the frame pipe's words beside DMA4's

The pointer's fragments are the DMA4 plane's read of the glyph, not our composition (see
`results-2026-12-12-the-pointer-our-composition-draws-is-one-clean-arrow-so-the-fragments-belong-to-the-cursor-plane.md`), and the two
rounds before this one could not say what the plane had been given. ul254-probe (87290e96) added three measurements; the first boot on it
then found a regression of its own, which is recorded here first because it explains ul254's panel.

## 1 PianoDpuCursorRequest and the flip it carries shared one version word

The request begins with `PianoDpuFlipRequest frame`, and PianoDpu read `frame.version` twice: for the cursor entry (against
`kPianoDpuCursorVersion`) and for the co-flip through `checkSurface` (against `kPianoDpuFlipVersion`). The two constants had been equal
since the cursor path was written, so raising the cursor's to 2 refused the *frame* of every cursor job. On the panel, from
`machdep.native_gop_cursor` at 19:07 on the ul254 boot:

    plane=on shown=0 ... swaps=0 ... refused=3196 frame=2508,shadow=4,route-bonded=1 flips=18 lossless=7 copies=3192

Every cursor job's `flipSurface` was refused for version, `refuseCursor` hid the plane, and 3192 frames were copied instead of flipped -
both a pointer drawn by the CPU and a frame path doing that work. Fixed by giving the cursor its own word (`cursorVersion`, a2594d0a and
329a5a39) and leaving `frame.version` to the flip. The same line on ul255-probe2 (8a08221f) at 19:20:

    plane=on shown=1 ... swaps=3 ... refused=1 route-bonded=1 flips=4176 lossless=4168 copies=1 cursor_forced=1 probe=0 clean=4164/0

Rule kept: a version word that two callers read has to be owned by one of them. `size` still says which struct arrived.

## 2 The glyph's D-cache clean runs, on every job, and it is cheap

`clean: cursor glyph calls 4403 failed 0 us 89195 bytes 288555008` - 4403 cleans of the whole 65536-byte surface, none failed, 89 ms of
CPU across the boot (~20 us each). The suspicion that the forced clean never executed was an artefact of where the counters were taken:
the flip path adds `directAttrUs`/`directCleanUs` as deltas around its *own* calls, so a cursor job's clean could not reach them, and a
boot of 1258 cursor jobs printed `attr 143351 clean 129` without saying anything about the cursor. The cursor's clean now reports its own
calls, failures, microseconds and bytes, and carries per job whether it ran.

What that does not settle: the clean is a CPU operation over the surface's pages. If WindowServer paints the cursor with the GPU, the
dirty lines are the GPU's and a CPU clean cannot reach them; `seed_changes=0` and `surface_changes=0` across 4166 jobs on this boot are
consistent with in-place repaints that never re-create the surface. That is the remaining cache-side hypothesis, and it is a GPU-side
question (PianoA830), not a DPU one.

## 3 DMA4's words are the frame pipe's words

`machdep.piano_dpu_snapshot` prints both pipes side by side (ul254 added the dump; this is ul255 with the plane shown):

    pipe 8 (the cursor): src-size 00800080 src-xy 00000000 out-size 00800080 out-xy 000a000a
    pipe 8: src0 18020000 ystride 00000200 format 000237ff unpack 03020001
    pipe 8: opmode 80000000 ubwc c0000101 fetch 00000087 qos 00000001
    pipe 0 (the frame): src-size 08580640 src-xy 00000000 out-size 08580640 out-xy 00000000
    pipe 0: src0 10000000 ystride 00003200 format 000236ff unpack 03020001
    pipe 0: opmode 80000000 ubwc c0000101 fetch 00000087 qos 00000001

For a 128x128 glyph at (10, 10) with a 512-byte row, every word on pipe 8 is what was asked. `UBWC_STATIC`, `FETCH_CONFIG` and
`QOS_CTRL` - the registers a cold pipe would be expected to be missing - are **identical** on both pipes, so "the pipe showing the frame
has sane words and DMA4 does not" is dead: the cold-pipe hypothesis has no evidence behind it, and probe bit 4 (copy them) cannot change
anything. The frame's own format is 0x236ff/0x237ff depending on whether the base layer was programmed with alpha, which is the same
value the cursor uses, so the cursor's format word is not unique either.

What is left, in the order the probe bits can test them on the glass: the three `0x100/0x110/0x120` words the cursor path writes and no
other pipe does (bit 3, leave them alone); the stride semantics of `YSTRIDE0` for a packed 32-bit format (bits 1 and 2, width*4 and
doubled); drawing the glyph's own opaque box instead of the whole 128x128 (bit 6, which also says how much of the quad is padding); and
SRC_FORMAT without the alpha-enable bit (bit 0). A further candidate the dump raised and the mask cannot yet reach: zeroing the cursor
pipe's `UBWC_STATIC` - both pipes carry 0xc0000101, and the frame's surfaces really are compressed (`shot: source=flip format=&BGA`)
while the cursor's is linear, so a shared static word is worth switching off once.

## 4 Where the unattended part stands

`esp-write-round.ps1 -ViaFastboot` ran both rounds without a key press (marker written in macOS, `reset fastboot` on COM5, ESP written
from the maintainer session, first boot captured, marker read back, `live args: MATCH`, `source=flip format=&BGA layout=8-bit allzero=0`).
`post slot-retry-count:a = 3` and `slot-successful:a = yes` after the ESP write, so the retry budget answered the question the 18:12 round
left open. `door-loop.ps1` is still not resident, and that is what the unattended claim is actually short of.
