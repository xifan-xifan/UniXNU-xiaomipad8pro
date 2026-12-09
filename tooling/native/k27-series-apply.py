#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Apply the pinned k27 series one patch at a time into a checkout that survives a refusal.

tooling/kernel/k27-source.py stages the whole series inside a scratch directory it deletes when a patch
refuses to apply, so a series that stops halfway leaves nothing to read: the only clue is the last file
name Git printed. This asks the same applier (k27-source.py's own apply_patch, verified_patch and patch
order) for one entry at a time and keeps the tree where it stopped, recording how far it got in a state file, so
a repaired patch is retried from that point rather than from the pinned base.

  tooling/native/k27-series-apply.py --stage DIR [--line k273] [--variant native-wc] [--top 89]
                                    [--xnu-repo MIRROR] [--baseline DIR] [--retry] [--show]

--stage DIR is created on the first run and reused after it. --retry re-applies the patch the last run
stopped at (once its file has been fixed) and continues from there. --show prints where the run stands.
A refusal prints the rejected hunk's expected lines next to the same lines of the file as it stands.
"""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import re
import sys

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
sys.path.insert(0, str(REPO / 'tooling' / 'repro'))


def source_module():
    spec = importlib.util.spec_from_file_location('k27_source', REPO / 'tooling' / 'kernel' / 'k27-source.py')
    module = importlib.util.module_from_spec(spec)
    sys.modules['k27_source'] = module
    spec.loader.exec_module(module)
    return module


def diff_sections(patch):
    """The patch's per-file diff bodies, keyed by the path each one edits."""
    text = (REPO / 'patches' / patch).read_text(encoding='utf-8', errors='replace') if not (REPO / patch).is_absolute() \
        else Path(patch).read_text(encoding='utf-8', errors='replace')
    out = {}
    for body in re.split(r'(?m)^diff --git ', text)[1:]:
        head = body.split('\n', 1)[0].split()
        if len(head) < 2:
            continue
        out[head[1][2:]] = 'diff --git ' + body
    return out


def hunks(body):
    found, cur = [], None
    for line in body.split('\n'):
        m = re.match(r'^@@ -(\d+)(?:,\d+)? \+\d+(?:,\d+)? @@', line)
        if m:
            if cur:
                found.append(cur)
            cur = {'old': int(m.group(1)), 'pre': [], 'post': []}
        elif cur is None or line.startswith(('diff ', 'index ', '--- ', '+++ ', 'new file', 'deleted ', 'GIT b')):
            continue
        elif line[:1] == ' ':
            cur['pre'].append(line[1:])
            cur['post'].append(line[1:])
        elif line[:1] == '-':
            cur['pre'].append(line[1:])
        elif line[:1] == '+':
            cur['post'].append(line[1:])
    if cur:
        found.append(cur)
    return found


def report(stage, patch):
    """Print the first hunk of the patch whose context the tree does not carry."""
    for path, body in diff_sections(str(patch)).items():
        try:
            lines = (stage / path).read_text(encoding='utf-8', errors='replace').split('\n')
        except OSError:
            print(f'  {path}: not in the tree')
            continue
        for index, h in enumerate(hunks(body), 1):
            pre = h['pre']
            target = h['old'] - 1
            width = len(pre)
            hit = any(lines[i:i + width] == pre for i in range(max(0, target - 3000), min(len(lines), target + 3000) + 1))
            if hit:
                continue
            print(f'  {path} hunk {index} wants, at line {h["old"]}:')
            for line in pre[:8]:
                print(f'    | {line}')
            print(f'  the tree has there:')
            for line in lines[max(0, target - 2):target + 8]:
                print(f'    > {line}')
            return


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--stage', type=Path, required=True)
    parser.add_argument('--line', default='k273', choices=('k27', 'k273'))
    parser.add_argument('--variant', default='native-wc', choices=('native', 'native-wc', 'native-options', 'native-wc-options'))
    parser.add_argument('--top', type=int, default=89)
    parser.add_argument('--xnu-repo', type=Path)
    parser.add_argument('--baseline', type=Path, default=Path.home() / 'Codex' / 'k27-baseline-49')
    parser.add_argument('--retry', action='store_true')
    parser.add_argument('--show', action='store_true')
    args = parser.parse_args()
    k = source_module()
    stage = args.stage.resolve()
    state_file = stage / '.piano-series-state.json'
    sources = k.inputs.source_pins()
    pin = k.source_pin(sources)
    plan = k.patch_plan(args.baseline, args.line, args.variant, args.top)
    url = f'https://raw.githubusercontent.com/Droid-VM/macOS-DroidVM/{k.inputs.baseline_pin()["upstream_commit"]}/patches/xnu-12377'
    if args.show and state_file.is_file():
        state = json.loads(state_file.read_text())
        print(f'{stage}: {state["done"]} of {len(plan)} patches, stopped at {state["stopped"] or "none"}')
        return
    if not state_file.is_file():
        stage.mkdir(parents=True, exist_ok=True)
        k.git(stage, 'init', '-q')
        k.git(stage, 'fetch', '-q', '--no-tags', '--depth=1',
              str(args.xnu_repo.resolve(strict=True)) if args.xnu_repo else pin['git'], pin['commit'])
        k.git(stage, 'checkout', '-q', '--detach', pin['commit'])
        index, failures = 0, 0
    else:
        state = json.loads(state_file.read_text())
        index, failures = state['done'], 0 if args.retry else 1
    while index < len(plan):
        entry = plan[index]
        if entry['path'].startswith(('armdtplatform/', 'armcpu/')):
            index += 1
            continue
        try:
            k.apply_patch(stage, entry, k.verified_patch(entry, args.baseline, url))
        except Exception as error:  # noqa: BLE001 - every refusal is reported the same way
            print(f'stopped at {entry["path"]}: {str(error)[:200]}')
            report(stage, REPO / 'patches' / entry['path'] if not entry['path'].startswith('baseline/') else args.baseline / entry['path'].split('/', 1)[-1])
            failures += 1
            break
        index += 1
        failures = 0
        state_file.write_text(json.dumps({'done': index, 'stopped': None, 'plan': len(plan)}, indent=2) + '\n')
    else:
        print(f'the series applies: {index} entries')
    if failures:
        state_file.write_text(json.dumps({'done': index, 'stopped': entry['path'], 'plan': len(plan)}, indent=2) + '\n')
        sys.exit(1)


if __name__ == '__main__':
    main()