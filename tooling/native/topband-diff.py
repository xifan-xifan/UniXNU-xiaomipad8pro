#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause-Patent
"""Did a scripted press change the page at all? Compare the browser's chrome band between two panel shots.

tooling/native/element-fullscreen-round.ps1 presses Safari's own fullscreen button with the panel's frame injection
(machdep.piano_touch_inject). A press can fail in three ways that look identical from the audio ledger: the page refused, the
coordinates missed the button, or the injection was refused outright. Entering or leaving real fullscreen always changes the
strip at the top of the panel - Safari's tab bar and toolbar are there in a window and gone in real fullscreen - so a diff of
that band, which needs no cooperation from the page and no knowledge of where its buttons are, separates "the press did
something" from "nothing moved".
"""
import argparse
import sys

from PIL import Image


def compare(before, after, frac=0.08, step_cols=800, min_delta=24):
    """Fraction of sampled band pixels that differ, mean total channel delta, band height, samples."""
    if before.size != after.size:
        return None
    w, h = before.size
    bot = max(1, int(h * frac))
    a = before.convert('RGB').crop((0, 0, w, bot))
    b = after.convert('RGB').crop((0, 0, w, bot))
    step = max(1, w // step_cols)
    differ = 0
    total = 0
    dsum = 0
    for y in range(0, bot, step):
        for x in range(0, w, step):
            pa = a.getpixel((x, y))
            pb = b.getpixel((x, y))
            d = abs(pa[0] - pb[0]) + abs(pa[1] - pb[1]) + abs(pa[2] - pb[2])
            total += 1
            dsum += d
            if d > min_delta:
                differ += 1
    if not total:
        return None
    return differ / total, dsum / total, bot, total


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('before')
    ap.add_argument('after')
    ap.add_argument('--band', type=float, default=0.08, help='top fraction of the panel to compare (default 0.08)')
    ap.add_argument('--threshold', type=float, default=0.015, help='fraction of differing samples that counts as a change')
    a = ap.parse_args(argv)
    try:
        before = Image.open(a.before)
        after = Image.open(a.after)
    except OSError as e:
        print('unreadable shot: %s' % e)
        return 2
    r = compare(before, after, a.band)
    if r is None:
        print('the two shots are %s and %s, so there is no band to compare' % (before.size, after.size))
        return 2
    frac, mean, bot, total = r
    print('top band 0-%d px: %.1f%% of %d sampled px differ beyond 24, mean |delta| %.0f; chrome changed: %s' % (
        bot, 100.0 * frac, total, mean, 'yes' if frac >= a.threshold else 'no'))
    return 0


if __name__ == '__main__':
    sys.exit(main())
