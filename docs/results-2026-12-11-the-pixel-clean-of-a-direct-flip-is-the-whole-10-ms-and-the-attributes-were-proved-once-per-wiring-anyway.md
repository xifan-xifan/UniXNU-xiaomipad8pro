# The pixel clean of a direct flip is the whole 10 ms, and the attributes were proved once per wiring anyway

> Superseded 2026-12-11 09:4x by [a new epoch proves its backing rather than cleaning it](results-2026-12-11-a-new-epoch-proves-its-backing-rather-than-cleaning-it-and-the-panel-goes-from-10-3-to-14-3-hz.md): the direct path's clean is real, but the flip's 10 ms is the mapped path's epoch opening clean, so `ul233`'s control could not move the work histogram. The measurements below stand; the attribution below does not.


`ul232-attronce` (`0d27d94e8592d284...`, kc `kc-ul232.bin`, `DpuFlip.o` `9d14c36191eafbf1`), written unattended at 08:15
(`logs/ul232attronce-flash.log`: marker `4f8d1a9a07a3d6e111609e5a53e4ca13` read back, `live args: MATCH`, ledger published).
This build splits `surfaceDirectClean` into `attr` and `clean`, adds `fence`, and proves a window's page attributes once at
wiring (`piano-dpu-direct-clean=0` is the inert control for the next round).

## The 90 s run, same probe and load as `ul231`

| term | delta over the window | per unit |
|---|---:|---|
| shown flips | +2099 | - |
| maps | +956 | one per direct flip |
| `map-us pte` | +163,200 us | 171 us per map |
| `map-us tlbi` | +8,038 us | 8.4 us per map |
| `direct-us wire` | +969,143 us | 1.01 ms per map |
| `direct-us attr` | +285,594 us | 299 us per wiring |
| `direct-us clean` | +10,002,549 us | **~10.5 ms per direct flip** |
| `direct-us fence` | +2,287 us | 2.4 us per flip |
| `pixel-us` | +7,543,941 us | - |
| to-boot | +1120 | of 2099 shown flips |

Probe: panel new-surface flips `10.527 Hz` (947 in window, 0 lost, 9838 skipped refreshes, 933 stalls over 50 ms, frame delta
935/12/0/0), `flip-thread work mean/p50/p95/max 10.232/10.339/11.104/12.282 ms`, 947 wakes by vsync.

`attr` and `clean` also receive the cursor plane's own calls (`DpuFlip.h:1354`), so the clean figure is an upper bound for
the base; the base's own bracket (`direct-us check`, +9,168,990 us) is 9.7 ms per flip, and the ring's work p50 is 10.339 ms.
Either way the ordering is settled: **the pixels' cache clean is the 10 ms**, everything else in the flip is a millisecond.

## What the once-per-wiring change bought, and why it is nearly nothing here

A wiring's attribute proof costs 299 us and now runs once per wiring instead of once per flip. But maps and flips are 956 and
947: the direct base is a *different IOSurface every frame*, so every flip is a fresh wiring and the two rates are equal.
Caching along the flip axis therefore cannot help while the producer hands over a new surface each frame - which is also why
the window-reuse attempt (ul230) measured worse. The clean is where the frame is spent, and it is a full-frame clean:
26 MiB at ~2.5 GB/s is 10.5 ms of `DC CVAP`, exactly the observed number.

## Next

`piano-dpu-direct-clean=0` with everything else unchanged. If the panel shows correct pixels (`gop-shot` compared,
`underruns 0`, no SMMU faults) and the work p50 falls to the wire's ~1 ms, then the CPU clean of a GPU-written base is
simply not needed and the daily candidate ships that; if pixels go stale, the clean goes to the damage rectangle instead.

## The boot that had to be rebooted

This boot first parked at the login panel: `WindowServer-2026-12-11-081651.ips` is an `EXC_BAD_ACCESS` at 51 s of uptime
inside the soft-GPU bridge (`tu_cs_alloc` under `vk_common_CmdPushDescriptorSetKHR` under
`metal2vulkan_runtime::render::Recording::record`), and this seed has no SecurityAgent, so a parked loginwindow has no way
in. `autoLoginUser=piano` and `kcpassword` are correct (`dscl . -authonly piano 123456` answers 0); a plain
`shutdown -r now` brought the desktop back unattended (Dock and Finder running 1 min after the boot). Nothing about
PianoDpu is in that stack, but the crash family is a daily blocker of its own: a boot that loses the window server before
auto-login lands has no unattended route back.
