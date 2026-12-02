#!/bin/bash
# Update the Metal plugin on the installed line without a new Data seed (docs/data-store.md, chosen path (a)):
# rebuild the bundle, put its CDHashes in front of the installed trust cache, and build an ESP whose only change is
# that trust cache. The bundle itself goes onto the running tablet with tooling/native/metal-bundle-swap.ps1, which
# keeps NativeAdrenoMetal.bundle.prev as the way back; the cache holds both plugins, so the ESP boots either bundle.
#
#   tooling/k273/recipes/metal-bundle-update.sh [base-record.json] [name]
#   environment: PIANO_SKIP_BUILD=1 to build nothing but the stage and the ESP, PIANO_BASE_TRUST for the installed cache,
#                PIANO_UNIT_PROFILE / PIANO_K27_TREE as in recipes/esp-k273.sh
set -euo pipefail
cd /Users/zhangqi/Codex/upstream-tip
export PATH=/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin:/Users/zhangqi/bin:/opt/homebrew/opt/llvm/bin:/Users/zhangqi/Codex/mtools/install/bin
export PIANO_K27_TREE=${PIANO_K27_TREE:-/Users/zhangqi/Codex/k27-tree}
export PIANO_UNIT_PROFILE=${PIANO_UNIT_PROFILE:-/Users/zhangqi/Codex/piano-unit/piano-7ccdd855-shim.json}
export PIANO_DATA_STORE_RELAYOUT=1
export PIANO_BOOT_FD_RAM_WINDOW=1
BASE=${1:-out/persistent/ul69-raw.json}
NAME=${2:-ul71-metal}
STAGE=out/turnip-a830/update
BASE_TRUST=${PIANO_BASE_TRUST:-out/installed/kernel.macho.trustcache}
BUNDLE=out/turnip-a830/NativeAdrenoMetal.bundle
# The seed on the medium is the one the store is bound to; stage-soft-metal wants a seed to stage into, and this build
# installs none of it (the ESP keeps the base seed, the bundle is a file update on the live Data volume).
if [ "${PIANO_SKIP_BUILD:-0}" != 1 ]; then bash tooling/metal/build-turnip-a830.sh > "out/build-${NAME}-frontend.log" 2>&1; fi
python3 tooling/k27/stage-soft-metal.py --seed out/installed/scratch-data.img --trust "$BASE_TRUST" --out "$STAGE" "$BUNDLE" | tail -2
STORE_PART=$(python3 -c "import json,os;print(json.load(open(os.environ['PIANO_UNIT_PROFILE']))['boot_esp']['store_partition'])")
STORE_LBA=$(python3 -c "import json,os;print(json.load(open(os.environ['PIANO_UNIT_PROFILE']))['boot_esp']['store_first_lba'])")
EXPECT_SEED=$(python3 -c "import json;print(json.load(open('$BASE'))['data_store']['seed'][:16])")
test "$STORE_PART" = "$(python3 -c "import json;print(json.load(open('$BASE'))['store']['partition'])")"
test "$STORE_LBA" = "$(python3 -c "import json;print(json.load(open('$BASE'))['store']['first_lba'])")"
python3 tooling/k273/build-k273-esp.py --base "$BASE" --entry macos --name "$NAME" --out out/persistent \
  --trust "$STAGE/kernel.macho.trustcache" --root-part linux_rootfs \
  --expect-seed "$EXPECT_SEED" --expect-store-part "$STORE_PART" --expect-store-lba "$STORE_LBA" 2>&1 | tail -6
python3 - "$NAME" "$STAGE" "$BUNDLE" <<'PY'
import json, subprocess, sys
name, stage, bundle = sys.argv[1:4]
rec = json.load(open(f'out/persistent/{name}.json'))
trust = rec['inputs']['trust']['sha256']
built = subprocess.run(['shasum', '-a', '256', f'{stage}/kernel.macho.trustcache'], capture_output=True, text=True).stdout.split()[0]
assert trust == built, (trust, built)
for part in ('NativeAdrenoMetal', 'libvulkan_freedreno.dylib'):
    out = subprocess.run(['codesign', '-dvvv', f'{bundle}/Contents/MacOS/{part}'], capture_output=True, text=True).stderr
    line = [l for l in out.splitlines() if l.startswith('CDHash=')]
    print(part, line[0][7:] if line else 'none')
base = rec['base_esp']
same = all((rec['inputs'].get(k) or {}).get('sha256') == b for k, b in
           ((k, (json.load(open(f'out/persistent/{base["record"]}'.replace('.json', '.json')))['inputs'][k]['sha256']))
            for k in ('kc', 'adt', 'seed') if k in rec['inputs']))
print(f"{name} {rec['sha256'][:16]} trust {trust[:16]} base {base['image']} {base['sha256'][:16]} "
      f"kc/adt/seed unchanged: {same} default {rec['default']}")
PY
shasum -a 256 "out/persistent/${NAME}.img"
echo METAL-BUNDLE-UPDATE-BUILT
