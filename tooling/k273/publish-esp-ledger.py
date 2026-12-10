#!/usr/bin/env python3
"""Publish out/persistent/installed.json from the build record of the ESP that is actually on the tablet.

The maintenance session publishes the ledger itself after it reads an ESP back (maint-session.py's record_verified_esp), so a round
that writes the ESP through fastboot instead leaves the ledger naming the ESP two rounds back. The next maintenance `check` then
stops the session, as it did at 02:14 on 2026-12-11 with the ledger on ul220-directreopen.img and ul222-quietconsole.img on the
panel. This tool says what is installed, from the record that built it, and it recomputes the image's SHA-256 rather than trusting
the record's own word.

    tooling/k273/publish-esp-ledger.py out/persistent/ul222-quietconsole.json
    tooling/k273/publish-esp-ledger.py <record>.json --by "esp-write-round -ViaFastboot" --out out/persistent/installed.json
"""
import argparse
import hashlib
import json
import pathlib
import sys
import time


def sha256(path, chunk=1 << 22):
    h = hashlib.sha256()
    with path.open('rb') as handle:
        while True:
            block = handle.read(chunk)
            if not block:
                break
            h.update(block)
    return h.hexdigest()


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('record', help='the ESP build record (out/persistent/<name>.json)')
    ap.add_argument('--out', default=None, help='the ledger to publish (default: installed.json beside the record)')
    ap.add_argument('--by', default='publish-esp-ledger.py', help='who wrote it, recorded verbatim')
    ap.add_argument('--image', default=None, help='the image to hash (default: the record\'s own, beside the record)')
    ap.add_argument('--check-only', action='store_true', help='say what would be published and write nothing')
    a = ap.parse_args(argv)

    record_path = pathlib.Path(a.record)
    record = json.loads(record_path.read_bytes())   # bytes, so a host whose locale is not UTF-8 still reads the record
    missing = [k for k in ('image', 'sha256', 'seed') if not record.get(k)]
    if missing:
        print(f'refuse: {record_path.name} has no {", ".join(missing)}', file=sys.stderr)
        return 1
    image = pathlib.Path(a.image) if a.image else record_path.parent / record['image']
    if not image.is_file():
        print(f'refuse: the image {image.name} is not on disk to hash', file=sys.stderr)
        return 1
    digest = sha256(image)
    if digest != record['sha256']:
        print(f'refuse: {image.name} is {digest[:16]}, the record says {record["sha256"][:16]}', file=sys.stderr)
        return 1
    out = pathlib.Path(a.out) if a.out else record_path.parent / 'installed.json'
    entry = {'image': record['image'], 'sha256': record['sha256'], 'seed': record['seed'], 'inputs': record.get('inputs'),
             'written': time.strftime('%Y-%m-%d %H:%M:%S'), 'by': a.by}
    was = None
    if out.is_file():
        try:
            was = json.loads(out.read_bytes()).get('image')
        except (OSError, ValueError):
            was = 'unreadable'
    if a.check_only:
        print(f'would publish {out.name}: {was} -> {entry["image"]} ({entry["sha256"][:16]})')
        return 0
    tmp = out.with_name(out.name + f'.{out.stat().st_ino if out.exists() else 0}.new')
    tmp.write_bytes((json.dumps(entry, indent=2) + '\n').encode('utf-8'))
    tmp.replace(out)
    print(f'published {out.name}: {was} -> {entry["image"]} ({entry["sha256"][:16]}, by {entry["by"]})')
    return 0


if __name__ == '__main__':
    sys.exit(main())