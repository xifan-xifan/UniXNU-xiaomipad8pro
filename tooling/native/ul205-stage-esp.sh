#!/bin/bash
# ul205-cleankc: the first image whose kernel is built from a CLEAN tree (pinned XNU + the whole patches/k27 series).
# The base is ul204-haltwatch, the set actually installed, so ul205 differs from it by the kernel and nothing else; the
# the store partition, first LBA and Data seed are re-checked against the base record before the builder runs.
# Why this image exists: docs/results-2026-12-09-the-kernel-on-the-tablet-is-not-this-repositorys-patch-series.md - the
# tree ul202-ul204 were built from carries 48 of the 72 k27 patches, among them neither 0080 (an orderly reboot(2) under
# an armed boot guard sets the restart reason normal) nor 0097 (the persistent halt trace piano-halt-trace=1 asks for).
set -uo pipefail
cd "$HOME/Codex/upstream-tip" || exit 1
export PATH=/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin:/Users/zhangqi/bin:/opt/homebrew/opt/llvm/bin:/Users/zhangqi/Codex/mtools/install/bin
export PIANO_UNIT_PROFILE=${PIANO_UNIT_PROFILE:-/Users/zhangqi/Codex/piano-unit/piano-7ccdd855-shim.json}
BASE=out/persistent/ul204-haltwatch.json
NAME=${1:-ul205-cleankc}
KC=out/k27/kc-k27-native.bin
say() { echo "[ul205-stage $(date +%H:%M:%S)] $*"; }
[ -f "$KC" ] || { say "no $KC"; exit 1; }
say "head $(git log -1 --format=%h) kc $(shasum -a 256 "$KC" | cut -c1-16) base $BASE"
eval "$(python3 - "$BASE" "$PIANO_UNIT_PROFILE" <<'PY'
import json, sys
base = json.load(open(sys.argv[1])); prof = json.load(open(sys.argv[2]))
print('STORE_PART=%s' % prof['boot_esp']['store_partition'])
print('STORE_LBA=%s' % prof['boot_esp']['store_first_lba'])
print('EXPECT_SEED=%s' % base['data_store']['seed'][:16])
print('BASEIMG=%s' % base['image'])
print('ADTBASE=%s' % base['inputs']['adt']['sha256'][:16])
print('BASE_STORE_PART=%s' % base['store']['partition'])
print('BASE_STORE_LBA=%s' % base['store']['first_lba'])
PY
)"
BASEIMG="$(dirname "$BASE")/$BASEIMG"
test -f "$BASEIMG" || { say "no base image $BASEIMG"; exit 1; }
test "$STORE_PART" = "$BASE_STORE_PART" || { say 'store partition differs'; exit 1; }
test "$STORE_LBA" = "$BASE_STORE_LBA" || { say 'store lba differs'; exit 1; }
python3 tooling/k273/extract-payload.py "$BASEIMG" EFI/UniXNU/Payloads/kernel.macho.adt "out/persistent/$NAME-base.adt" || { say 'no base ADT'; exit 1; }
ADT="out/persistent/$NAME-base.adt"
FW=()
[ -d out/firmware ] && FW=(--firmware-dir out/firmware)
rm -f out/persistent/$NAME.img out/persistent/$NAME.json
python3 tooling/k273/build-k273-esp.py --base "$BASE" --entry macos --name "$NAME" --out out/persistent \
  --kc "$KC" --adt "$ADT" --root-part linux_rootfs --arg native-gop-direct-compression=2 --arg piano-wifi-haltwatch=1 --arg piano-halt-trace=1 --arg piano-restart-failover=120 "${FW[@]}" \
  --expect-seed "$EXPECT_SEED" --expect-store-part "$STORE_PART" --expect-store-lba "$STORE_LBA" 2>&1 | tail -8
[ -f "out/persistent/$NAME.img" ] || { say "no ESP built"; exit 1; }
shasum -a 256 out/persistent/$NAME.img | cut -c1-72
python3 - "$NAME" "$ADTBASE" <<'PY'
import json, sys
name, want = sys.argv[1:3]
d = json.load(open('out/persistent/%s.json' % name))
i = d['inputs']
print('STAGE: kc', i['kc']['sha256'][:16], 'adt', i['adt']['sha256'][:16], '(base ADT was', want + ')', 'trust', i['trust']['sha256'][:16])
print('STAGE: arg_edits', json.dumps(d['arg_edits'])[:240])
print('STAGE: split', json.dumps(d.get('boot_args_split'))[:160])
PY
echo UL205-STAGE-DONE