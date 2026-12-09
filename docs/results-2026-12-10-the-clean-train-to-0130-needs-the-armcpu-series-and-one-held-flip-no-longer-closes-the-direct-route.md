# 2026-12-10 the clean train to 0130 needs the armcpu series, and one held flip no longer closes the direct route

## The train

`K27_TREE_TOP=130` alone does not stop at 130: a k273 train is base(53..top) + `patches/k273` + every later
`patches/k27` patch, so the tail (0131-0141, written against the preparation tree that no longer exists) came along and
`git apply` refused it. `K27_SERIES_CAP` is the second half of the switch (`tooling/repro/k27-inputs.py:series_cap`), and
with `K27_TREE_TOP=130 K27_SERIES_CAP=130` the clean tree applied 53..130 plus `patches/k273` and planned its segments.

That link then failed on `Undefined symbols: _armcpu_timer_deadline, _armcpu_timer_stats_format` (from `rtclock_early_init`
and `sysctl_armcpu_timer_stats`), so a train above 0089 is not linkable without `patches/armcpu`: `K27_ARMCPU_SERIES=0` is
only an 0089 recipe. With the armcpu series on and the relink planned from the linked kernel (`a7c60aab`) the train finished
`exit=0` in 2 min 21 s:

    ~/Codex/kbuild-0153/k273-native-wc-0130-cap0130/obj/DEVELOPMENT_ARM64_BCM2837/mach.development.bcm2837.unstripped.noctf
    sha256 1ceae75ff82ca0739f345ffccaba857ac334ec331a82052c0d937160cad31dad   (27,717,176 bytes)

The KC step (`UL205_KERNEL_ROOT=... bash ~/Codex/ul205-kc.sh`) now links ten native kexts against it with 0 problem slots,
including PianoDpu, PianoA830, PianoKeyboard and PianoDwc3 - the `_piano_halt_stage` refusal of the 0089 kernel is gone
because patch 0097 is inside the series.

## The direct route closes and stays closed

`piano_dpu_direct_scanout` on ul202 read `hits=1` and then `dpu-off` climbing past 7,500: one held flip
(`direct flip held: bad 8`, the producer verdict read 0) set `directFailed`, nothing ever cleared it, and `requestDirect`
answered off for the rest of the boot. Everything after it, the pointer among them, was copied by CPU.

`closeDirect()` now records why the route closed (holds in a row, the time, and whether an SMMU fault or an underrun was
seen with a surface on the panel), and `directReopen()` offers the route again once the panel is provably back on the boot
framebuffer, nothing is shown or pending, the cool-down has passed, no hardware fault was ever seen with a surface up, and
the holds have not run out in a row. Two new arguments: `piano-dpu-direct-reopen-ms` (5000; 0 keeps the old behaviour) and
`piano-dpu-direct-reopens` (3). A base taken cleanly restarts the count.

Host side: `tooling/k27/build-native-piano-dpu.sh` on `mac-lan` against kbuild-0153's recipes - all host tests green
including `dpu_flip_host`, 7 objects in `out/native-kexts/PianoDpu`. Built, to be run: none of this has been on the panel.

## The KC's next blocker

`com.unixnu.driver.PianoNullEthernet: unresolved symbol __ZN19IONetworkController29_RESERVEDIONetworkController5Ev`.
Every native object carries `_RESERVED*` references (PianoNullEthernet: 154 across OSObject, IORegistryEntry, IOService,
IONetworkController, IOEthernetController), and those resolve for the kernel-core classes but not for the two network ones
- `strings` over `out/inputs/k273/kc/kc273-mac17j.bin` finds no `_RESERVED*` for any class, and the padding declarations come
from `libkern/c++/OSMetaClass.h`'s `APPLE_KEXT_VTABLE_PADDING`, which is 1 unless `TARGET_OS_IPHONE`. The macro's value in
the recipe and what the 27.3 base's IONetworkingFamily actually exports still have to be measured before anything is changed:
padding on/off also moves vtable slots, so guessing here produces a kext that links and breaks later.

Measured, with `tooling/kc/kc_vtable.py` over the pinned base and the staged headers: the base's `IONetworkController`
pads slots 8..31 of 361 (its last real methods are `setInputPacketPollingEnable`, `pollInputPackets`,
`networkInterfaceNotification`, `allocatePacketNoWait`, `setHardwareAssists`), while the staged 27.2 header declares
slots 2, 3, 4 and 5 as `OSMetaClassDeclareReservedUnused`. The 27.2 header is therefore four methods behind the
collection, and that is the whole unresolved symbol. Every other inherited class agrees with the base: `OSObject`
0..15, `IORegistryEntry` 0..31, `IOService` 0..47, `IOHIDDevice` 18..40, `IOBlockStorageDevice` 4..31,
`IOEthernetController` 10..31, and `AppleUSBXHCI`, `IOAESAccelerator`, `IOAccelerator`, `IOMobileFramebufferLegacy`
carry no padding on either side.

`tooling/kc/check-vtable-padding.py` now reads both sides and fails before the compile, so this cannot be discovered
twenty minutes into a collection build again. What is still missing is a 27.3 `IOKit/network` header set: neither the
KDK (kernel headers only) nor the pinned xnu tree carries the families, and `apple-oss-distributions` has no
`IOKitFamily`. The four slots are named by the base's own symbols, so the header can be brought up to the collection
and re-checked with the new guard; that, not the kext source, is what stands between kbuild-0153 and `kc-ul205.bin`.
