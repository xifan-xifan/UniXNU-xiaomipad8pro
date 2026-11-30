#!/usr/bin/env python3
"""The SHNGROOT v2 manifest of a root image whose windows carry their VerifiedRoot block tables.

  root-manifest-v2.py OUT_DIR WINDOWS.json --table TABLE=WINDOW_NAME [--table ...] [--image-bytes N]

WINDOWS.json is tooling/native/make-root-manifest.py's layout.json ({image_bytes, windows: [{name, offset, size, sha256,
image}]}); every window named by a --table pair gets an object entry named NAME.vroot (the kernel's NativeUfs reads those
two objects and authenticates every block of its window against them, patches/k27-tree's owner chain). A table is the
window's per-4096-byte-block SHA-256 list, 32 bytes per block and a whole number of 4096-byte blocks, made by
make-vroot-tables.py over the same bytes the partition carries.

Entries keep make-root-manifest.py's order and offsets, so a v2 manifest names exactly the windows a v1 one does; the
objects follow the image, each 1 MiB aligned, and the version and the trailing digest change. Writes OUT_DIR/manifest.bin
(4096 bytes, the partition's first block), OUT_DIR/manifest-v1-compat.bin (what a v1 reader would want: the same digest
over the same window entries with the version left at 1, for the rollback) and OUT_DIR/layout.json with the objects added.
"""
import hashlib, json, os, struct, sys

MIB = 1 << 20
BLOCK = 4096
ENTRY = 128
HEADER = 4096


def entry_bytes(name, offset, size, sha256, block_bytes, flags):
    e = bytearray(ENTRY)
    struct.pack_into('<32sQQII32s40s', e, 0, name.encode(), offset, size, block_bytes, flags,
                     bytes.fromhex(sha256), bytes(40))
    return bytes(e)


def manifest_bytes(version, entries, image_bytes):
    header = bytearray(HEADER)
    header[0:8] = b'SHNGROOT'
    struct.pack_into('<IIQ', header, 8, version, len(entries), image_bytes)
    for i, e in enumerate(entries):
        header[24 + ENTRY * i:24 + ENTRY * i + ENTRY] = e
    header[4064:4096] = hashlib.sha256(bytes(header[:4064])).digest()
    return bytes(header)


def main(argv):
    if len(argv) < 2:
        raise SystemExit(__doc__.strip().splitlines()[2])
    out, spec = argv[0], argv[1]
    tables = {}
    image_bytes = None
    i = 2
    while i < len(argv):
        if argv[i] == '--table':
            path, _, name = argv[i + 1].partition('=')
            tables[name] = path
            i += 2
        elif argv[i] == '--image-bytes':
            image_bytes = int(argv[i + 1])
            i += 2
        else:
            raise SystemExit(f'unknown argument {argv[i]}')
    layout = json.load(open(spec))
    windows = layout['windows']
    image_bytes = image_bytes or layout['image_bytes']
    cursor = (image_bytes + MIB - 1) // MIB * MIB
    objects = []
    entries = [entry_bytes(w['name'], w['offset'], w['size'], w['sha256'], 512, 1) for w in windows]
    for name, path in sorted(tables.items(), key=lambda kv: [w['name'] for w in windows].index(kv[0])):
        if name not in [w['name'] for w in windows]:
            raise SystemExit(f'{name}: no such window in {spec}')
        size = os.path.getsize(path)
        window = next(w for w in windows if w['name'] == name)
        want = ((window['size'] + BLOCK - 1) // BLOCK) * 32
        if size != want or size % BLOCK:
            raise SystemExit(f'{name}: table is {size} bytes, the window needs {want} and a whole number of 4096-byte blocks')
        h = hashlib.sha256()
        with open(path, 'rb') as f:
            for chunk in iter(lambda: f.read(8 * MIB), b''):
                h.update(chunk)
        digest = h.hexdigest()
        objects.append({'name': f'{name}.vroot', 'table': path, 'offset': cursor, 'size': size, 'sha256': digest})
        entries.append(entry_bytes(f'{name}.vroot', cursor, size, digest, BLOCK, 3))
        cursor += (size + MIB - 1) // MIB * MIB
    if len(entries) > 8:
        raise SystemExit('the v2 manifest holds at most 8 entries')
    os.makedirs(out, exist_ok=True)
    v2 = manifest_bytes(2, entries, cursor)
    open(os.path.join(out, 'manifest.bin'), 'wb').write(v2)
    open(os.path.join(out, 'manifest-v1-compat.bin'), 'wb').write(manifest_bytes(1, entries[:len(windows)], image_bytes))
    json.dump({'image_bytes': image_bytes, 'bytes': cursor, 'version': 2, 'windows': windows, 'objects': objects},
              open(os.path.join(out, 'layout-v2.json'), 'w'), indent=2)
    print(f'SHNGROOT v2: {len(windows)} windows and {len(objects)} objects, manifest {hashlib.sha256(v2).hexdigest()[:16]}, '
          f'{cursor} bytes of partition used ({image_bytes} image + {cursor - image_bytes} tables)')
    for o in objects:
        print(f"  {o['name']}: {o['size']} bytes at {o['offset']:#x} sha256 {o['sha256'][:16]}")
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))