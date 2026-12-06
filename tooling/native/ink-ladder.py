#!/usr/bin/env python3
"""Grade an ink ladder: which drawing primitives actually reach the panel.

A probe page (tooling/native/assets/ink-ladder.html for a web page, tooling/native/assets/make-ink-group-pdf.py for the
CoreGraphics paths) fills a known rectangle with black, lays one white mark per primitive in a grid, and pins that rectangle's
opposite corners with two solid marks - red at the top-left, blue at the bottom-right. The grid is therefore found inside the
panel shot, and no coordinate coming from the page or the window has to be trusted.

  python tooling/native/ink-ladder.py out/shots/tag.png                       # the 5x3 web ladder
  python tooling/native/ink-ladder.py out/shots/tag.png --spec "a,b,c,d" --cols 2 --rows 2
"""
import argparse, json, sys
from PIL import Image, ImageChops

NAMES = ["plain white", "opacity .6", "parent .6", "own layer", "layer + .6",
         "will-change .6", "text", "svg circle", "svg symbol+use", "mask-image",
         "backdrop-filter", "filter blur0", "radial fade", "rgba .6 colour", "blend screen"]


def solid_mask(im, want):
    r, g, b = im.split()[:3]
    hi, lo1, lo2 = (r, g, b) if want == "red" else (b, r, g)
    m = hi.point(lambda v: 255 if v > 230 else 0)
    for c in (lo1, lo2):
        m = ImageChops.multiply(m, c.point(lambda v: 255 if v < 40 else 0))
    return m


def ring_is_dark(im, box, pad=8, floor=70):
    """True when the ring just outside a candidate is dark, which is what a mark on a black plate looks like.

    Without this a red patch inside a Dock icon passes as the corner mark, and the whole grid is then read at the wrong
    place - which reads as a verdict rather than as a broken instrument.
    """
    x0, y0, x1, y1 = box
    ox0, oy0 = max(0, x0 - pad), max(0, y0 - pad)
    ox1, oy1 = min(im.width, x1 + pad), min(im.height, y1 + pad)
    ring = im.crop((ox0, oy0, ox1, oy1)).convert("L")
    mask = Image.new("L", ring.size, 255)
    mask.paste(0, (x0 - ox0, y0 - oy0, x1 - ox0, y1 - oy0))
    px = list(ImageChops.multiply(ring, mask).getdata())
    return sum(px) / float(max(1, len(px))) < floor


def mask_bbox(im, want, min_side=16, max_side=250):
    """The densest squarish blob of the marker colour that sits on black, as a bounding box."""
    m = solid_mask(im, want)
    w, h = m.size
    data = m.tobytes()
    bins = {}
    for y in range(h):
        base = y * w
        for x in range(0, w, 2):
            if data[base + x]:
                key = (x // 64, y // 64)
                bins[key] = bins.get(key, 0) + 1
    for bx, by in sorted(bins, key=lambda k: -bins[k]):
        x0, y0, x1, y1 = 10 ** 9, 10 ** 9, -1, -1
        for y in range(max(0, by * 64 - 96), min(h, by * 64 + 160)):
            base = y * w
            for x in range(max(0, bx * 64 - 96), min(w, bx * 64 + 160)):
                if data[base + x]:
                    if x < x0: x0 = x
                    if x > x1: x1 = x
                    if y < y0: y0 = y
                    if y > y1: y1 = y
        if x1 < 0:
            continue
        bw, bh = x1 - x0 + 1, y1 - y0 + 1
        if bw < min_side or bh < min_side or bw > max_side or bh > max_side:
            continue
        if not (0.6 <= float(bw) / bh <= 1.7):
            continue
        if not ring_is_dark(im, (x0, y0, x1 + 1, y1 + 1)):
            continue
        return (x0, y0, x1 + 1, y1 + 1)
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("png")
    ap.add_argument("--ink-floor", type=int, default=800)
    ap.add_argument("--shrink", type=float, default=0.62)
    ap.add_argument("--spec", default="", help="comma-separated cell names, for a probe that is not the web ladder")
    ap.add_argument("--cols", type=int, default=5)
    ap.add_argument("--rows", type=int, default=3)
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()
    names = [s.strip() for s in a.spec.split(",")] if a.spec else NAMES
    cols, nrows = (a.cols, a.rows) if a.spec else (5, 3)
    if cols * nrows != len(names):
        print("verdict: unreadable - %d cells do not fill a %dx%d grid" % (len(names), cols, nrows))
        return 3
    im = Image.open(a.png).convert("RGB")
    red, blue = mask_bbox(im, "red"), mask_bbox(im, "blue")
    if not red or not blue:
        print("verdict: unreadable - marker found red=%s blue=%s (is the probe frontmost?)" % (red, blue))
        return 3
    left, top, right, bottom = red[0], red[1], blue[2], blue[3]
    if right - left < 200 or bottom - top < 150:
        print("verdict: unreadable - probe box %d,%d..%d,%d is too small" % (left, top, right, bottom))
        return 3
    gw, gh = (right - left) / float(cols), (bottom - top) / float(nrows)
    rows, missing = [], []
    for i, name in enumerate(names):
        cx, cy = i % cols, i // cols
        x0, y0 = left + cx * gw, top + cy * gh
        box = (int(x0 + gw * (1 - a.shrink) / 2), int(y0 + gh * (1 - a.shrink) / 2),
               int(x0 + gw * (1 + a.shrink) / 2), int(y0 + gh * (1 + a.shrink) / 2))
        cell = im.crop(box).convert("L")
        px = list(cell.getdata())
        ink = len([v for v in px if v >= 140])
        mx = max(px) if px else 0
        mean = sum(px) / float(len(px))
        ok = ink >= a.ink_floor
        rows.append({"cell": i + 1, "name": name, "box": box, "max": mx, "ink": ink, "mean": round(mean, 2), "ok": ok})
        if not ok:
            missing.append(i + 1)
    if a.json:
        print(json.dumps({"probe": [left, top, right, bottom], "rows": rows}, indent=1))
    else:
        print("probe box %d,%d..%d,%d" % (left, top, right, bottom))
        for r in rows:
            print("cell %2d %-18s max=%3d ink=%6d mean=%6.2f  %s" % (
                r["cell"], r["name"], r["max"], r["ink"], r["mean"], "ok" if r["ok"] else "MISSING"))
    if missing:
        print("verdict: %d of %d primitives never reach the panel: %s" % (
            len(missing), len(names), ", ".join("%d %s" % (n, names[n - 1]) for n in missing)))
        return 1
    print("verdict: all %d primitives reach the panel" % len(names))
    return 0


if __name__ == "__main__":
    sys.exit(main())
