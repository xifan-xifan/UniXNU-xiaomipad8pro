"""merge-trust.py's offsets, module by module.

This test exists because the tool once wrote a header whose first module sat at 4 + 4 * (count + 1) instead of 4 + 4 * count.
The module count was right, the sizes added up, and every CDHash was still in the file - only the offsets were four bytes
late, so anything walking the cache read every module's version and count from the wrong place. It went onto the medium in
`ul76-hold.img` and the tablet never came back from that boot.

  python3 tooling/k27/test-merge-trust.py
"""
import importlib.util, struct, sys, uuid
from pathlib import Path

D = Path(__file__).resolve().parents[2]
checks = failures = 0


def ok(condition, what):
    global checks, failures
    checks += 1
    if not condition:
        failures += 1
        print('FAIL:', what, flush=True)


def load(name, rel):
    spec = importlib.util.spec_from_file_location(name, D / rel)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


mt = load('merge_trust', 'tooling/k27/merge-trust.py')
H = lambda n: bytes.fromhex(('%040x' % (int(n) + 1000)))


def module_bytes(hashes):
    return struct.pack('<I16sI', 2, uuid.uuid5(uuid.NAMESPACE_URL, 'fixture' + ''.join(h.hex() for h in hashes)).bytes, len(hashes)) \
        + b''.join(h + bytes([2, 0, 0, 0]) for h in hashes)


def cache_from(bodies):
    header = 4 + 4 * len(bodies)
    offsets, cursor = [], header
    for body in bodies:
        offsets.append(cursor)
        cursor += len(body)
    return struct.pack(f'<{len(bodies) + 1}I', len(bodies), *offsets) + b''.join(bodies)


def parse(cache):
    count, = struct.unpack_from('<I', cache, 0)
    offsets = struct.unpack_from(f'<{count}I', cache, 4)
    end = list(offsets[1:]) + [len(cache)]
    return count, offsets, [(struct.unpack_from('<I16sI', cache, o), end[i] - o) for i, o in enumerate(offsets)]


base = cache_from([module_bytes([H(1), H(2)]), module_bytes([H(3)]), module_bytes([])])
count, offsets, modules = parse(base)
ok(count == 3, f'the fixture is 3 modules, got {count}')
ok(offsets[0] == 4 + 4 * count, f'the fixture starts its modules at {4 + 4 * count}, got {offsets[0]}')

merged = mt.merge(base, [H(9)])
count, offsets, modules = parse(merged)
ok(count == 4, f'merging a hash this cache does not carry gives 4 modules, got {count}')
ok(offsets[0] == 4 + 4 * count, f'the new module starts at {4 + 4 * count}, got {offsets[0]}')
for index, ((version, ident, n), size) in enumerate(modules):
    ok(version == 2, f'module {index} is version 2, got {version}')
    ok(size == 24 + 24 * n, f'module {index} is {24 + 24 * n} B for {n} hashes, got {size}')
every = set()
for index, ((version, ident, n), size) in enumerate(modules):
    start = offsets[index]
    ok(n == (size - 24) // 24, f'module {index} counts {n} hashes but is {size} B wide')
    for i in range(min(n, (size - 24) // 24)):
        every.add(merged[start + 24 + 24 * i:start + 24 + 24 * i + 20].hex())
ok({h.hex() for h in (H(1), H(2), H(3), H(9))} <= every, f'every input hash and the new one are reachable, got {sorted(every)}')

ok(mt.merge(base, [H(1)]) == base, 'merging a hash the cache already carries changes nothing')
again = mt.merge(merged, [H(9)])
ok(again == merged, 'merging the same hash twice does not add a second module')

big = mt.merge(base, [H(20), H(21), H(22)])
count, offsets, modules = parse(big)
ok(offsets[0] == 4 + 4 * count and all(v == 2 and s == 24 + 24 * n for (v, _, n), s in modules),
   'a merge of several hashes still walks module by module')

print(f'{checks} checks, {failures} failures')
sys.exit(1 if failures else 0)