#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Report how piano's ESP boot manifest stands against the OpenArmBoot v1.0 specification.

The manifest our ESP builder writes is the one the loader reads: /EFI/UniXNU/unixnu.toml on the ESP
(tooling/k273/build-k273-esp.py), and the same text lands in the build record under `unixnu_toml`. OpenArmBoot
Spec 01 (the pinned pin "openarmboot", docs/upstream-openarmboot-2026-12-07.md) keeps recognizing that legacy path,
adds a standard path /EFI/OpenArmBoot/armboot.toml, and asks for keys and an action vocabulary we do not write yet.

  spec-check.py RECORD.json|manifest.toml      the record's manifest (or a manifest file), checked offline
  spec-check.py ... --upstream DIR             also run upstream's own validator (the checkout, or its parent)
  spec-check.py ... --json                     one machine-readable object on stdout

Three verdicts per line: PASS (we satisfy it), FAIL (an upstream-conforming reader would refuse us: a real
interop gap), GAP (a v1.0 key or path we have not adopted: recorded, decided separately, not an error). Exit 0 with
no FAIL, 1 with a FAIL, 2 when the input cannot be read or parsed.
"""
import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:                                    # pragma: no cover - python < 3.11
    print('python 3.11 or newer (tomllib) is required', file=sys.stderr)
    raise SystemExit(2)

D = Path(__file__).resolve().parents[2]
PAYLOAD_TYPES = ('xnu', 'linux', 'efi', 'windows')
ENTRY_TYPES = PAYLOAD_TYPES + ('action',)
ACTIONS = ('android', 'tools', 'shutdown', 'reset', 'fastboot')
BOOT_OURS = ('timeout', 'default')
BOOT_V1 = ('picker_mode', 'guard_timeout_sec', 'guard_max_fails', 'low_battery_mv')
# Spec 01 4.3 per entry: only the keys that mean something for that entry's type. enabled defaults to true and a
# label is only asked of a windows entry, so neither is reported.
V1_BY_TYPE = {'xnu': ('role', 'persistent', 'guard', 'health_milestone', 'rollback_id'),
              'linux': ('role', 'persistent', 'guard'),
              'efi': ('role', 'persistent', 'guard'),
              'windows': ('role', 'persistent'),
              'action': ()}


def manifest_of(path: Path):
    """The manifest text: a build record's unixnu_toml, or the file itself."""
    if path.suffix.lower() != '.json':
        return path.read_text(encoding='utf-8'), path.name
    record = json.loads(path.read_text(encoding='utf-8'))
    text = record.get('unixnu_toml')
    if not isinstance(text, str):
        raise SystemExit(f'{path}: no unixnu_toml string in this build record')
    return text, f'{path.name}: unixnu_toml'


def upstream_checkout(hint: str):
    """The pinned checkout: the directory itself, or the pin under the research root."""
    given = Path(hint) if hint else Path(os.environ.get('UNIXNU_RESEARCH', D / 'unixnu-research'))
    for cand in (given, given / 'openarmboot'):
        if (cand / 'tools' / 'armboot_validate.py').is_file():
            return cand
    return None


