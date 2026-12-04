#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause-Patent
"""Grade the pulse fiducials off a burst of panel shots (tooling/native/assets/video-overlay-repro.html ?pulse=<ms>).

The owner's report of 2026-12-04 is that bilibili's white controls stay invisible until the pointer is moved onto them.
One screenshot cannot settle that, because one frame cannot separate "the layer never reached the panel" from "the layer
was between two fades when the shot was taken". So the page shows three controls over a playing clip for a while, hides
them for a while, and lights a solid cyan anchor for exactly as long as they are shown:

    white control (opaque)                    no alpha, no filter - proves the pulse itself reaches the panel
    translucent control (alpha .55)           alpha blending over the clip, no filter
    translucent control (alpha .55 + blur)    the glass variant, which is what bilibili's bar is

Each shot says which phase the panel was in (the anchor) and what the three boxes actually held there. A control the page
held up in every on-phase shot but the panel never showed is the reported bug, stated in pixels.
"""
import argparse
import sys

from PIL import Image

# Page geometry of the fiducials, in page pixels, measured from the top-left of the cyan anchor.
PAGE = [('white control (opaque)', 40, 200),
        ('translucent control (alpha .55)', 40, 280),
        ('translucent control (alpha .55 + blur)', 40, 360)]
BOX_W, BOX_H = 180, 56
ANCHOR_W, ANCHOR_H, ANCHOR_TOP = 180, 36, 524
MAGENTA = 'magenta'
WHITE = 'white'
TREATMENT = {PAGE[0][0]: WHITE, PAGE[1][0]: MAGENTA, PAGE[2][0]: MAGENTA}


def cyan(r, g, b):
    return r < 120 and g > 170 and b > 170


def find_anchor(im, step=1):
    """The cyan anchor as (x0, y0, x1, y1), or None when the page is not showing it."""
    w, h = im.size
    px = im.load()
    best = None
    rows = {}
    for y in range(0, h, step):
        run = -1
        for x in range(0, w, step):
            hit = cyan(*px[x, y])
            if hit and run < 0:
                run = x
            elif not hit and run >= 0:
                rows.setdefault(y, []).append((run, x - step))
                run = -1
        if run >= 0:
            rows.setdefault(y, []).append((run, w - step))
    for y in sorted(rows):
        for (x0, x1) in rows[y]:
            if (x1 - x0) < 40:
                continue
            bottom = y
            probe = y + step
            while probe in rows and any(a <= x0 + 8 and b >= x1 - 8 for (a, b) in rows[probe]):
                bottom = probe
                probe += step
            if bottom - y < 8:
                continue
            area = (x1 - x0) * (bottom - y)
            if best is None or area > best[4]:
                best = (x0, y, x1, bottom, area)
    return None if best is None else best[:4]


def sample(im, x0, y0, x1, y1):
    """Mean colour of a region, clipped to the image and inset a little so antialiased edges do not dominate."""
    w, h = im.size
    x0, y0 = max(0, int(x0)), max(0, int(y0))
    x1, y1 = min(w, int(x1)), min(h, int(y1))
    if x1 - x0 < 6 or y1 - y0 < 6:
        return None
    data = im.crop((x0, y0, x1, y1)).resize((16, 8)).tobytes()
    n = len(data) // 3
    return (sum(data[0::3]) / n, sum(data[1::3]) / n, sum(data[2::3]) / n)


def classify(kind, rgb):
    if rgb is None:
        return False
    r, g, b = rgb
    if kind == WHITE:
        return min(r, g, b) >= 215 and (max(r, g, b) - min(r, g, b)) <= 30
    return r >= 110 and b >= 110 and ((r + b) / 2 - g) >= 40


