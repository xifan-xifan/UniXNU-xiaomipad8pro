#!/usr/bin/env python3
"""tooling/native/make-root-manifest.py, root-manifest-v2.py and make-vroot-tables.py, checked against what
package/NativeUfs/RootLayout.h accepts.

  test-root-manifest.py

The kernel splits the manifest entries on two fields (block size 512 with flags 1 is a window it publishes; 4096 with
flags 3 is an object it reads itself, version 2 only), reads the entry array only up to the header hash, and indexes the
objects after the windows. RootLayout.h takes version 1 with 1 to 4 entries and version 2 with 1 to 8. The v1 writer lays
out the windows and writes layout.json; root-manifest-v2.py turns that same layout.json into the version 2 manifest whose
windows carry their VerifiedRoot block tables, plus the version 1 compat manifest a rollback writes back. This makes the
same bytes with the real table maker and reads them back with those rules. No device is touched."""
import hashlib, json, os, struct, subprocess, sys, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
V1 = ROOT / 'tooling/native/make-root-manifest.py'
V2 = ROOT / 'tooling/native/root-manifest-v2.py'
TABLE = ROOT / 'tooling/native/make-vroot-tables.py'
MIB = 1 << 20
BLOCK = 4096
failures = []


def check(ok, what):
    print(('  ok   ' if ok else '  FAIL ') + what, flush=True)
    if not ok:
        failures.append(what)


def write(path, size, seed):
    with open(path, 'wb') as f:
        f.truncate(size)
        f.seek(0)
        f.write(bytes([seed]) * BLOCK)


def entries_of(manifest):
    raw = Path(manifest).read_bytes()
    version, count, image_bytes = struct.unpack_from('<IIQ', raw, 8)
    out = []
    for i in range(count):
        at = 24 + 128 * i
        name = raw[at:at + 31].split(b'\0')[0].decode()
        offset, size, block, flags = struct.unpack_from('<QQII', raw, at + 32)
        out.append({'name': name, 'offset': offset, 'size': size, 'block_size': block, 'flags': flags,
                    'sha256': raw[at + 56:at + 88].hex()})
    digest_ok = hashlib.sha256(raw[:4064]).hexdigest() == raw[4064:4096].hex()
    return version, count, image_bytes, out, digest_ok


def tool(work, script, args):
    done = subprocess.run([sys.executable, str(script)] + args, capture_output=True, text=True, cwd=str(work))
    return done.returncode, (done.stdout + done.stderr).strip()


def vroot_table(image, out):
    return tool(work, TABLE, [str(image), str(out)])


