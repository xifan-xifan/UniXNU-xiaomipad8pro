#!/usr/bin/env python3
"""Read the fiducials of the overlay repro page off a panel shot.

The page (tooling/native/assets/video-overlay-repro.html) plays a clip and draws over it: a solid red bar along the
top of the clip with no backdrop-filter, a green bar with backdrop-filter along its bottom, and a magenta status line.
Grading counts the biggest *solid block* of each colour rather than all matching pixels, because a wallpaper or a Dock
icon sprinkles the same colours across the panel while a bar puts down one big rectangle. So the shot answers the
owner's bilibili report without eyes: red block on the panel and no green block means the layer involving
backdrop-filter is the one that gets dropped; neither block means no part of the page reaches the panel while the clip
runs; both means the page composes and the complaint lies elsewhere.
"""
import argparse
import sys

from PIL import Image

FIDUCIALS = {
    'magenta status line': lambda r, g, b: r > 150 and b > 150 and g < 90,
    'red bar (no backdrop-filter)': lambda r, g, b: r > 170 and g < 80 and b < 80,
    'green bar (backdrop-filter)': lambda r, g, b: g > 150 and r < 110 and b < 110,
}


def blocks(rows, step):
    """The biggest run of one colour that continues over consecutive sampled rows, as (area, w, h, x, y)."""
    best = (0, 0, 0, 0, 0)
    for y in sorted(rows):
        for (x0, x1) in rows[y]:
            if (x1 - x0) * step < 120:      # a bar is wide; ignore scattered matches
                continue
            span = 1
            probe = y + step
            while probe in rows and any(a <= x0 + 4 * step and b >= x1 - 4 * step for (a, b) in rows[probe]):
                span += 1
                probe += step
            area = ((x1 - x0) // step + 1) * span
            if area > best[0]:
                best = (area, (x1 - x0) // step + 1, span * step, x0, y)
    return best


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('path')
    ap.add_argument('--min-area', type=int, default=1200, help='how big (in sampled pixels) a block has to be to count as a bar')
    ap.add_argument('--marker', action='store_true', help='refuse to grade a shot that does not show the page itself')
    args = ap.parse_args()

    im = Image.open(args.path).convert('RGB')
    w, h = im.size
    px = im.load()
    step = 2 if min(w, h) > 1200 else 1
    rows = {name: {} for name in FIDUCIALS}
    points = {name: 0 for name in FIDUCIALS}
    for y in range(0, h, step):
        open_run = {name: -1 for name in FIDUCIALS}
        for x in range(0, w, step):
            r, g, b = px[x, y]
            for name, test in FIDUCIALS.items():
                hit = test(r, g, b)
                if hit:
                    points[name] += 1
                    if open_run[name] < 0:
                        open_run[name] = x
                elif open_run[name] >= 0:
                    rows[name].setdefault(y, []).append((open_run[name], x - step))
                    open_run[name] = -1
        for name in FIDUCIALS:
            if open_run[name] >= 0:
                rows[name].setdefault(y, []).append((open_run[name], w - step))

    print('shot %dx%d sampled every %d px' % (w, h, step))
    sizes = {}
    for name in FIDUCIALS:
        area, bw, bh, bx, by = blocks(rows[name], step)
        sizes[name] = area
        print('fiducial %-30s %7d sampled px, biggest solid block %dx%d (area %d) at x %d y %d'
              % (name, points[name], bw, bh, area, bx, by))
    red = sizes['red bar (no backdrop-filter)']
    grn = sizes['green bar (backdrop-filter)']
    mag = points['magenta status line']
    if args.marker and mag < 20:
        print('verdict: UNKNOWN - the magenta status line is not on the panel, so this shot is somebody else\'s window')
        return 2
    if red < args.min_area and grn < args.min_area:
        print('verdict: FAIL - neither bar of the page reaches the panel while the clip runs')
        return 1
    if red >= args.min_area and grn < 0.2 * red:
        print('verdict: FAIL - the bar without backdrop-filter is on the panel (%d) and the one with it is not (%d); '
              'the blurred layer is the one the compositor drops' % (red, grn))
        return 1
    if red >= args.min_area and grn >= 0.2 * red:
        print('verdict: PASS - both bars are on the panel over the clip (red %d, green %d, ratio %.2f)'
              % (red, grn, grn / red))
        return 0
    print('verdict: UNKNOWN - the filtered bar renders and the plain one does not, which the page does not explain')
    return 2


if __name__ == '__main__':
    sys.exit(main())
