#!/usr/bin/env python3
"""Read one file out of an ESP image's payload, the way tooling/k273/build-k273-esp.py reads the base.

    python3 tooling/k273/extract-payload.py out/persistent/ul46-touchwake.img EFI/UniXNU/Payloads/kernel.macho.adt base-ul46.adt

build-k273-esp.py wants --kc and --adt together (one build), and a KC-only test wants the base's own ADT kept: this pulls it out of
the base image so the byte-for-byte file can be handed back, with its SHA-256 printed against the build record. The volume is read
by tooling/persist/common.fat32_read, the same reader the builder uses for its first pass.
"""
import argparse
import hashlib
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'persist'))
import common  # noqa: E402


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('image', type=Path)
    parser.add_argument('path', help='the path inside the volume, e.g. EFI/UniXNU/Payloads/kernel.macho.adt')
    parser.add_argument('out', type=Path)
    a = parser.parse_args()
    read = common.fat32_read(a.image)
    if read['problems']:
        raise SystemExit(f'{a.image}: {", ".join(read["problems"])}')
    want = a.path.replace('\\', '/').lstrip('/')
    if want not in read['files']:
        raise SystemExit(f'{a.image}: no {want} (files: {", ".join(sorted(read["files"])[:12])}...)')
    data = read['files'][want]
    a.out.write_bytes(data)
    print(f'{hashlib.sha256(data).hexdigest()}  {a.out}  {len(data)} bytes  from {want}')


if __name__ == '__main__':
    main()
