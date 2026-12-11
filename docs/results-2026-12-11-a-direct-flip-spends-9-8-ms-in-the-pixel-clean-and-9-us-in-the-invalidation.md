# A direct flip spends 9.8 ms in the pixel clean and 9 us in the invalidation

`ul231-tlbi` (`34f757732f7e7422...`, kc `0b713e7c...`, `DpuFlip.o` `9ad165b1f26c8e68`), written unattended at 08:00
(`logs/ul231tlbi3-flash.log`: marker `17986ed6ccfa5d9a72cdbfa2fb881f2d` read back unchanged, `live args: MATCH` with
`merged kern.piano_bootargs: 1895 chars`, touch-flip gate passed, ledger `ul227-fencewhy.img -> ul231-tlbi.img`).

## What was built

`piano-dpu-tlbi` (default bank-wide, `=0` the old path) invalidates a window change with one `TLBIALL` when the window is
64 pages or wider, instead of one 64-bit command per page, and the flip path now times its own terms:
`clean: map-us pte/walk/tlbi` inside `mapPages`, `direct-us wire/check` inside `flipDirect`. Host side: the per-page rig
keeps its expectation under `tlbiAll=false` and a new rig checks the bank-wide one (`leafInvalidations == 0`, one
`TLBIALL`, one `TLBSYNC`, the co-master's entry gone and nothing faulting).

## The 90 s run (`/Users/Shared/piano-frametime-work --fps 120 --seconds 90 --load 16`)

| counter | before | after | delta per unit |
|---|---:|---:|---|
| shown flips | 1952 | 4063 | +2111 |
| maps | 10 | 939 | +929 (one per direct flip) |
| evictions | 24 | 2209 | +2185 |
| `map-us pte` | 2151 | 162279 | 172 us per map |
| `map-us walk` | 1097 | 2704 | 1.7 us per map |
| `map-us tlbi` | 3984 | 12031 | **8.7 us per map** |
| `direct-us wire` | 4291 | 969483 | **1.04 ms per map** (457 us per shown flip) |
| `direct-us check` | 30954 | 9118510 | **9.8 ms per direct flip** |
| `pixel-us` | 32922 | 7406556 | +7.37 s |
| to-boot | 13 | 1118 | +1105 of 2111 flips return to the boot framebuffer |

The probe in the same window: panel new-surface flips `10.299 Hz` (927 flips, 0 lost, 9863 skipped refreshes, p50 83.3 ms,
904 stalls over 50 ms, frame delta 911/16/0/0), `flip-thread work mean/p50/p95/max 10.208/10.346/11.437/12.381 ms`,
926 wakes by vsync, `presented cadence unavailable`. For comparison `ul227-fencewhy` over 60 s: panel `9.554 Hz`,
work p50 `10.325 ms`, maps +722, evictions +1475.

## What it settles

- The per-page invalidation is gone and it was cheap all along: 8.7 us per map on hardware, `leafInvalidations == 0` in the
  rig. Bank-wide stays as the default because it is strictly fewer stores, not because it bought the frame.
- A map, wire included, is 1.04 ms. So the morning's headline - the 10 ms is the map - does not survive its own counters.
- 9.8 ms of the flip thread's 10.3 ms is `direct-us check`, and the first term there is
  `KernelHw::surfaceDirectClean` (`package/PianoDpu/DpuFlip.cpp:581-592`): a loop over all 6672 window PTEs calling
  `aperturePage()` and `pmap_cache_attributes()` per page, then `surfaceCleanPhysical()` over the whole frame, then a
  barrier. The attribute question is answered again for every flip although the backing has not changed.
- Half the shown flips still end at the boot framebuffer (`to-boot +1105` of 2111), so the base keeps changing hands -
  that is the other thing the panel rate is paying for.
- Panel rate moved 9.554 to 10.299 Hz (+8%) with work p50 unchanged within noise: removing ~1 ms of a 10 ms path does not
  move a path that is only offering ~10 new surfaces a second. The next millisecond has to come from the clean.

## Next, in that order

1. Split `direct-us check` into the attribute loop and the physical clean, and move the attribute proof to the moment a
   window is wired (per backing, once) instead of per flip.
2. Then A/B the whole-frame clean itself: the non-direct path already skips a verified write-combined backing
   (`piano-dpu-clean-skip=1`, `m2 policy 1 writes 0`), and a direct base rendered by the GPU is that same case.
3. Grade both on `direct-us check`, `pixel-us`, `piano-frametime`'s `work_ms` p50 and the panel new-surface Hz.

Tooling note: `machdep.piano_dpu_snapshot` is 40 lines now that the clean section gained a line, so the round script reads
`head -45` instead of `head -30` - at 30 the clean lines, which is where every number in this file comes from, were cut.
