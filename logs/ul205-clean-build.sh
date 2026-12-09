#!/bin/bash
# ul205: rebuild the native KC from a CLEAN k27 tree (pinned base + the whole patches/k27 series).
# Why: the tree the ul202-ul204 kernels were built from (out/k273/k27-tree, prepared 2026-12-01 and
# patched by cherry-picks) is missing 23 of the 72 patches in patches/k27, including 0080 (an orderly
# reboot(2) under an armed boot guard sets the restart reason normal), 0097 (the persistent halt trace
# that piano-halt-trace=1 asks for) and 0098-0101. No kernel-side claim made from the tablet since then
# corresponds to this repository. K27_BUILD_ROOT selects the standalone recipe (docs/ci.md phase 3), so
# nothing is reused from the stale tree.
set -uo pipefail
cd "$HOME/Codex/upstream-tip" || exit 1
export ADRENO_FIRMWARE_KIT=$HOME/Codex/kit-adrenofirmware
export PIANO_GPU_FW=$HOME/Codex/piano-gpu-fw
export PIANO_KC_ONLY=1 K273_ROOT=k27
export DEVELOPER_DIR=$(xcode-select -p)
export LD_CLASSIC=$HOME/bin/ld-classic
export JOBS=6
export K27_BUILD_ROOT=$HOME/Codex/kbuild-0141
unset K27_BUILD_ROOT_UNUSED K27_RECIPE_DIR K273_KERNEL K27_KERNEL K273_TREE K27_TREE_TOP
say() { echo "[ul205 $(date +%H:%M:%S)] $*"; }
say "head $(git log -1 --format=%h) building the KC from a clean tree under $K27_BUILD_ROOT"
mkdir -p "$K27_BUILD_ROOT"
bash tooling/k273/build-k273-image.sh
rc=$?
say "build exit=$rc"
grep -E "unresolved symbol|FAIL|error:" out/k27/kc-k27-native.log 2>/dev/null | head -5
shasum -a 256 out/k27/kc-k27-native.bin 2>/dev/null
exit $rc
