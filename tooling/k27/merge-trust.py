"""Put CDHashes in front of an installed trust cache without dropping anything it already carries.

stage-soft-metal.py rebuilds the plugin module from the bundle directory it is given, so a rebuilt plugin replaces the
previous plugin's hash instead of joining it: the boot between "flash the ESP that carries the new cache" and "push the
new bundle" then runs a plugin nothing trusts, and NativeAdrenoMetal.prev stops being a way back. This tool takes the
cache the installed ESP really carries and adds hashes on top, so the old and the new plugin both load.

  tooling/k27/merge-trust.py --base <installed cache> --out <merged> [--bundle <bundle dir>] [--add <hex cdhash>]...
"""
import argparse, hashlib, importlib.util, struct, uuid
from pathlib import Path

D = Path(__file__).resolve().parents[2]
_spec = importlib.util.spec_from_file_location('stage_soft_metal', D / 'tooling/k27/stage-soft-metal.py')
_stage = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_stage)


def bundle_hashes(directory):
    return [h for f in sorted(Path(directory).rglob('*')) if f.is_file() and (h := _stage.cdhash(f))]


def modules(cache):
    count, = struct.unpack_from('<I', cache, 0)
    starts = struct.unpack_from(f'<{count}I', cache, 4)
    out = []
    for start, end in zip(starts, list(starts[1:]) + [len(cache)]):
        version, ident, n = struct.unpack_from('<I16sI', cache, start)
        out.append((start, end, version, ident.hex(), n,
                    [cache[start + 24 + 24 * i:start + 24 + 24 * i + 20].hex() for i in range(n)]))
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--base', type=Path, required=True, help='the trust cache the installed ESP carries')
    p.add_argument('--out', type=Path, required=True)
    p.add_argument('--bundle', type=Path, help='a bundle directory: every Mach-O in it adds its CDHash')
    p.add_argument('--add', action='append', default=[], metavar='HEX', help='one more CDHash (40 hex digits)')
    a = p.parse_args()
    base = a.base.read_bytes()
    before = modules(base)
    have = {h for module in before for h in module[5]}
    wanted = list(bundle_hashes(a.bundle)) if a.bundle else []
    wanted += [bytes.fromhex(h.strip()) for h in a.add]
    fresh = sorted({h for h in wanted if h.hex() not in have})
    if fresh:
        own = struct.pack('<I16sI', 2, uuid.uuid5(uuid.NAMESPACE_URL, 'unixnu-piano-merged:' + ''.join(h.hex() for h in fresh)).bytes, len(fresh))
        own += b''.join(h + bytes([2, 0, 0, 0]) for h in fresh)
        bodies = [base[s:e] for s, e, *_ in before]
        offsets, cursor = [], 4 + 4 * (len(bodies) + 2) + len(own)
        for body in bodies:
            offsets.append(cursor)
            cursor += len(body)
        merged = struct.pack(f'<{len(bodies) + 2}I', len(bodies) + 1, 4 + 4 * (len(bodies) + 2), *offsets) + own + b''.join(bodies)
    else:
        merged = base
    a.out.write_bytes(merged)
    after = modules(merged)
    every = {h for module in after for h in module[5]}
    print(f'{a.out}: {len(before)} -> {len(after)} modules, {len(every)} hashes, '
          f'{len(merged)} B, sha256 {hashlib.sha256(merged).hexdigest()}')
    for h in wanted:
        print(' ', h.hex(), 'present' if h.hex() in every else 'MISSING')
    if not before or before[0][2] != 2 or any(module[2] != 2 for module in before):
        print('note: a module this tool does not read is versioned other than 2')


if __name__ == '__main__':
    main()
