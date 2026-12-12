"""Diff a series of gop-shot stills and say where they differ.

    python tooling/native/panel-shot-series.py logs/shots-ul247gh/h0.png h1.png ...

One line per consecutive pair: differing pixels, the bounding box, and the fraction of the panel inside it.
"""
import sys
from PIL import Image


def load(p):
    im = Image.open(p).convert("RGB")
    return im, im.size


def box(mask_bbox):
    x0, y0, x1, y1 = mask_bbox
    return x0, y0, x1 - x0, y1 - y0, (x1 - x0) * (y1 - y0)


def main(paths):
    frames = [load(p) for p in paths]
    w, h = frames[0][1]
    print("panel %dx%d, %d frames" % (w, h, len(frames)))
    for i in range(len(frames)):
        for j in range(i + 1, len(frames)):
            (a_im, _), (b_im, _) = frames[i], frames[j]
            if a_im.size != b_im.size:
                print("%s vs %s: size %s vs %s" % (paths[i], paths[j], a_im.size, b_im.size))
                continue
            if a_im.tobytes() == b_im.tobytes():
                print("%s vs %s: identical" % (paths[i].split("/")[-1].split("\\")[-1], paths[j].split("/")[-1].split("\\")[-1]))
                continue
            from PIL import ImageChops
            diff = ImageChops.difference(a_im, b_im)
            bbox = diff.getbbox()
            px = sum(1 for v in diff.convert("L").getdata() if v > 8)
            x0, y0, bw, bh, area = box(bbox)
            print("%s vs %s: %d changed px (>8), bbox %d,%d %dx%d = %.2f%% of panel" % (
                paths[i].split("/")[-1].split("\\")[-1], paths[j].split("/")[-1].split("\\")[-1],
                px, x0, y0, bw, bh, 100.0 * area / (w * h)))


if __name__ == "__main__":
    main(sys.argv[1:])
