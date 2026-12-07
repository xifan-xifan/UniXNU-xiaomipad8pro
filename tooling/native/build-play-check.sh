#!/bin/bash
# Host build/self-test only. No target access; no private entitlement.
#   bash tooling/native/build-play-check.sh [OUT]
set -euo pipefail
D=$(cd "$(dirname "$0")/../.." && pwd)
O=${1:-$D/out/native-tools/piano-play-check}
mkdir -p "$(dirname "$O")"
xcrun clang -fobjc-arc -std=c11 -arch arm64 -mmacosx-version-min=15.0 -O2 -Wall -Wextra -Werror \
  -Wno-deprecated-declarations "$D/tooling/native/piano-play-check/piano-play-check.m" \
  -framework Foundation -framework AppKit -framework AVFoundation -framework CoreMedia -framework CoreVideo \
  -o "$O"
codesign -f -s - "$O"
"$O" 2>&1 | head -1 || true
printf 'Built %s\n' "$O"
