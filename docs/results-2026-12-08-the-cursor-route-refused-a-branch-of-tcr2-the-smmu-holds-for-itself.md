# The cursor route refused a branch of TCR2 the apps SMMU holds for itself (2026-12-08)

Two rounds to say what one register was worth. ul178 named the term (route-smmu, 674 times, `plane_swaps=0`), ul179 paired
each register the proof reads with the value the bank was set to, and the pair that disagreed was TCR2.

## 1. What the tablet said

ul179, first boot (`out/persistent/ul180-tcr2held.img`'s predecessor, boot 13:49:32, `live args: MATCH`):

```
cursor SMMU bank 2: sctlr 00000061 ttbr0 000000091fa94000 fsr 00000400
cursor route: want 00000061 1fa94000 00000009 00800020 00038001 00000044 00000002 00000800 (refused at tcr2)
cursor route:  got 00000061 1fa94000 00000009 00800020 00038061 00000044 00000002 80020800 (sctlr ttbr0lo ttbr0hi tcr tcr2 mair0 s2cr smr)
```

Seven of the eight pairs agree. The fifth is the whole story: `tcr2` wants `00038001`, the bank holds `00038061`, and the
difference is bits 5:6 - the two bits below PASize that `tcr2S1()` does not set and does not own.

## 2. Why the two values differ, from the same boot's console

`logs/usb-console/ul178-first-com.log` (same shape on ul179's boot) gives the bank at three moments:

| moment | line | TCR2 |
| --- | --- | --- |
| as found | `smmu: bank 2 (group 2, stage 1, ...) as found: ... tcr2 00000060 ... our table at 0x91f98c000` | `00000060` |
| after `enableBank` | `smmu: translation on in place: sctlr 00000061 tcr 00800020 tcr2 00038061 ...` | `00038061` |
| 40 min later | `cursor SMMU bank 2: sctlr 00000061 ttbr0 ...` | `00038061` |

`enableBank` writes `wantRegs()`'s `tcr2`, which is `tcr2S1(pasize)` = `00038001` for this SMMU's 36-bit output size, and the
register reads back `00038061`. It kept the boot loader's `0x60`: bits 5:6 of a stage-1 TCR2 are not this implementation's to
take from a write. `enableBank` checks the readback of TTBR0 and TCR but not of TCR2, so the install reported success and
nothing else looked at that field again - until the cursor route proof, which compared the whole word.

The bank itself is right: the identity map of the splash, both IOSurface windows and `fsr` clean for the whole boot all follow
from the walk, and the direct flips that did happen (21 of them) went through it. So the register is not wrong and neither is
the walk; the comparison was.

## 3. What that cost

`cursorRoute()` is the gate for the DMA4 cursor plane, so on this unit the plane has never been taken: `plane_swaps=0` on every
boot, and every refusal carried the same term. With no hardware cursor layer WindowServer composes the pointer into the frame,
which is what `machdep.piano_dpu_direct_scanout` counts as `quiet-glyph-off-stage` on 842 of 863 fallbacks and what makes a
pointer move cost a whole-panel copy (`mean 20.6 ms` against an 8.3 ms period). The drag flicker, the stutter on a
fullscreen transition, and the frames a copy thread finishes 30 ms late are downstream of this one comparison.

## 4. The change

`DpuSmmu.h` keeps what the bank keeps for us: `wantRegs` now returns `tcr2S1(p.pasize) | (found.tcr2 & ~kTcr2Owned)` with
`kTcr2Owned = 0x00038007` (PASize 2:0, SEP 17:15), the same way it retains the ASID's upper byte in TTBR0 and MAIR1. That
makes the value `enableBank` writes the value that reads back. `enableBank` now reads TCR2 back over the owned bits, so a bank
that ignores the write fails at install with `the bank ignores our writes (TTBR0/TCR/TCR2 readback)` instead of quietly
losing the cursor plane for the boot. `smmuProof` compares TCR2 over the owned bits too, so an implementation that forces bits
cannot refuse the plane again.

Host side (`tooling/k27/build-native-piano-dpu.sh`, all green): `wantRegs` with a boot loader that left `0x60` is pinned to
`00038061` with PASize and SEP intact; the proof test refuses a changed owned bit and passes a bank that holds an unowned one;
the seven terms still name themselves.

**built, to be run:** ul180 (`--name ul180-tcr2held`) carries this. The grade is `cursor route: ... (proved)` in the snapshot,
`plane_swaps` and `plane_moves` growing while the pointer moves, and `tooling/native/cursor-plane-round.ps1` saying so.
