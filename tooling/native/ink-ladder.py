#!/usr/bin/env python3
"""Grade the ink ladder: which drawing primitives actually reach the panel.

The page (tooling/native/assets/ink-ladder.html) fills the web viewport with black and lays 15 probes in a 5x3 grid,
each one a white mark drawn by a different primitive. Two solid markers pin the viewport corners - red at (0,0), blue at
the far corner - so the grid is located from the shot itself and no coordinate has to be trusted from the page.

  python tooling/native/ink-ladder.py out\\shots\\tag.png [--ink-floor 800] [--json]
"""
import argparse, json, sys
from PIL import Image, ImageChops

NAMES = ["plain white", "opacity .6", "parent .6", "own layer", "layer + .6",
         "will-change .6", "text", "svg circle", "svg symbol+use", "mask-image",
         "backdrop-filter", "filter blur0", "radial fade", "rgba .6 colour", "blend screen"]
COLS, ROWS = 5, 3


def mask_bbox(im, want):
    r, g, b = im.split()[:3]
    if want == "red":
        hi, lo1, lo2 = r, g, b
    else:
        hi, lo1, lo2 = b, r, g
    m = hi.point(lambda v: 255 if v > 200 else 0)
    for c in (lo1, lo2):
        m = ImageChops.multiply(m, c.point(lambda v: 255 if v < 70 else 0))
    return m.getbbox()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("png")
    ap.add_argument("--ink-floor", type=int, default=800)
    ap.add_argument("--shrink", type=float, default=0.62)
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()
    im = Image.open(a.png).convert("RGB")
    red, blue = mask_bbox(im, "red"), mask_bbox(im, "blue")
    if not red or not blue:
        print("verdict: unreadable - marker found red=%s blue=%s (is the ladder page frontmost?)" % (red, blue))
        return 3
    left, top = red[0], red[1]
    right, bottom = blue[2], blue[3]
    if right - left < 400 or bottom - top < 300:
        print("verdict: unreadable - viewport box %d,%d..%d,%d is too small" % (left, top, right, bottom))
        return 3
    gw, gh = (right - left) / float(COLS), (bottom - top) / float(ROWS)
    rows, missing = [], []
    for i, name in enumerate(NAMES):
        cx, cy = i % COLS, i // COLS
        x0, y0 = left + cx * gw, top + cy * gh
        bx0, by0 = x0 + gw * (1 - a.shrink) / 2, y0 + gh * (1 - a.shrink) / 2
        box = (int(bx0), int(by0), int(x0 + gw * (1 + a.shrink) / 2), int(y0 + gh * (1 + a.shrink) / 2))
        cell = im.crop(box).convert("L")
        px = list(cell.getdata())
        hi = [v for v in px if v >= 140]
        ink, mx = len(hi), (max(px) if px else 0)
        mean = sum(px) / float(len(px))
        ok = ink >= a.ink_floor
        rows.append({"cell": i + 1, "name": name, "box": box, "max": mx, "ink": ink, "mean": round(mean, 2), "ok": ok})
        if not ok:
            missing.append(i + 1)
    if a.json:
        print(json.dumps({"viewport": [left, top, right, bottom], "rows": rows}, indent=1))
    else:
        print("viewport %d,%d..%d,%d" % (left, top, right, bottom))
        for r in rows:
            print("cell %2d %-18s max=%3d ink=%6d mean=%6.2f  %s" % (
                r["cell"], r["name"], r["max"], r["ink"], r["mean"], "ok" if r["ok"] else "MISSING"))
    if missing:
        print("verdict: %d of %d primitives never reach the panel: %s" % (
            len(missing), len(NAMES), ", ".join("%d %s" % (n, NAMES[n - 1]) for n in missing)))
        return 1
    print("verdict: all %d primitives reach the panel" % len(NAMES))
    return 0


if __name__ == "__main__":
    sys.exit(main())