work = Path(tempfile.mkdtemp(prefix='root-manifest-test-'))
os_ = work / 'os.img'
sysos = work / 'systemos.img'
sys2 = work / 'systemos-round.img'
write(os_, 3 * MIB, 1)
write(sysos, 2 * MIB + BLOCK, 2)      # its own table is not a whole number of 4096-byte blocks
write(sys2, 2 * MIB + MIB // 2, 3)    # 640 blocks, so its table is 5 whole blocks

print('== the version 1 writer lays out the windows')
rc, err = tool(work, V1, ['manifest', f'OS={os_}', f'SystemOS={sysos}'])
check(rc == 0, f'v1 build: {err.splitlines()[-1] if err else "ok"}')
out = work / 'manifest'
layout = json.loads((out / 'layout.json').read_text())
version, count, image_bytes, entries, digest_ok = entries_of(out / 'manifest.bin')
check(version == 1 and count == 2, f'version {version} with {count} entries')
check([e['name'] for e in entries] == ['OS', 'SystemOS'], 'the names, in order')
check(entries[0]['offset'] == MIB and entries[1]['offset'] == 4 * MIB, 'the windows are 1 MiB aligned and stacked')
check(image_bytes == 7 * MIB and layout['image_bytes'] == image_bytes, 'the image size rounds up to a whole MiB')
check(all(e['block_size'] == 512 and e['flags'] == 1 for e in entries), '512-byte blocks, flags 1')
check(all(e['sha256'] == hashlib.sha256(Path(f['image']).read_bytes()).hexdigest()
          for e, f in zip(entries, layout['windows'])), 'each entry hashes to its own bytes')
check(digest_ok, 'the header hash covers the first 4064 bytes')
check('objects' not in layout, 'a version 1 layout carries no objects')

print('== the VerifiedRoot table of a window is 32 bytes per 4096-byte block')
rc, err = vroot_table(os_, work / 'OS.vroot')
check(rc == 0, f'make-vroot-tables over the 3 MiB window: {err.splitlines()[-1] if err else "ok"}')
table = (work / 'OS.vroot').read_bytes()
check(len(table) == (3 * MIB // BLOCK) * 32, f'the table holds one digest per block ({len(table)} bytes)')
check(table[:32] == hashlib.sha256(bytes([1]) * BLOCK).digest(), 'the first block digests on its own bytes')

print('== the same windows join a version 2 manifest with their tables')
rc, err = tool(work, V1, ['v2base', f'OS={os_}', f'SystemOS={sys2}'])
check(rc == 0, f'the v1 base of the v2 manifest: {err.splitlines()[-1] if err else "ok"}')
base = work / 'v2base'
rc, err = vroot_table(sys2, work / 'SystemOS.vroot')
check(rc == 0 and (work / 'SystemOS.vroot').stat().st_size % BLOCK == 0, 'the second window has a whole-block table')
rc, err = tool(work, V2, ['manifest-v2', str(base / 'layout.json'),
                          '--table', f'{work / "OS.vroot"}=OS', '--table', f'{work / "SystemOS.vroot"}=SystemOS'])
check(rc == 0, f'v2 build: {err.splitlines()[-1] if err else "ok"}')
out2 = work / 'manifest-v2'
version, count, image_bytes, entries, digest_ok = entries_of(out2 / 'manifest.bin')
windows, objects = entries[:2], entries[2:]
check(version == 2 and count == 4, f'version {version} with {count} entries')
check([e['name'] for e in entries] == ['OS', 'SystemOS', 'OS.vroot', 'SystemOS.vroot'],
      'the windows come first: findRootLayout indexes objects after them')
check([e['offset'] for e in windows] == [MIB, 4 * MIB], 'the v2 manifest keeps the v1 window offsets')
check([e['sha256'] for e in windows] == [e['sha256'] for e in
       json.loads((base / 'layout.json').read_text())['windows']], 'and the v1 window digests')
check(all(e['block_size'] == 4096 and e['flags'] == 3 for e in objects), '4096-byte blocks, flags 3')
check(all(o['offset'] >= 7 * MIB and o['offset'] % MIB == 0 for o in objects), 'the objects follow the image, 1 MiB aligned')
check(objects[1]['offset'] >= objects[0]['offset'] + objects[0]['size'], 'the objects do not overlap')
check(image_bytes >= objects[-1]['offset'] + objects[-1]['size'], 'the declared size covers the last object')
check(digest_ok, 'the version 2 header hash covers the first 4064 bytes')

print('== the rollback manifest is the same windows under version 1')
compat = out2 / 'manifest-v1-compat.bin'
cv, cc, cimage, centries, cdigest = entries_of(compat)
check(cv == 1 and cc == 2, f'compat is version {cv} with {cc} entries')
check([e['name'] for e in centries] == ['OS', 'SystemOS'], 'compat holds the windows only')
check(cimage == 7 * MIB, 'compat declares the image without the tables')
check(cdigest, 'compat carries its own header hash')
layout2 = json.loads((out2 / 'layout-v2.json').read_text())
check(all(o['sha256'] == hashlib.sha256(Path(o['table']).read_bytes()).hexdigest() for o in layout2['objects']),
      'each object hashes to the table file it names')
check([o['name'] for o in layout2['objects']] == ['OS.vroot', 'SystemOS.vroot'], 'layout-v2.json splits the objects out')
check(layout2['version'] == 2 and layout2['image_bytes'] == 7 * MIB and layout2['bytes'] >= image_bytes,
      'layout-v2.json separates the image from the bytes the partition holds')

print('== refusals')
for label, args in [
        ('a table for a window the manifest does not have',
         ['manifest-v2-x', str(base / 'layout.json'), '--table', f'{work / "OS.vroot"}=Nope']),
        ('a table whose length disagrees with the window',
         ['manifest-v2-y', str(base / 'layout.json'), '--table', f'{work / "OS.vroot"}=SystemOS'])]:
    rc, err = tool(work, V2, args)
    check(rc != 0 and err, f'{label}: {err.splitlines()[-1] if err else "no message"}')
rc, err = tool(work, V1, ['dup', f'OS={os_}', f'OS={sys2}'])
check(rc != 0 and err, f'two windows cannot share a name: {err.splitlines()[-1] if err else "no message"}')
rc, err = tool(work, V1, ['missing', f'OS={work / "nope.img"}'])
check(rc != 0 and err, f'a missing image: {err.splitlines()[-1] if err else "no message"}')
nine = {'image_bytes': 7 * MIB, 'windows': [{'name': f'W{i}', 'offset': MIB * (i + 1), 'size': MIB,
                                             'sha256': '00' * 32} for i in range(7)]}
nine_dir = work / 'nine'
nine_dir.mkdir()
(nine_dir / 'layout.json').write_text(json.dumps(nine))
zero8 = work / 'eight.img'
write(zero8, 8192, 0)
rc, err = tool(work, V2, ['nine-out', str(nine_dir / 'layout.json'), '--table', f'{zero8}=W0', '--table', f'{zero8}=W1'])
check(rc != 0 and '8 entries' in err, f'nine entries: {err.splitlines()[-1] if err else "no message"}')

print('\n' + ('root manifest: all checks passed' if not failures else 'root manifest FAILURES: ' + '; '.join(failures)))
sys.exit(1 if failures else 0)