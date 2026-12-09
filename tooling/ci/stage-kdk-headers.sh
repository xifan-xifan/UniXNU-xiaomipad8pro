#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Extract the KDK header subset from a verified Apple disk image.
set -euo pipefail
[ "$#" = 3 ] || { echo 'usage: stage-kdk-headers.sh DMG SHA256 NEW_HEADER_DIR' >&2; exit 2; }
DMG=$1 PIN=$2 DEST=$3
digest=$(shasum -a 256 "$DMG" | cut -d' ' -f1)
[ "$digest" = "$PIN" ] || { echo 'KDK DMG SHA-256 mismatch' >&2; exit 1; }
[ ! -e "$DEST" ] && [ ! -L "$DEST" ] || { echo "$DEST already exists" >&2; exit 1; }
mkdir -p "$(dirname "$DEST")"
W=$(mktemp -d "$(dirname "$DEST")/.kdk.XXXXXX")
attached=0
cleanup() {
  if [ "$attached" = 1 ]; then hdiutil detach -quiet "$W/mnt" || return; fi
  rm -rf "$W"
}
trap cleanup EXIT
trap 'exit 1' INT TERM
mkdir "$W/mnt" "$W/headers"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$W/mnt" "$DMG"
attached=1
pkgutil --expand-full "$W"/mnt/*.pkg "$W/pkg"
hdiutil detach -quiet "$W/mnt"
attached=0
payload=$(find "$W/pkg" -type d -path '*Payload/Library/Developer/KDKs/*.kdk' -print -quit)
if [ -n "$payload" ]; then
  roots="$payload/System $payload/usr"
else
  # Kernel_Debug_Kit_27.2 (26C5035r) unpacks without the .kdk wrapper: the headers sit in two payloads, KDK.pkg carrying
  # System/Library/KernelSupport (CoreEntitlements/V2/Kernel.h, which libkern's amfi.h includes) and KDK_SDK.pkg carrying
  # Kernel.framework's Headers/platform and PrivateHeaders/platform (TrustCache/API.h and CoreEntitlements/V2/API.h).
  # XNU's own include list names paths in both, so taking one payload gives a tree that compiles until amfi or pmap_cs
  # asks the other one, and a finder that only knows the wrapped layout calls the whole image "no KDK payload".
  roots=$(find "$W/pkg" -type d \( -path '*Payload/System' -o -path '*Payload/usr' \) | LC_ALL=C sort | tr '\n' ' ')
  [ -n "${roots// /}" ] || { echo 'no KDK payload in the verified DMG' >&2; exit 1; }
fi
set -- $roots
have=0
for r in "$@"; do
  [ -d "$r" ] || continue
  rsync -a --include='*/' --include='*.h' --include='*.modulemap' --include='*.plist' --exclude='*' "$r" "$W/headers/"
  have=$((have + 1))
done
[ "$have" -gt 0 ] || { echo 'no System or usr directory to take headers from' >&2; exit 1; }
for need in System/Library/Frameworks/Kernel.framework/Versions/A/PrivateHeaders/platform System/Library/KernelSupport; do
  find "$W/headers/$need" -name '*.h' -print -quit | grep -q . \
    || { echo "$W/headers/$need holds no headers, and the kernel build names that include path" >&2; exit 1; }
done
find "$W/headers" -iname '*Tightbeam*' -prune -exec rm -rf {} +
mv "$W/headers" "$DEST"
