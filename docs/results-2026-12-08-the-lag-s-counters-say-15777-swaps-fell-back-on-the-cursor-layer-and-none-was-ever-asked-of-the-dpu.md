# 2026-12-08 · the lag has a counter now: 15777 swaps fell back because of the cursor layer, 0 direct hits

Read live on the ul173 set (boot of 08:52, `ssh` over the USB gadget), no reboot and nothing written:

```
$ sysctl -n machdep.piano_dpu_direct_scanout
hits=0 fallbacks=16123 disabled=0 layers=0 roles=12 z-order=0 ... format=334 ... cursor=15777 slot-move=0 ...
$ sysctl -n machdep.native-gop-display-cursor-plane
1
```

and from the console ring (the full lines, the tail that used to be cut by the line limit):

```
NativeGopDisplay: flip mode: 334 swaps flipped (no copy, no refresh copies; 334 '&BGA' plane 0), 15346 copied
  (PianoDpu refused them, is not serving, or a cursor was on the panel: 15346); surface maps: 0 prepared read-only, 0 failed
PianoA830: R3b DISPLAY at-us=2675579273 period-us=10000015 submitted=16898 shown=15680 dropped=0 copies=91
  mean-us=20577 max-us=35796 prepare-us=0 read-us=106 convert-us=1066 write-us=1556
```

What that says, in order:

- The direct-scanout path never once carried a frame this boot (`hits=0`), and 15777 of its 16123 refusals are
  `Reason::cursor` — `gopdirect::compositorHandoff`'s `if (active & 2u) return Reason::cursor;`, i.e. the composed frame the
  compositor hands over still has the cursor *in* it (`GopDirectScanout.h:207`). The remaining 334 are `format`, which is the same
  count as this boot's `'&BGA'` plane-0 flips, so the frames that did move moved by the flip path and the rest were copied.
- Nothing on the PianoDpu side refused anything: every `dpu-*` counter is zero. The DPU was never asked.
- A copy is the expensive branch: `mean-us=20577 max-us=35796` per copy (read 106 us, convert 1066 us, write 1556 us of that),
  against a panel that is being refreshed about 58 times a second. That, not the GPU's clocks, is what the owner feels as lag; the
  cursor-plane A/B earlier (56.27 Hz on, 58.67 Hz off) had already cleared the clocks and the plane of it.
- `machdep.native-gop-display-cursor-plane` is 1 (the switch is on) and `machdep.native_gop_flip_lossless` is 1, so this is not the
  knob being off: something is keeping the cursor layer inside the composed frame even while the plane is enabled. `piano_dpu_snapshot`
  adds one more thing to look at while doing that — the cursor's own SMMU bank reports a fault:
  `cursor SMMU bank 2: sctlr 00000061 ttbr0 000000091fa98000 fsr 00000400` (CB_FSR bit 10 set, and `sctlr` is short the ASIDPNE bit
  that `WifiSmmuWindow.h`'s note says piano's SMMU always drops on read-back).

Not decided yet, because the boot's own lines are what say why: `composition: layer 0 the frame, layer 1 the cursor ...`
(`NativeGopDisplay.cpp:1703`) and the cursor-plane line at `NativeGopDisplay.cpp:2885` were rotated out of the monitor's ring before
this read. ul174's first-boot capture (`logs/usb-console/ul174-first-com.log`) will have them, together with up to eight
`flip refused (name)` lines (`NativeGopDisplay.cpp:3740` logs at most eight per boot). The next step after that capture is the
cursor layer's route to plane 1 — the frame should be flippable while the pointer sits on it, which is what `Reason::cursor` is
currently refusing 97.8 percent of the time.

No change to the tree in this file: the counters and the two notes are all run-time reads.
