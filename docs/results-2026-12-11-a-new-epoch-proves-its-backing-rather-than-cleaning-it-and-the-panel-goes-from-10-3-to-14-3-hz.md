# A new epoch proves its backing rather than cleaning it, and the panel goes from 10.3 to 14.3 new surfaces a second

`ul234-initverify` (`266e39dc12d83dc2d44d2db46e21737b38bbc07a81fb196739dede63097d1daf`, kc `kc-ul234.bin` `514ff73694e0b108`,
`DpuFlip.o` `fc68accfb21fabf5`), written unattended at 09:18 (`logs/ul234-flash.log`: pre marker `3c8339a0a0f00461d6f781e92c520b99`
read back, `live args: MATCH` with the merged line at 1895 chars, boot_b untouched, ledger published). No boot argument was added:
the new behaviour is `piano-dpu-clean-init`'s default, and `=0` or `machdep.piano_dpu_clean_skip=0` restores the old boot.

## The 10 ms was the epoch's opening clean, not a flip's

`flip-thread work` in the frame-time probe is fed at exactly one place, `DpuFlip.h:1166`, which is the mapped zero-copy path's own
bracket `p0 - t0` (map plus clean). The direct path never enters that histogram, so every `direct-us` figure from the last three
rounds was a different account, and `ul233-noclean` (`piano-dpu-direct-clean=0`, work p50 unchanged at 10.256 ms) was a control on
the wrong number. The summary line had the right one all along: `935 cleans mean 7867 us` beside `935 maps mean 2082 us`, which is
the 10 ms the probe reports, term by term.

A flip that brings a new window opens a `CleanEpoch` for it, and opening meant a whole-backing clean first and the attribute proof
after - a proof that then declared the window eligible, needing no clean on any later flip. The clean answered a question the very
next statement answered. `prepare` can now be asked to prove first (`DpuClean.h`, `verifyFirst`), and a window whose pages are all
write-combined has no dirty CPU line to carry out, which is the same reason the skip path is trusted for the flips after the first.
A window that does not prove out still takes the old path: whole-backing clean, proof, subrange clean if that fails.

## One 90 s probe, same probe and load as `ul231` to `ul233`

| term | `ul232-attronce` | `ul233-noclean` | `ul234-initverify` |
|---|---:|---:|---:|
| panel new-surface flips | 10.527 Hz | 10.348 Hz | **14.259 Hz** (1284 in window, 0 lost) |
| interval p50/p95/p99/max ms | 75.001/191.666/408.340/825.012 | 75.001/191.666/408.340/825.012 | 75.003/**91.668/100.002/158.335** |
| `clean: pixel-us` over the window | +7,543,941 us | +7,356,313 us | **0 us** (unchanged across the run) |
| epoch opens | `init 935` | `init 935` | `init 0 verified 416 skip 1478` |

Kernel counters over the probe's own window (`clean:`, `map-us`, `direct-us` before 09:22:00 and after 09:23:00): 408 maps,
`map-us pte` +54,975 us = 135 us per map, `direct-us wire` +290,082 us = 0.71 ms per wiring, `attr` +92,971 us = 228 us per wiring,
and `direct-us clean` +2,980,528 us = **7.3 ms per wiring**: with the epoch clean gone, the direct path's own whole-window pixel
clean is now the largest remaining term, and it is asked the same question the attribute proof has already answered.
`flips: 627 in the last 60 s ... 416 maps mean 2581 us; 0 cleans ... 1442 ms of flip work`.

## Pixels

The opening clean is the only clean this removes, and it removed 7.9 ms of every new window's first flip, so the risk was a stale
line surfacing as garbage. A scanout capture after the probe is clean: `/Users/Shared/v234.png` (Dock, Finder, Safari tabs, the
calendar plate and the desktop icons all correct, no torn or ghosted region), and 1284 latched flips reported no SMMU fault, no
underrun and no clean failure (`failed 0 alias-failed 0 without 0`).

## Corrects

`docs/results-2026-12-11-the-pixel-clean-of-a-direct-flip-is-the-whole-10-ms-and-the-attributes-were-proved-once-per-wiring-anyway.md`
named the direct path's clean as the 10 ms. Its own numbers contradict that reading - `ul233` turned that clean from 10.0 ms per
flip to 0.4 us per flip and the panel, the work histogram and the stall count did not move - and this round explains why: the two
accounts are separate. The claim is superseded by this file; the measurements in that file stand.

## Next

Gate `surfaceDirectClean`'s pixel pass on the same proof it already runs once per wiring, so a verified write-combined window is
left alone on the direct path as well (`piano-dpu-direct-clean` stays the knob, `machdep.piano_dpu_clean_skip` the control). Expect
the per-wiring cost to fall from 8.4 ms to about 1 ms and the panel's floor to follow.
