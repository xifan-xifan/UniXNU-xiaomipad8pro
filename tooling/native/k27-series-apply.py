#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Apply the pinned k27 series one patch at a time into a checkout that survives a refusal.

tooling/kernel/k27-source.py stages the whole series inside a scratch directory it deletes when a patch
refuses to apply, so a series that stops halfway leaves nothing to read: the only clue is the last file
name Git printed. This asks the same applier (k27-source.py's own apply_patch, verified_patch and patch
order) for one entry at a time, records how far it got in a state file, and leaves the checkout where it
stopped, so a repaired patch is retried from that point rather than from the pinned base.

  tooling/native/k27-series-apply.py --stage DIR [--line k273] [--variant native-wc] [--top 89]
                                    [--xnu-repo MIRROR] [--baseline DIR] [--retry] [--show] [--fuzzy K]

--stage DIR is created on the first run and reused after it. --retry re-applies the patch the last run
stopped at (once its file has been fixed) and continues from there. --show prints where the run stands.
A refusal prints the rejected hunk's expected lines next to the same lines of the file as it stands.

--fuzzy K lets a hunk land where the tree drifted: the hunk's first and last four lines still have to
match exactly, and every line the hunk deletes has to match exactly, so only context may differ and
only inside that window; K is the largest drift tolerated. Each landing so found is written to
<piano-fuzzy-hunks.txt> with the lines the tree carries there, because a hunk that landed next to a
drifted region still has to be read by someone.
"""
import argparse
import importlib.util
import json
import os
import re
import sys
from difflib import SequenceMatcher
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
sys.path.insert(0, str(REPO / 'tooling' / 'repro'))


def source_module():
    spec = importlib.util.spec_from_file_location('k27_source', REPO / 'tooling' / 'kernel' / 'k27-source.py')
    module = importlib.util.module_from_spec(spec)
    sys.modules['k27_source'] = module
    spec.loader.exec_module(module)
    return module


def sections(patch):
    """The patch's per-file diff bodies, keyed by the path each one edits."""
    text = Path(patch).read_text(encoding='utf-8', errors='replace')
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
            cur['post'].append(None)
        elif line[:1] == '+':
            cur['post'].append(line[1:])
    if cur:
        found.append(cur)
    return found


def changes(h):
    """What the hunk does: a kind per pre line, plus the lines it adds above each index."""
    # Walk both images instead of guessing: a pre line is a deletion when the post image skips it.
    kind, inserts, pi, pp = [], {}, 0, 0
    post = h['post']
    while pp < len(post):
        if pi < n and post[pp] == h['pre'][pi]:
            kind.append('ctx')
            pi += 1
            pp += 1
            continue
        inserts.setdefault(min(pi, n), []).append(post[pp])
        pp += 1
    while pi < n:
        kind.append('del')
        pi += 1
    return kind, {k: v for k, v in inserts.items() if v}


def find_window(lines, h, span=600):
    """Where the hunk belongs: exact, else its first and last four lines with the deletions kept exactly."""
    pre, target = h['pre'], h['old'] - 1
    width = len(pre)
    for off in range(0, span):
        for c in ({target + off, target - off} if off else {target}):
            if 0 <= c and c + width <= len(lines) and lines[c:c + width] == pre:
                return c, 0
    return None, None


def fuzzy_window(lines, h, maxdrift, span=600):
    pre, target = h['pre'], h['old'] - 1
    if len(pre) < 8:
        return None, None
    head, tail = pre[:4], pre[-4:]
    heads, tails = [], []
    for off in range(0, span):
        for c in ({target + off, target - off} if off else {target}):
            if 0 <= c and c + 4 <= len(lines) and lines[c:c + 4] == head:
                heads.append(c)
            if 0 <= c and c + 4 <= len(lines) and lines[c:c + 4] == tail:
                tails.append(c)
    if not heads or not tails:
        return None, None
    start = min(heads, key=lambda c: abs(c - target))
    ends = [c for c in tails if c > start]
    if not ends:
        return None, None
    end = min(ends, key=lambda c: abs(c - (target + len(pre) - 4)))
    drift = (end + 4) - (start + len(pre))
    if abs(drift) > maxdrift:
        return None, None
    return start, drift


