#!/usr/bin/env python3
"""Can this instrument tell a blur that worked from a blur that did nothing?

The reading is only worth putting in front of the owner if it separates the two cases, so the frames are made here: a clip
with real detail, one box that is only tinted and one box that is tinted after a genuine blur. The tool has to call that
pair "the backdrop was smoothed", and it has to call the same pair with the blur removed "the filter did nothing" - the
sentence this whole branch turns on. It also pins the two page parameters the shots are taken with, so the tool and the
fixture cannot drift apart silently.

  python tooling/native/tests/test-backdrop-pixels.py
"""
import importlib.util
import os
import random
import subprocess
import sys
import tempfile

from PIL import Image, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
TOOL = os.path.join(ROOT, "tooling", "native", "backdrop-pixels.py")
PAGE = os.path.join(ROOT, "tooling", "native", "assets", "video-overlay-repro.html")

spec = importlib.util.spec_from_file_location("backdrop_pixels", TOOL)
bp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bp)

W, H = 900, 600
T1 = (120, 200, 780, 260)     # the page's #t1: left 120, top 200, 660 x 60
T2 = (120, 290, 780, 350)     # and #t2: the same box 90 px lower, with backdrop-filter asked for
TINT = (0, 120, 255, 0.25)


def clip():
    rnd = random.Random(20261204)
    im = Image.new("RGB", (W, H))
    px = im.load()
    for y in range(H):
        for x in range(W):
            base = 40 + (x // 7 + y // 5) % 9 * 18
            # a warm clip: the fixture tint is the only blue thing in the frame, the way a video usually is not
            px[x, y] = ((base + rnd.randint(0, 90)) % 256, base // 2, base // 3)
    return im


def tint(im, box):
    px = im.load()
    x0, y0, x1, y1 = box
    a = TINT[3]
    for y in range(y0, y1):
        for x in range(x0, x1):
            r, g, b = px[x, y]
            px[x, y] = (int(r * (1 - a) + TINT[0] * a), int(g * (1 - a) + TINT[1] * a), int(b * (1 - a) + TINT[2] * a))
    return im


def shot(blur=True):
    base = clip()
    out = base.copy()
    if blur:
        blurred = base.filter(ImageFilter.GaussianBlur(8))
        out.paste(blurred.crop(T2), (T2[0], T2[1]))
    tint(out, T1)
    tint(out, T2)
    return out


def main():
    page = open(PAGE, encoding="utf-8").read()
    for needle in ("?thin=1", "?bars=0", '#t1{top:200px}', '#t2{top:290px;-webkit-backdrop-filter:blur(16px);backdrop-filter:blur(16px)}'):
        assert needle in page, "the repro page no longer offers %s, which is what the backdrop reading shoots" % needle
    d = tempfile.mkdtemp(prefix="backdrop-pixels-")
    ref = os.path.join(d, "ref.png")
    clip().save(ref)
    try:
        worked = os.path.join(d, "worked.png")
        shot(True).save(worked)
        out, err = bp.pair(worked, ref)
        assert not err, "a blurred pair must grade, got: %s" % err
        ratio = out[1][4] / out[0][4]
        assert ratio <= 0.6, "a real blur has to read as the backdrop being smoothed, got blur/plain %.3f" % ratio

        dud = os.path.join(d, "dud.png")
        shot(False).save(dud)
        out2, err2 = bp.pair(dud, ref)
        assert not err2, "a tint-only pair must grade too, got: %s" % err2
        ratio2 = out2[1][4] / out2[0][4]
        assert ratio2 >= 0.8, "a blur that did nothing must read as nothing, got %.3f" % ratio2

        txt = subprocess.run([sys.executable, TOOL, worked, ref], capture_output=True, text=True).stdout
        assert "backdrop: PASS" in txt, "the CLI must call a working blur a PASS:\n" + txt
        txt2 = subprocess.run([sys.executable, TOOL, dud, ref], capture_output=True, text=True).stdout
        assert "backdrop: FAIL" in txt2, "the CLI must call a no-op filter a FAIL - that is the owner's report:\n" + txt2

        flat = os.path.join(d, "flat.png")
        Image.new("RGB", (W, H), (30, 30, 30)).save(flat)
        flatshot = os.path.join(d, "flatshot.png")
        blank = Image.new("RGB", (W, H), (30, 30, 30))
        tint(blank, T1)
        tint(blank, T2)
        blank.save(flatshot)
        _, err3 = bp.pair(flatshot, flat)
        assert err3 and "flat" in err3, "a flat reference has to stop the reading, not produce a ratio out of nothing"

        onlyone = os.path.join(d, "one.png")
        one = clip().copy()
        tint(one, T1)
        one.save(onlyone)
        _, err4 = bp.pair(onlyone, ref)
        assert err4 and "1 thin tint boxes" in err4, "one box is not a pair: %s" % err4

        small = os.path.join(d, "small.png")
        clip().resize((W // 2, H // 2)).save(small)
        _, err5 = bp.pair(worked, small)
        assert err5 and "different sizes" in err5, "two sizes cannot be compared rectangle for rectangle"

        print("backdrop pixels: all checks passed")
    finally:
        for f in os.listdir(d):
            os.remove(os.path.join(d, f))
        os.rmdir(d)


main()