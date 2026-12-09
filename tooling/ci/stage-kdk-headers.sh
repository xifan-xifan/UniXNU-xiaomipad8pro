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
  roots=("$payload/System" "$payload/usr")
else
  # Kernel_Debug_Kit_27.2 (26C5035r) unpacks without the .kdk wrapper: KDK.pkg/Payload already is the header root, and
  # System/Library/KernelSupport there carries CoreEntitlements/V2/Kernel.h, which the kernel's own amfi.h includes. A
  # finder that only knows the wrapped layout calls a good image "no KDK payload in the verified DMG", and a header set
  # staged from an older image compiles until libkern/amfi hits that include.
  payload=$(find "$W/pkg" -type d -path '*Payload/System/Library/KernelSupport' -print -quit)
  [ -n "$payload" ] && payload=${payload%/System/Library/KernelSupport}
  [ -n "$payload" ] || { echo 'no KDK payload in the verified DMG' >&2; exit 1; }
  roots=("$payload/System")
  [ -d "$payload/usr" ] && roots+=("$payload/usr")
fi
[ -d "${roots[0]}" ] || { echo "$payload: no System directory to take headers from" >&2; exit 1; }
rsync -a --include='*/' --include='*.h' --include='*.modulemap' --include='*.plist' --exclude='*' \
  "${roots[@]}" "$W/headers/"
find "$W/headers" -iname '*Tightbeam*' -prune -exec rm -rf {} +
mv "$W/headers" "$DEST"
