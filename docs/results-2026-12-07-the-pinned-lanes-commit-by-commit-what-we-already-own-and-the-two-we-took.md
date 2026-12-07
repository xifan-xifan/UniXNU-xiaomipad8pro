# The pinned lanes commit by commit: what we already own, and the two things worth taking (2026-12-07 evening)

`docs/upstream-pins-2026-12-07.md` measured the pins in the morning and the two follow-ups closed the pull queue and the
display/SMMU rows. This pass went one level deeper: every lane's own commits, listed and matched against our history,
so that "what is upstream" is answered per commit rather than per repository. Method: the GitHub `compare/<pin>...HEAD`
counts for all 32 rows of `unixnu.lock`, then each lane's `commits/main.atom` for the subjects. No clone, no pin moved.

## The count, and the verdict per lane

| Lane | ahead of our pin | verdict |
| --- | --- | --- |
| UniXNU (core) | 705 | reference: the CLI, prelink and profile work our native line replaced; nothing to take as a whole |
| UniXNU-sheng | 861 | reference board (sheng): its r16 series arrives through the component lanes below |
| AdrenoMetal | 243 | reference: behind ours on the translator/adapter rows (`docs/results-2026-12-07-the-rest-of-upstream-...`), still the largest drift on the GPU side |
| Project-SunUEFI | 561 | reference only (MemoryMapLib origin) |
| GopFramebuffer | 19 | **the one lane worth reading for our two open display complaints** (120 Hz latch-up escape, PLL-aware latchTimer, vsync phase-lock, surface fence default, IRQ fence wake) |
| ArmCpu | 17 | already ours: `patches/armcpu/0003-0008` are idle-latency, timer-PPI priority, atomic IPI counts, timer lateness, masked SPI attach, serialized SPI IPI configure |
| ShengUfs | 15 | partly ours; the open rows are "spin through short completion waits", "cache verified-root table pages", "keep a write's data in the cache" |
| QcaBluetooth | 15 | ours where it matters: the LE event mask is `piano-bt-lemask=2` (`67980b14`); "control bytes behind a stopped UART clock" is the remaining row |
| Ath12kWifi | 16 | ours: WPA3-SAE/TKIP is our own supplicant (`docs/drivers/wifi.md` §13.7); "packet metadata out of the DMA window" is open |
| DarwinBoot (9) + uefi-sheng (12) | 21 | the sheng r16 memory work: excluded-range window, ABL-reservation-derived 8 GiB map, reclaim of the DBI-dump and Kernel carveouts |
| ArmSmmu4K | 4 | "allocate page tables on demand" and "walk each 2 MiB leaf table once per pass" stay open; the snapshot-lock pair is not our flicker (previous pass) |
| ShengNovatekTouch | 3 | one new rule, taken below |
| RamBlock | 4 | "report the device as solid state" is ours (`58669342`); the store write-back rows describe what NativeUfs already does |
| AppleKeyStoreState | 4 | open and cheap to read: `kIOReturnNotFound` for per-user session handles |
| XnuPrelink | 3 | open: native `__TEXT` placed by its sections, and FairPlayIOKit's interior `_kernel_map`/`_ipc_kernel_map` slots |
| piano-uefi | 5 | its UniXNU-module rows are how pianoPkg got `UNIXNU`; we build the same modules natively |
| QcomDwc3, Mu-Silicium, Device-Binaries, piano-unixnu, edk2 feed | 6/67/9/24/0 | UEFI-side history we do not compile; checked, nothing to take |
| xnu, libdispatch, libplatform, AvailabilityVersions, ArmDTPlatform, Adreno830, AdrenoPM4, AdrenoFirmware, UniXNU-sm8750-common, openarmboot | 0 | identical or Apple-only tags |

## Taken this pass

`f47ed48c input:` - ShengNovatekTouch `988239b0`'s reference rule, adapted to `TouchMatrix.h`: the reference waits for
`kReferenceSettleFrames` (8, 67 ms at 120 Hz) of frames without a coupled rise before it follows the panel again, and it
moves at least one count per frame. The first rule keeps a lifting finger out of the reference; the second closes the case
where a drift under the 1/8 rate's quantum freezes the reference 1..7 counts under the panel for the rest of a session, which
is the shape of "the touch worked at boot and stopped answering". The rise test that decides "finger" stays ours (`a88c26d`
via `9f2d7ffc`), so a lone hot electrode still cannot freeze it. Host suite green: the eight quiet frames move nothing, the
plane is caught up with afterwards, and a 1-count shift lifts every node's reference.

Not upstream but found while chasing the same area: the SPMI lock words the kext users import were never defined by anyone
(PianoSpmi.h points at the board kernel, `docs/spmi-lock.md` at PianoA830, and the kernel copy only exists from k27 0097 -
past the series of the kernel this collection links against). `93bb181d` gives PianoA830 the copy beside the SCM, rail and
multimedia-vote words it already owns; `07dfc7b3` repins the eight governed-default rows the block moved. The KC link is the
check, so this row closes with the build below.

## The short list for the next passes

1. GopFramebuffer's latch/PLL/vsync work against the drag flicker and the Safari full-screen transition - the lane is 19
   commits of measured display timing, and ours is a separate implementation, so it is read-and-adapt, not a merge.
2. ArmSmmu4K on-demand page tables and the single-pass leaf walk, next to our own forward cursor (`ArmSmmu4KLive.c`).
3. AppleKeyStoreState `a6f1434d` (four commits, one behaviour) and XnuPrelink's fileset interior slots: both small.
4. The sheng r16 memory carveouts, once the kernel series question is settled: they change how much RAM XNU is handed.

The kernel-series question is now the binding constraint: the relink clone refuses `patches/k27/0067` (`bsd/kern/ubc_subr.c:106`)
so the tree stays at 0089 and the halt trail (0097) stays out of the collection.