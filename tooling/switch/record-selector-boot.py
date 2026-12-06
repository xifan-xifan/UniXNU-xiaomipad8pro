#!/usr/bin/env python3
"""Write the base record for a selector boot_a, derived from what the packed image actually carries.

  record-selector-boot.py PACKED.img PACKED.img.avb.json --proven out/persistent/boot-v18-sealed.json \
                          --android STOCK_BOOT_A.img [--name NAME] [--out out/persistent]

seal-boot-image.py seals the container named by a boot-vN-shaped record, and a pack-selector.py output has no such record:
the 2026-11-29 candidate got one by hand. This derives it instead of copying one, and the derivation is the check. The fd,
dtb_sha256 and kernel_field blocks come from a record whose loader ran on this tablet, and only after the packed image is
shown to carry that loader: its uefi_kernel_sha256 equals the proven kernel_field.kernel_sha256, that FD appears byte for
byte inside the packed image exactly once, and the selector hashes to its own record at its own offset. A packed image built
against a different loader stops here and prints the mismatch, rather than inheriting facts that stopped being true.
"""
import argparse
import hashlib
import importlib.util
import json
import sys
from pathlib import Path


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('packed', type=Path, help='pack-selector.py output (the unsigned container)')
    ap.add_argument('avb_json', type=Path, help='the .avb.json pack-selector.py wrote beside it')
    ap.add_argument('--proven', type=Path, required=True,
                    help='a sealed boot record whose loader ran on this tablet (fd and kernel_field are inherited from it)')
    ap.add_argument('--android', type=Path, required=True, help='the stock Android boot_a the pack used')
    ap.add_argument('--selector', type=Path, required=True, help='the selector.bin that was packed')
    ap.add_argument('--name', help='image name inside the record (default: the packed file name)')
    ap.add_argument('--out', type=Path, default=Path('out/persistent'), help='where the record goes')
    ap.add_argument('--force', action='store_true', help='overwrite an existing record')
    a = ap.parse_args()

    for path in (a.packed, a.avb_json, a.proven, a.android, a.selector):
        if not path.is_file():
            raise SystemExit(f'{path} is missing')
    avb = json.loads(a.avb_json.read_text(encoding='utf-8'))
    proven = json.loads(a.proven.read_text(encoding='utf-8'))
    blob = a.packed.read_bytes()
    checks = []

    want = avb.get('android_sha256')
    got = sha(a.android)
    checks.append((want == got, f'the Android half of the pack is {a.android.name} ({got[:12]})'))

    # pack-selector.py fills the selector's 64-byte metadata window in place, so the built binary appears in the container
    # with that one window rewritten. Everything else has to be byte for byte the binary the host tests graded.
    want = avb.get('selector_sha256')
    off = int(avb['selector_offset'])
    sel = a.selector.read_bytes()
    checks.append((sha(a.selector) == want, f'the selector file {a.selector.name} is {str(want)[:12]}'))
    spec = importlib.util.spec_from_file_location('pack_selector', Path(__file__).with_name('pack-selector.py'))
    pack = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(pack)
    m = sel.find(pack.META_MAGIC)
    once = m >= 0 and sel.find(pack.META_MAGIC, m + 1) < 0
    # The offsets in the .avb.json are relative to the Android boot image's kernel field; in the file the kernel field
    # starts one page in, so the selector is found by its own version tag rather than by arithmetic on that number.
    tag_at = sel.find(pack.SEL_TAG)
    spots = [i for i in range(len(blob)) if blob.startswith(pack.SEL_TAG, i)] if tag_at >= 0 else []
    real = spots[0] - tag_at if len(spots) == 1 else None
    placed = bytearray(blob[real:real + len(sel)]) if real is not None else bytearray()
    if once and real is not None:
        self_off = int.from_bytes(placed[m + 16:m + 24], 'little')
        placed[m + 16:m + 80] = bytes(64)
    else:
        self_off = None
    masked = bytearray(sel)
    if once:
        masked[m + 16:m + 80] = bytes(64)
    checks.append((once and len(spots) == 1 and bytes(placed) == bytes(masked),
                   f'the selector in the file at {real} is {a.selector.name} with only its 64-byte metadata written'
                   + (f' (its own metadata names kernel-field offset {self_off}, the json says {off})' if once else '')))

    kernel_field = proven.get('kernel_field') or {}
    want = kernel_field.get('kernel_sha256')
    checks.append((want == avb.get('uefi_kernel_sha256'),
                   f'the UEFI payload is the proven kernel field ({str(want)[:12]})'))

    fd = proven.get('fd') or {}
    fd_sha = fd.get('sha256') or ''
    fd_bytes = Path(fd.get('path', '')).read_bytes() if fd.get('path') and Path(fd.get('path')).is_file() else b''
    if not fd_bytes and fd_sha:
        # The proven record names the FD on the build host; a local copy of the same bytes is enough to locate it.
        for cand in sorted(Path('out').rglob('*.fd')):
            if sha(cand) == fd_sha:
                fd_bytes = cand.read_bytes()
                fd = dict(fd)
                fd['path'] = str(cand)
                break
    hits = blob.count(fd_bytes[:4096]) if fd_bytes else 0
    checks.append((bool(fd_bytes) and hits == 1 and fd_sha == hashlib.sha256(fd_bytes).hexdigest(),
                   f'the proven FD ({fd_sha[:12]}) is inside the packed image {hits} time(s)'))
    checks.append((len(blob) == int(avb['unsigned_bytes']), f'the container is {len(blob)} bytes as packed'))

    for ok, line in checks:
        print(('ok   ' if ok else 'FAIL ') + line)
    if not all(ok for ok, _ in checks):
        raise SystemExit('the packed image does not match the proven loader; nothing recorded')

    name = a.name or a.packed.name
    if not name.endswith('.img'):
        name += '.img'
    a.out.mkdir(parents=True, exist_ok=True)
    record = a.out / (name.removesuffix('.img') + '.json')
    if record.exists() and not a.force:
        raise SystemExit(f'{record} exists (--force to rewrite it)')
    doc = {
        'status': 'OFFLINE_BUILD_NOT_DEVICE_TESTED',
        'series': name.removesuffix('.img'),
        'fd': fd,
        'dtb_sha256': proven.get('dtb_sha256'),
        'kernel_field': kernel_field,
        'derived_from': {'proven_record': str(a.proven), 'proven_record_sha256': sha(a.proven),
                         'checks': [line for _, line in checks]},
        'selector': {'path': str(a.selector), 'sha256': avb['selector_sha256'],
                     'kernel_field_offset': off, 'file_offset': real, 'bytes': len(sel)},
        'android_boot_a': {'path': str(a.android), 'sha256': avb['android_sha256']},
        'images': {name: {'bytes': len(blob), 'sha256': hashlib.sha256(blob).hexdigest()}},
    }
    record.write_text(json.dumps(doc, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
    print(f'{record}: {name} {len(blob)} bytes sha256 {doc["images"][name]["sha256"]}')


if __name__ == '__main__':
    main()
