#!/usr/bin/env python3
"""Did the content of a translucent panel reach the panel at all?

The owner's report of 2026-12-06 is about native chrome, not a web page: the desktop's translucent calendar shows its
frosted plate and its day grid but no day numbers, and bilibili's control bar stays invisible until the pointer forces a
hover state. The staged fixture's bars (overlay-controls-check) pass, so "the layer never reaches the panel" is dead; what
is left is that a smooth wash arrives while the detail drawn on top of it does not.

This measures exactly that. Inside a rectangle, the wash is what a heavy downsample still sees, and the detail is what it
does not: for every pixel compare it with the 16x box-downsampled image enlarged back to size, and call the pixel ink when
any channel differs by more than --threshold. A frosted plate with nothing drawn on it is a gradient, so its ink count is
its rounded border and nothing else; the same rectangle with its text drawn is thousands.

    tooling/native/widget-ink.py out/shots/a.png out/shots/b.png --rect 60,140,240,220

One image: its ink count, ink ratio, and the edge energy (sum of horizontal differences) that text and icons carry.
Two images: the same numbers for both, the pixels that moved, and the verdict, which says whether the second arm put
content where the first had none. The pair has to be the same rectangle of the same still frame, so shoot a paused page or
an idle desktop.
"""
import argparse
import sys

from PIL import Image


def ink_stats(im, rect, threshold=24, block=16):
    x, y, w, h = rect
    crop = im.convert("RGB").crop((x, y, x + w, y + h))
    small = crop.resize((max(1, w // block), max(1, h // block)), Image.BOX)
    wash = small.resize((w, h), Image.BILINEAR)
    px = crop.load()
    wx = wash.load()
    ink = 0
    dev_sum = 0
    edges = 0
    for yy in range(h):
        for xx in range(w):
            r1, g1, b1 = px[xx, yy]
            r0, g0, b0 = wx[xx, yy]
            dev = max(abs(r1 - r0), abs(g1 - g0), abs(b1 - b0))
            dev_sum += dev
            if dev > threshold:
                ink += 1
            if xx + 1 < w:
                r2, g2, b2 = px[xx + 1, yy]
                edges += max(abs(r1 - r2), abs(g1 - g2), abs(b1 - b2))
    return {"ink": ink, "ratio": round(100.0 * ink / (w * h), 2),
            "dev": round(dev_sum / float(w * h), 1), "edges": edges}


def changed(im_a, im_b, rect):
    x, y, w, h = rect
    a = im_a.convert("RGB").crop((x, y, x + w, y + h)).load()
    b = im_b.convert("RGB").crop((x, y, x + w, y + h)).load()
    n = 0
    for yy in range(h):
        for xx in range(w):
            if max(abs(a[xx, yy][c] - b[xx, yy][c]) for c in range(3)) > 16:
                n += 1
    return n


def grade(one, two=None, gain=2.0):
    """The verdict line. With one image it only reports; with two it says whether the second put content where the first had none."""
    if two is None:
        return "report only: ink %d (%.2f%%), mean deviation %.1f, edge energy %d" % (
            one["ink"], one["ratio"], one["dev"], one["edges"])
    grew = two["ink"] >= max(gain * one["ink"], one["ink"] + 200)
    if grew:
        return ("content appeared: ink %d -> %d (%.2f%% -> %.2f%%), edge energy %d -> %d, %d pixels moved"
                % (one["ink"], two["ink"], one["ratio"], two["ratio"], one["edges"], two["edges"], changed_count))
    return ("no content added: ink %d -> %d (%.2f%% -> %.2f%%), edge energy %d -> %d, %d pixels moved"
            % (one["ink"], two["ink"], one["ratio"], two["ratio"], one["edges"], two["edges"], changed_count))


def selftest():
    from PIL import ImageDraw
    a = Image.new("RGB", (200, 120), (120, 100, 80))
    d = ImageDraw.Draw(a)
    for yy in range(120):                      # a smooth wash, like a frosted plate over a gradient
        d.line([(0, yy), (200, yy)], fill=(120 + yy // 4, 100 + yy // 6, 80 + yy // 8))
    b = a.copy()
    d = ImageDraw.Draw(b)
    for row in range(3):                       # three lines of text-like detail
        for col in range(20):
            d.rectangle([10 + col * 9, 20 + row * 30, 14 + col * 9, 28 + row * 30], fill=(250, 250, 250))
    global changed_count
    rect = (5, 10, 190, 100)
    sa, sb = ink_stats(a, rect), ink_stats(b, rect)
    changed_count = changed(a, b, rect)
    ok = sa["ink"] < 20 and sb["ink"] > 500 and "content appeared" in grade(sa, sb)
    print("selftest wash ink=%d detail ink=%d moved=%d -> %s" % (sa["ink"], sb["ink"], changed_count,
          "PASS" if ok else "FAIL"))
    return 0 if ok else 1


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("images", nargs="*")
    ap.add_argument("--rect", default="0,0,0,0")
    ap.add_argument("--threshold", type=int, default=24)
    ap.add_argument("--gain", type=float, default=2.0)
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    if a.selftest:
        sys.exit(selftest())
    rect = tuple(int(v) for v in a.rect.split(","))
    if len(a.images) < 1 or len(a.images) > 2 or len(rect) != 4 or rect[2] <= 0 or rect[3] <= 0:
        print("usage: widget-ink.py IMG [IMG2] --rect x,y,w,h")
        sys.exit(2)
    ims = [Image.open(p) for p in a.images]
    stats = [ink_stats(im, rect, a.threshold) for im in ims]
    for path, s in zip(a.images, stats):
        print("%s: ink %d (%.2f%%) mean-deviation %.1f edge-energy %d" % (path, s["ink"], s["ratio"], s["dev"], s["edges"]))
    if len(stats) == 2:
        changed_count = changed(ims[0], ims[1], rect)
        print("verdict: " + grade(stats[0], stats[1], a.gain))
