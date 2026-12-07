"""Summarise a macOS `sample` capture the way the 58 Hz investigation needs it.

The 120 Hz question (docs/results-2026-12-02-the-desktop-composes-at-120-hz-and-only-a-saturating-windowserver-pulls-it-to-58.md)
is answered by a stack, not by a percentage: WindowServer holds about one core while a page presents continuously, and which
threads and which leaves hold that core decides whether the next change belongs to the Metal plugin, to the display driver's
per-frame calls, or to CoreAnimation's own prepare path. `sample` writes a tree; this reads the tree, weights every leaf once,
and prints (1) the per-thread CPU weight, (2) the heaviest leaves, and (3) the path under the busiest thread, so the reading is
reproducible without re-running the capture.

    python tooling/native/windowserver-sample-summary.py logs/ws-samples/ws-wsh1.txt
    python tooling/native/windowserver-sample-summary.py logs/ws-samples/ws-wsh1.txt --path Thread_953 --depth 14
"""
import argparse
import re
import sys
from collections import Counter

THREAD_RE = re.compile(r'^ {4}(\d+)\s+(Thread_\d+[^\n]*)$')
NODE_RE = re.compile(r'^(\s+)(\d+)\s+(\S.*)$')


def indent(line):
    return len(line) - len(line.lstrip(' '))


def parse(path):
    threads = []
    current = None
    with open(path, encoding='utf-8', errors='replace') as handle:
        for raw in handle:
            line = raw.rstrip('\n')
            if not line.strip() or line.startswith('Call graph:'):
                continue
            hit = THREAD_RE.match(line)
            if hit:
                current = {'name': hit.group(2).strip(), 'samples': int(hit.group(1)), 'nodes': []}
                threads.append(current)
                continue
            if current is None:
                continue
            node = NODE_RE.match(line)
            if node:
                current['nodes'].append((indent(node.group(1)), int(node.group(2)), node.group(3).strip()))
    return threads


def clean(symbol):
    symbol = re.sub(r'\s+\(in [^)]*\)', '', symbol)
    symbol = re.sub(r'\s+\+\s+\d+$', '', symbol)
    return symbol.strip()


def leaves(thread):
    nodes = thread['nodes']
    out = []
    for i, (ind, weight, symbol) in enumerate(nodes):
        child = None
        for j in range(i + 1, len(nodes)):
            if nodes[j][1] is None:
                continue
            if nodes[j][0] > ind:
                child = nodes[j]
                break
            if nodes[j][0] <= ind:
                break
        if child is None:
            out.append((weight, symbol))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('sample')
    ap.add_argument('--threads', type=int, default=8)
    ap.add_argument('--leaves', type=int, default=12)
    ap.add_argument('--path', default='', help='thread prefix whose heaviest path to print, e.g. Thread_953')
    ap.add_argument('--depth', type=int, default=18)
    args = ap.parse_args()

    threads = parse(args.sample)
    if not threads:
        print('no threads parsed from ' + args.sample, file=sys.stderr)
        return 2
    totals = Counter()
    for thread in threads:
        totals[thread['name']] = sum(weight for weight, _ in leaves(thread))
    print('== per-thread leaf weight (top %d of %d threads) ==' % (args.threads, len(threads)))
    for name, weight in totals.most_common(args.threads):
        if weight:
            print('%6d  %s' % (weight, name))

    all_leaves = Counter()
    for thread in threads:
        for weight, symbol in leaves(thread):
            all_leaves[clean(symbol)] += weight
    print('== heaviest leaves across the process ==')
    for symbol, weight in all_leaves.most_common(args.leaves):
        print('%6d  %s' % (weight, symbol))

    if args.path:
        chosen = [t for t in threads if t['name'].startswith(args.path)]
        if not chosen:
            print('no thread matching ' + args.path, file=sys.stderr)
            return 2
        thread = chosen[0]
        print('== heaviest path under %s ==' % thread['name'])
        nodes = thread['nodes']
        shown = 0
        i = 0
        width = -1
        while i < len(nodes) and shown < args.depth:
            ind, weight, symbol = nodes[i]
            if weight >= 0.6 * max(1, thread['samples']) and ind > width or width < 0:
                if weight >= max(1, int(0.6 * thread['samples'])) or width < 0:
                    print('%6d  %s%s' % (weight, ' ' * (ind // 2), clean(symbol)))
                    width = ind
                    shown += 1
                    i += 1
                    continue
            i += 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
