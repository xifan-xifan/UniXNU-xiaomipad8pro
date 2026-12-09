#!/bin/bash
# Stage the native kext header sets from what a macOS host actually has, into a self-contained directory pair
# that K27_KEXT_HEADERS can point at (docs/ci.md "Native kext headers").
#
# Why this exists: the kexts include <IOKit/hid/IOHIDDevice.h> for the IOHIDDevice *class*, so the header set has to be
# the kernel variant. The macOS SDK carries it under Kernel.framework/Versions/A/Headers (guard
# _IOKIT_HID_IOHIDDEVICE_H), while IOKit.framework/Versions/A/Headers carries the user variant (guard ..._USER_H), which
# pulls in CoreFoundation and fails to compile a kext. A header set rsynced from IOKit.framework is therefore the wrong
# set even though the include path is identical.
#
# The SDK's kernel copy also includes <IOKit/hid/IOHIDPrivateKeys.h>, which Apple ships only inside iOS kernel builds.
# Nothing in this repository's kexts needs a symbol from it (measured: PianoKeyboard compiles against an empty file), so
# the staged set carries a guarded empty stand-in. If a future kext does need a key, declare it here only after its
# symbol has been confirmed in the kernelcache the kext links against.
#
# inc-net-piano, inc-gfx and storage-abi/include are produced by the kernel build (the patched XNU tree and the
# IOStorageFamily wrapper); this script stages what the host can supply and reports the rest.
set -euo pipefail
D=$(cd "$(dirname "$0")/../.." && pwd)
OUT=${1:?usage: stage-kext-headers.sh <destination>}
SDK=$(xcrun --sdk macosx --show-sdk-path)
H=$SDK/System/Library/Frameworks/Kernel.framework/Versions/A/Headers
[ -d "$H/IOKit/hid" ] || { echo "Error: no kernel IOKit/hid headers under $H" >&2; exit 1; }
mkdir -p "$OUT/inc-hid"
for set in IOKit libkern mach sys HIDDriverKit; do
  [ -d "$H/$set" ] || { echo "Error: $H/$set missing" >&2; exit 1; }
  cp -R "$H/$set" "$OUT/inc-hid/"
done
# The kernel IOKit headers include a few top-level SDK headers by plain name; the staged set has to carry them or the
# kext compile only fails once it reaches IOHIDDevice.h.
for top in TargetConditionals.h Availability.h AvailabilityMacros.h AvailabilityInternal.h AvailabilityVersions.h AssertMacros.h; do
  if [ ! -e "$OUT/inc-hid/$top" ]; then
    src=$( { ls "$SDK/usr/include/$top" "$H/$top"; } 2>/dev/null | head -1 || true)
    if [ -n "$src" ]; then cp "$src" "$OUT/inc-hid/$top"; fi
  fi
done
[ -e "$OUT/inc-hid/TargetConditionals.h" ] || { echo "Error: no TargetConditionals.h to stage" >&2; exit 1; }
grep -q "^#ifndef _IOKIT_HID_IOHIDDEVICE_H$" "$OUT/inc-hid/IOKit/hid/IOHIDDevice.h" \
  || { echo "Error: staged IOKit/hid/IOHIDDevice.h is not the kernel variant" >&2; exit 1; }
KEYS=$OUT/inc-hid/IOKit/hid/IOHIDPrivateKeys.h
if [ ! -e "$KEYS" ]; then
  printf '%s\n' '/* Staged by tooling/ci/stage-kext-headers.sh: Apple ships IOHIDPrivateKeys.h only inside iOS kernel' \
    '   builds. Nothing in this repository references it; add a declaration only after confirming the symbol in the' \
    '   kernelcache this kext links against. */' \
    '#ifndef _IOKIT_HID_IOHIDPRIVATEKEYS_H' '#define _IOKIT_HID_IOHIDPRIVATEKEYS_H' '#endif' > "$KEYS"
fi
# inc-net-piano is the IOKit/network set PianoNullEthernet, PianoDwc3 and PianoWifiEthernet build against, and inc-gfx is
# IOKit/graphics alone (tooling/k27/build-native-piano-a830.sh says the same); both are plain public kernel headers, so the
# same Kernel.framework copy stages them. storage-abi/include is the IOStorageFamily wrapper and is not staged here.
for pair in inc-net-piano:network inc-gfx:graphics; do
  set=${pair%%:*}; sub=${pair##*:}
  if [ -d "$H/IOKit/$sub" ]; then mkdir -p "$OUT/$set/IOKit"; cp -R "$H/IOKit/$sub" "$OUT/$set/IOKit/"; fi
done

for set in inc-net-piano inc-gfx storage-abi/include; do

  [ -d "$OUT/$set" ] || echo "note: $OUT/$set not staged (it comes from the kernel build tree)"
done
if [ -d "$OUT/inc-net-piano" ] && [ -d "$OUT/inc-gfx" ] && [ -d "$OUT/storage-abi/include" ]; then
  python3 -B "$D/tooling/kernel/build-kernel.py" --hash-kext-headers "$OUT"
fi
echo "staged $OUT/inc-hid from $SDK"