def grade_shot(im):
    """One shot: the phase the panel is in, and what each control box held there."""
    small = im.resize((max(1, im.size[0] // 2), max(1, im.size[1] // 2)))
    anchor = find_anchor(small)
    if anchor is None:
        return {'phase': 'off', 'anchor': None, 'boxes': {}}
    ax0, ay0, ax1, ay1 = anchor
    unit = (ax1 - ax0) / (ANCHOR_W / 2.0)          # panel px per page px, read off the anchor itself
    boxes = {}
    for (name, pleft, ptop) in PAGE:
        x0 = 2 * ax0 + pleft * unit                # the anchor was found in a half-size copy; the boxes are read at full size
        y0 = 2 * ay0 - (ANCHOR_TOP - ptop) * unit
        wide, high = BOX_W * unit, BOX_H * unit
        inset = max(3.0, 0.1 * min(wide, high))
        rgb = sample(im, x0 + inset, y0 + inset, x0 + wide - inset, y0 + high - inset)
        boxes[name] = {'rgb': None if rgb is None else tuple(round(c) for c in rgb),
                       'present': classify(TREATMENT[name], rgb)}
    return {'phase': 'on', 'anchor': (2 * ax0, 2 * ay0, 2 * (ax1 - ax0), 2 * (ay1 - ay0)), 'boxes': boxes}


def grade(shots, min_on=2):
    """Fold the per-shot readings into a verdict per treatment."""
    on = [s for s in shots if s['phase'] == 'on']
    off = [s for s in shots if s['phase'] == 'off']
    lines = ['shots: %d read, %d with the anchor lit, %d with it dark' % (len(shots), len(on), len(off))]
    results = {}
    for (name, _left, _top) in PAGE:
        shown = [s['boxes'].get(name, {}) for s in on if s['boxes'].get(name, {}).get('rgb')]
        hidden = [s['boxes'].get(name, {}) for s in off if s['boxes'].get(name, {}).get('rgb')]
        hits = sum(1 for s in shown if s.get('present'))
        leaks = sum(1 for s in hidden if s.get('present'))
        rate = hits / len(shown) if shown else 0.0
        if len(shown) < min_on:
            verdict = 'UNKNOWN'
            why = 'only %d on-phase shots held a readable box, so the period needs retuning' % len(shown)
        elif rate >= 0.7:
            verdict = 'OK'
            why = '%d of %d on-phase shots show it' % (hits, len(shown))
        elif rate <= 0.3:
            verdict = 'FAIL'
            why = '%d of %d on-phase shots show it: the page has the control up and the panel does not' % (hits, len(shown))
        else:
            verdict = 'PARTIAL'
            why = '%d of %d on-phase shots show it, so it reaches the panel intermittently' % (hits, len(shown))
        if leaks and verdict == 'OK':
            why += ' (the clip itself matches in %d dark shots, so read the ratio rather than the count)' % leaks
        results[name] = (verdict, why, rate)
        lines.append('%-42s %-7s %s' % (name, verdict, why))
    codes = set(v[0] for v in results.values())
    code = 2 if 'UNKNOWN' in codes else (1 if ('FAIL' in codes or 'PARTIAL' in codes) else 0)
    if len(on) < min_on:
        code = 2
        lines.append('verdict: UNKNOWN - the anchor was lit too rarely, so the page is not pulsing or the shots missed it')
    elif code == 0:
        lines.append('verdict: PASS - every control the page shows over the clip is on the panel')
    else:
        lines.append('verdict: FAIL - a control the page holds up does not reach the panel, or reaches it only in some shots')
    return code, lines, results


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('shots', nargs='+', help='panel shots taken while the page pulsed (gop-shot PNGs)')
    ap.add_argument('--min-on', type=int, default=2, help='how many on-phase shots a control needs to be judged')
    args = ap.parse_args()
    shots = []
    for path in args.shots:
        try:
            im = Image.open(path).convert('RGB')
        except Exception as exc:                     # noqa: BLE001 - an unreadable shot is a reading, not a crash
            print('%-42s unreadable: %s' % (path, exc))
            continue
        shot = grade_shot(im)
        shots.append(shot)
        detail = ' '.join('%s=%s%s' % (p[0].split(' ')[0],
                                       shot['boxes'].get(p[0], {}).get('rgb') or '-',
                                       '!' if shot['boxes'].get(p[0], {}) and not shot['boxes'][p[0]]['present'] else '')
                          for p in PAGE)
        print('%-42s phase %-3s anchor %s  %s' % (path, shot['phase'], shot['anchor'], detail))
    code, lines, _results = grade(shots, args.min_on)
    print('\n'.join(lines))
    return code


if __name__ == '__main__':
    sys.exit(main())
