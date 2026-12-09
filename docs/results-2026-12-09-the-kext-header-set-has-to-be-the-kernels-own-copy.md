# The kext header set has to be the kernel's own copy, and a clean train now produces a kernel

Measured on the build host 2026-12-09 (Mac, `mac-lan`), after `a7c60aab` made the relink layout settle. Nothing here was run on the tablet.

## Two clean kernels exist

`tooling/native/ul205-clean-build.sh` at `K27_TREE_TOP=89 K27_SERIES_CAP=89 PIANO_K27_GPU_TIER_WC=1` finished with `exit=0` twice:

| build root | recipe | linked kernel SHA-256 | layout passes |
|---|---|---|---|
| `~/Codex/kbuild-0148/k273-native-wc-0089-cap0089` | k273 top 89, cap 89, WC, `patches/armcpu` applied | `bf127d4dd508efd0b20f...` | 2 |
| `~/Codex/kbuild-0149/k273-native-wc-0089-cap0089-noarmcpu` | same with `K27_ARMCPU_SERIES=0`, the recipe the installed kernel declares | `71424d21b80f46baf709...` | 2 |

Both record `layout_passes` with the reference first and the first linked kernel second, which is what `a7c60aab` added: the
declared reference reserves 0xabc000 of `__TEXT_EXEC` and this train links 0xad0000, so the second pass - planning from the
kernel just linked - is what makes the relink fit. The patched sources are what was compiled: `strings -a` over the linked
kernel finds `piano-boot-guard` (0063), `piano-sleep-rpmh` (0086-0088), `piano-halt-trace` (0073) and `volfs` (0085).
Neither kernel has been booted: no USB device on either host.

## `inc-hid` from the SDK's `IOKit.framework` is the wrong set

The header set the kexts read is named by an include path (`IOKit/hid/IOHIDDevice.h`) that exists twice in the macOS SDK:

| file | guard |
|---|---|
| `SDK/System/Library/Frameworks/IOKit.framework/Versions/A/Headers/hid/IOHIDDevice.h` | `_IOKIT_HID_IOHIDDEVICE_USER_H`, includes `<CoreFoundation/CoreFoundation.h>` |
| `SDK/System/Library/Frameworks/Kernel.framework/Versions/A/Headers/IOKit/hid/IOHIDDevice.h` | `_IOKIT_HID_IOHIDDEVICE_H`, the class `PianoKeyboardHID : public IOHIDDevice` needs |

`docs/results-2026-12-09-a-kernel-recipe-that-stops-at-0089-...md` recorded re-deriving `inc-hid` from the first one; a kext
built that way stops at `CoreFoundation/CoreFoundation.h file not found`. `tooling/ci/stage-kext-headers.sh` (added here)
stages the second one, plus `HIDDriverKit` (the kernel header includes `<HIDDriverKit/IOHIDDevice.h>`) and the top-level
`TargetConditionals.h`/`Availability*.h` the kernel headers name without a directory.

Apple ships `IOHIDPrivateKeys.h` - which the kernel header includes - only inside iOS kernel builds, and nothing in
`package/` references a symbol from it: PianoKeyboard compiles against a guarded empty stand-in. If a future kext needs a
key, declare it in that stand-in only after confirming the symbol in the kernelcache the kext links against, because
`PianoKeyboardHID` and `PianoKeyboardMT` override `IOHIDDevice` virtuals and a wrong declaration is a wrong vtable.

`inc-net-piano`, `inc-gfx` and `storage-abi/include` still come from the kernel build tree; the script names what it did not
stage instead of pretending.

## The kext built

`tooling/k27/build-native-piano-keyboard.sh` with `PIANO_K27_TREE` pointed at the staged set and the recipes symlinked into
it (`out/x12377/build/xnu/k27-native-obj` -> `~/Codex/kbuild-0148/k273-native-wc-0089-cap0089/obj`, `xnu-m` -> the same
root's `xnu`) runs green: `irq_host` and `keyboard_host` pass (20124 I2C waits, the pinned MCU image at 50668 code bytes /
101 blocks), and three objects land in `out/native-kexts/PianoKeyboard`. The MCU image came from
`out/k27-independent-20261120/host-run/MCU_Upgrade.bin` on the Windows host - 83,436 bytes, SHA-256
`c03d6b650cb85a983359c6686d831875df10ee1206fd31afc1403baefeb7e407`, equal to the pin in the script.

Rebuilding the kexts against these headers replaces the objects inside the installed set, so a set that mixes the two should
not be flashed until the `IOHIDDevice` view is compared against the installed kext rather than assumed.
