# The clean train stops at 0130, and the storage kext objects do rebuild

Measured on the build host 2026-12-09, 22:40 to 23:20, on `mac-lan`. Nothing in this file was run on the tablet; the board was off the
network and no USB device was attached on either host, so nothing here was flashed.

## What a clean train can and cannot produce

`patches/k27` is not applicable in full from the pinned XNU. At `K27_TREE_TOP=141`:

```
error: patch failed: bsd/kern/kern_shutdown.c:284
error: bsd/kern/kern_shutdown.c: patch does not apply
k27 kernel: k27/0131-k27-piano-restart-failover-...patch: patch does not apply to pinned XNU
```

so the newest clean-applicable recipe is **top 0130** - consistent with the earlier note that the tail was authored on the prepared
tree that has since been deleted. The parity recipe the installed kernel declares (top 89, cap 89) builds and links, but it cannot host
kext objects compiled from this repository's current sources, because `package/NativeUfs` calls `_piano_halt_stage`, which
`patches/k27/0097-k27-persistent-halt-trace.patch` defines, and the KC says so rather than mis-linking:

```
KC link: com.unixnu.driver.NativeUfs: unresolved symbol _piano_halt_stage
```

That is the reason the image round on this host builds at top 0130 and not at the installed kernel's 0089: 0097 is in the part of the
series the installed kernel never carried, and the drivers now ask for it.

## `storage-abi/include` is rebuildable after all

`docs/results-2026-11-26-storage-abi-two-public-routes-tried.md` concluded that the storage objects could not be rebuilt because
`storage-abi` is a hand-authored ABI description with an audit that lives in unpublished sources. The header half of it exists on this
host from that same round: `~/Codex/storage-repro/out/include` (20 headers, 2026-11-26, `IOKit/storage/*.h`). Staged as
`<header-root>/storage-abi/include` (the extra `include` level is what the build scripts' `-I` expects), both storage kexts build:

```
== build-native-ufs          rc=0
== build-native-ram-block    rc=0
vtable check NativeUfsBlock vs IOBlockStorageDevice: 0 problem slots
com.unixnu.driver.NativeUfs: linked, header at 0xfffffff007c9c990, 712 pointers
```

`tooling/kc/kc_vtable.py` compares our subclass against the base class as the kernelcache carries it, so the *slot order* is verified at
link time by the tool that also produces the collection. What it does not verify is member size and offset inside the base class; the
first boot still has to prove the root device, and this note does not claim more than a green link.

## One object was lost and found to be the wrong vintage

The suite run that compiled `NativeUfs` from the staged headers unlinked its targets first, and the pre-existing
`out/native-kexts/NativeUfs/NativeUfs.o` (built on this host in December against the deleted tree) went with them; the snapshot taken at
22:5x (`~/Codex/native-kexts-20261209-225x`, 368 objects) postdates it. The only other copies on either host are older:
`out/native-kexts/NativeUfs-upstream/NativeUfs.o` (Windows, 190,208 bytes, 2026-11-25) and
`~/Codex/UniXNU-xiaomipad8pro/out/native-kexts/NativeUfs-iobsd/NativeUfs.o`. The 11-25 object was linked in as a try and the collection
refused it (`unresolved symbol _native_ufs_store_end`), which is the outcome this repository wants: an older object cannot silently ride
into a set. The rebuilt objects are what the current `out/k27/kext/NativeUfs.json` describes.

## Staged header sets on a macOS host

`tooling/ci/stage-kext-headers.sh` now stages three of the four sets from the macOS SDK's `Kernel.framework/Versions/A/Headers`:
`inc-hid` (the kernel `IOKit/hid`, plus `HIDDriverKit` and the plain-name headers), `inc-net-piano` (14 headers of `IOKit/network`, what
PianoNullEthernet, PianoDwc3 and PianoWifiEthernet include) and `inc-gfx` (11 headers of `IOKit/graphics`, the same set
`tooling/k27/build-native-piano-a830.sh` stages on its own). The fourth is the storage wrapper above.