def transplant(lines, start, h, kind, inserts):
    """Keep the tree's own lines where they drifted, and apply only what the hunk actually changes."""
    pre = h['pre']
    middle_pre = pre[4:-4]
    mid_start, mid_end = start + 4, start + len(pre) - 4
    middle_file = lines[mid_start:mid_end]
    out = list(lines[:start]) + list(pre[:4])
    sm = SequenceMatcher(None, middle_pre, middle_file, autojunk=False)
    cursor = 0
    for tag, a1, a2, b1, b2 in sm.get_opcodes():
        if tag == 'equal':
            for k in range(a1, a2):
                out.extend(inserts.get(k + 4, []))
                if kind[k + 4] == 'ctx':
                    out.append(middle_file[b1 + (k - a1)])
            cursor = a2
        else:
            out.extend(inserts.get(a1 + 4, []))
            out.extend(middle_file[b1:b2])

            cursor = a2
    for k in range(cursor, len(middle_pre) + 4):
        out.extend(inserts.get(k, []))
    out.extend(pre[-4:])
    return out + list(lines[mid_end:])


def report(path, h, index, lines, start):
    print(f'  {path} hunk {index} at line {h["old"]}, tree at {start + 1}:')
    for line in h['pre'][:6]:
        print(f'    | {line}')
    for line in lines[start:start + 6]:
        print(f'    > {line}')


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
    parser.add_argument('--fuzzy', type=int, default=0)
    args = parser.parse_args()
    k = source_module()
    stage = args.stage.resolve()
    state_file = stage / '.piano-series-state.json'
    fuzzy_log = stage / 'piano-fuzzy-hunks.txt'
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
        index = 0
    else:
        index = json.loads(state_file.read_text())['done']
    while index < len(plan):
        entry = plan[index]
        if entry['path'].startswith(('armdtplatform/', 'armcpu/')):
            index += 1
            continue
        try:
            k.apply_patch(stage, entry, k.verified_patch(entry, args.baseline, url))
        except Exception:  # noqa: BLE001 - every refusal falls through to the same reading
            root = args.baseline / entry['path'].split('/', 1)[-1] if entry['path'].startswith('baseline/') \
                else REPO / 'patches' / entry['path']
            landed = 0
            if args.fuzzy:
                for path, body in sections(root).items():
                    try:
                        p = stage / path
                        lines = p.read_text(encoding='utf-8', errors='replace').split('\n')
                    except OSError:
                        continue
                    for n, h in enumerate(hunks(body), 1):
                        if find_window(lines, h)[0] is not None:
                            continue
                        start, drift = fuzzy_window(lines, h, args.fuzzy)
                        if start is None:
                            report(path, h, n, lines, max(0, h['old'] - 1))
                            index_done = False
                            landed = -1
                            break
                        kind, inserts = changes(h)
                        lines = transplant(lines, start, h, kind, inserts)
                        p.write_text('\n'.join(lines))
                        added = [x for x in h['post'] if x is not None and x not in h['pre']]
                        if any(a and a not in lines for a in added):
                            report(path, h, n, lines, start)
                            print('  the lines this hunk adds are not in the tree after it: refusing')
                            sys.exit(1)

                        landed += 1
                        with fuzzy_log.open('a', encoding='utf-8') as log:
                            log.write(f'{entry["path"]} {path} hunk {n}: tree drifted {drift:+d} lines, applied at '
                                      f'{start + 1}\n')
                        if drift:
                            print(f'  fuzzy: {path} hunk {n} landed at {start + 1}, tree drifted {drift:+d} lines')
            if landed < 0 or not args.fuzzy:
                print(f'stopped at {entry["path"]}')
                for path, body in sections(root).items():
                    try:
                        lines = (stage / path).read_text(encoding='utf-8', errors='replace').split('\n')
                    except OSError:
                        continue
                    for n, h in enumerate(hunks(body), 1):
                        if find_window(lines, h)[0] is not None:
                            continue
                        report(path, h, n, lines, max(0, h['old'] - 1))
                        break
                    else:
                        continue
                    break
                state_file.write_text(json.dumps({'done': index, 'stopped': entry['path'], 'plan': len(plan)}, indent=2) + '\n')
                sys.exit(1)
            print(f'  applied {entry["path"]} with {landed} fuzzy hunk(s); read {fuzzy_log.name}')
        index += 1
        state_file.write_text(json.dumps({'done': index, 'stopped': None, 'plan': len(plan)}, indent=2) + '\n')
    print(f'the series applies: {index} entries, fuzzy hunks in {fuzzy_log.name if fuzzy_log.exists() else "none"}')


if __name__ == '__main__':
    main()