def check(text: str, where: str):
    rows = []

    def add(kind, key, note):
        rows.append((kind, key, note))

    try:
        data = tomllib.loads(text)
    except tomllib.TOMLDecodeError as exc:
        return [('FAIL', 'manifest', f'{where}: does not parse: {exc}')]

    add('PASS' if data.get('version') == 1 else 'FAIL', 'version = 1', f'got {data.get("version")!r}')
    boot = data.get('boot') or {}
    for key in BOOT_OURS:
        add('PASS' if key in boot else 'FAIL', f'[boot] {key}',
            'the loader acts on it' if key in boot else 'missing')
    missing_boot = [key for key in BOOT_V1 if key not in boot]
    if missing_boot:
        add('GAP', '[boot] ' + ', '.join(missing_boot), 'spec 01 4.1: picker mode and the guard policy live in the build record today')
    add('GAP' if 'device' not in data else 'PASS', '[device] model/arch/platform',
        'spec 01 4.1' if 'device' not in data else json.dumps(data['device'], ensure_ascii=False)[:90])
    control = data.get('control')
    if control:
        add('PASS', '[control]', json.dumps(control, ensure_ascii=False)[:90])
    else:
        add('GAP', '[control] backend / ppid / flag_offset / guard_offset',
            'spec 01 4.2 names the control cell in the manifest (sdam-v2, PPID 0x071, flag 0x49, guard 0x4A)')

    entries = data.get('entry') or []
    if not entries:
        add('FAIL', '[[entry]]', 'the manifest has no entries')
    ids = [str(entry.get('id', '?')) for entry in entries]
    if len(ids) != len(set(ids)):
        add('FAIL', '[[entry]] id', f'duplicate ids: {ids}')

    foreign_actions = {}
    v1_missing = {}
    for entry in entries:
        name = str(entry.get('id', '?'))
        for key in ('id', 'title', 'type'):
            if key not in entry:
                add('FAIL', f'entry {name}', f'{key} is missing')
        etype = entry.get('type')
        if etype not in ENTRY_TYPES:
            add('FAIL', f'entry {name}', f'type {etype!r} is not one of {sorted(ENTRY_TYPES)}')
            continue
        if etype == 'action':
            action = str(entry.get('action', ''))
            if action not in ACTIONS or 'path' in entry:
                foreign_actions.setdefault(action, []).append(name)
            else:
                add('PASS', f'entry {name} action', repr(action))
        elif not entry.get('path'):
            add('FAIL', f'entry {name}', f'type {etype} needs a path')
        else:
            add('PASS', f'entry {name} path', str(entry['path']))
        for key in ('path', 'initrd', 'adt', 'trustcache', 'dtb'):
            value = entry.get(key)
            if isinstance(value, str) and '..' in value:
                add('FAIL', f'entry {name}', f'{key} walks out of the ESP: {value}')
        for key in V1_BY_TYPE[etype]:
            if key not in entry:
                v1_missing.setdefault(key, []).append(name)

    for action, names in sorted(foreign_actions.items()):
        add('FAIL', f'action {action!r}',
            f'{", ".join(names)}: spec 02 3.2 models a persistent default as a writer request '
            f'(default-android = 4, default-macos = 5), not as an entry action; the five actions a manifest may name are '
            f'{", ".join(ACTIONS)}')
    for key, names in sorted(v1_missing.items()):
        add('GAP', f'[[entry]] {key}', f'{len(names)} entries ({", ".join(names[:6])}{" ..." if len(names) > 6 else ""}): spec 01 4.3')
    add('GAP', 'ESP path', 'written at the legacy /EFI/UniXNU/unixnu.toml, which spec 01 3.3 still reads; the v1.0 standard path is /EFI/OpenArmBoot/armboot.toml')
    return rows


def upstream_validate(text: str, root):
    if root is None:
        return 'not checked (no pinned checkout: python3 scripts/fetch-pins.py --only openarmboot)'
    staged = D / 'out' / 'openarmboot' / 'unixnu.toml'
    staged.parent.mkdir(parents=True, exist_ok=True)
    staged.write_text(text, encoding='utf-8')
    run = subprocess.run([sys.executable, str(root / 'tools' / 'armboot_validate.py'), str(staged)],
                         capture_output=True, text=True)
    tail = [line for line in (run.stdout + run.stderr).splitlines() if line.strip()][-4:]
    return f'exit {run.returncode}: ' + ' | '.join(tail)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('manifest', help='an ESP build record (out/persistent/*.json) or a manifest .toml')
    ap.add_argument('--upstream', help='the OpenArmBoot checkout, or the directory holding it')
    ap.add_argument('--json', action='store_true', help='one JSON object on stdout')
    a = ap.parse_args()

    root = upstream_checkout(a.upstream)
    text, where = manifest_of(Path(a.manifest))
    rows = check(text, where)
    counts = {k: sum(1 for r in rows if r[0] == k) for k in ('PASS', 'GAP', 'FAIL')}
    verdict = upstream_validate(text, root)

    if a.json:
        print(json.dumps({'source': where, 'counts': counts, 'rows': [list(r) for r in rows],
                          'upstream_validator': verdict}, ensure_ascii=False))
    else:
        for kind, key, note in rows:
            print(f'{kind:4} {key}: {note}')
        print(f"summary: {counts['FAIL']} FAIL, {counts['GAP']} GAP, {counts['PASS']} PASS  ({where})")
        print(f'upstream validator: {verdict}')
    return 1 if counts['FAIL'] else 0


if __name__ == '__main__':
    raise SystemExit(main())
