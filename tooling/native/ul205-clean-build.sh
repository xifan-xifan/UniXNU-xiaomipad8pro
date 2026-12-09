#!/bin/bash
# ul205: rebuild the native KC from a CLEAN k27 tree (pinned base + the whole patches/k27 series).
# Why: the tree ul202-ul204 were built from was prepared 2026-12-01 and then patched by cherry-picks, and
# tooling/native/k27-patch-presence.py reads 23 of the 72 patches as absent from it, including 0080 (an
# orderly reboot(2) under an armed boot guard sets the restart reason normal) and 0097 (the persistent halt
# trace piano-halt-trace=1 asks for). See
# docs/results-2026-12-09-the-kernel-on-the-tablet-is-not-this-repositorys-patch-series.md.
# K27_BUILD_ROOT selects the standalone recipe (docs/ci.md phase 3), so nothing is reused from that tree.
set -uo pipefail
cd "$HOME/Codex/upstream-tip" || exit 1
export ADRENO_FIRMWARE_KIT=$HOME/Codex/kit-adrenofirmware
export PIANO_GPU_FW=$HOME/Codex/piano-gpu-fw
export DEVELOPER_DIR=$(xcode-select -p)
export LD_CLASSIC=$HOME/bin/ld-classic
export LD_CLASSIC_SHA256=$(shasum -a 256 "$(greadlink -f "$LD_CLASSIC" 2>/dev/null || python3 -c 'import os,sys;print(os.path.realpath(sys.argv[1]))' "$LD_CLASSIC")" | cut -d' ' -f1)
export JOBS=6
export K27_TREE_TOP=${K27_TREE_TOP:-66}
export K27_SERIES_CAP=${K27_SERIES_CAP-}
export PIANO_K27_GPU_TIER_WC=${PIANO_K27_GPU_TIER_WC:-1}
export K27_BUILD_ROOT=${K27_BUILD_ROOT:-$HOME/Codex/kbuild-$(printf %04d "$K27_TREE_TOP")}
CAP_NOTE=${K27_SERIES_CAP:+ capped at $K27_SERIES_CAP}
export K273_KC=$HOME/Codex/upstream-tip/out/inputs/k273/kc/kc273-mac17j.bin
export K27_KC=$HOME/Codex/upstream-tip/out/inputs/k27/kc27.bin
# K27_LINE=k27 builds the 27.0.1 WC kernel that the 27.3 relink measures its segment layout against. The relink refused
# "overlap __TEXT_EXEC / __KLD" twice with $K27_REFERENCE_KERNEL from the old prepared tree, whose patch level is unknown
# and whose __TEXT_EXEC is smaller than a 0089 build, so the plan it produced had no room for the kext region.
LINE=${K27_LINE:-k273}
export K27_REFERENCE_KERNEL=$HOME/Codex/k27work/out/kernel-k27-native.macho
export K27_REFERENCE_KERNEL_SHA256=$(shasum -a 256 "$K27_REFERENCE_KERNEL" | cut -d' ' -f1)
export http_proxy=http://127.0.0.1:1087 https_proxy=http://127.0.0.1:1087 no_proxy=localhost,127.0.0.1
unset K273_TREE K273_KERNEL K27_KERNEL K27_RECIPE_DIR K273_ROOT PIANO_KC_ONLY
say() { echo "[ul205 $(date +%H:%M:%S)] $*"; }
sha() { shasum -a 256 "$1" | cut -d" " -f1; }
[ -d "$HOME/Codex/xnu-src" ] && export K27_SOURCE_REPO=$HOME/Codex/xnu-src
# Baseline patches 0001-0049 come from the pinned upstream commit, fetched over HTTPS. That fetch dies mid-transfer here
# (urlopen SSL UNEXPECTED_EOF_WHILE_READING), and k27-inputs.baseline_patches verifies every file against the pinned
# manifest, so a local copy stays as verified as the network one and costs no retry.
[ -z "${K27_BASELINE_DIR:-}" ] && [ -d "$HOME/Codex/k27-baseline-49" ] && export K27_BASELINE_DIR=$HOME/Codex/k27-baseline-49
# KDK headers: reuse a staged set only when it carries System/Library/KernelSupport, because the set staged here for the
# 27.0.1 line does not, and a kernel compiled against it stops at libkern/amfi ('CoreEntitlements/V2/Kernel.h' not found).
if [ -z "${K27_KDK_HEADERS:-}" ]; then
  for cand in "$K27_BUILD_ROOT/kdk-notb" "$PWD/out/kernel-build/kdk-notb"; do
    if [ -d "$cand/System/Library/KernelSupport" ]; then export K27_KDK_HEADERS=$cand; break; fi
  done
fi
if [ -z "${K27_KDK_HEADERS:-}" ]; then
  KDK=$HOME/Codex/kdk/Kernel_Debug_Kit_27.2_build_26C5035r.dmg
  KDK_SHA=$(head -1 "$HOME/Codex/kdk/SHA256SUM" | cut -d" " -f1)
  [ -f "$KDK" ] || { say "no KDK dmg at $KDK"; exit 1; }
  [ "$(sha "$KDK")" = "$KDK_SHA" ] || { say "KDK dmg digest mismatch"; exit 1; }
  bash tooling/ci/stage-kdk-headers.sh "$KDK" "$KDK_SHA" "$K27_BUILD_ROOT/kdk-notb" || { say "kdk stage failed"; exit 1; }
  export K27_KDK_HEADERS=$K27_BUILD_ROOT/kdk-notb
fi
KDK_DIG=$(python3 -B tooling/kernel/build-kernel.py --hash-tree "$K27_KDK_HEADERS" | grep -Eo "[0-9a-f]{64}" | head -1)
[ -n "$KDK_DIG" ] || { say "no kdk digest"; exit 1; }
export K27_KDK_HEADERS_SHA256=$KDK_DIG
say "kdk headers $K27_KDK_HEADERS $KDK_DIG, xnu source ${K27_SOURCE_REPO:-the pinned git URL}"
say "head $(git log -1 --format=%h) building $LINE native top $K27_TREE_TOP$CAP_NOTE from a clean tree in $K27_BUILD_ROOT"
mkdir -p "$K27_BUILD_ROOT"
python3 -B tooling/kernel/build-kernel.py --line "$LINE" > "$K27_BUILD_ROOT/build-$LINE.log" 2>&1
rc=$?
say "build-kernel exit=$rc (log $K27_BUILD_ROOT/build-kernel.log)"
tail -4 "$K27_BUILD_ROOT/build-$LINE.log"
XNU_DIR=$(find "$K27_BUILD_ROOT" -type d -name xnu -path "*checkout*" 2>/dev/null | head -1)
if [ -z "$XNU_DIR" ]; then
  XNU_DIR=$(find "$K27_BUILD_ROOT" -type d -name xnu 2>/dev/null | head -1)
fi
say "patch presence in $XNU_DIR"
python3 -B tooling/native/k27-patch-presence.py "$XNU_DIR" | tail -10
exit $rc