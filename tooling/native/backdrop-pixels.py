#!/usr/bin/env python3
"""Did backdrop-filter do anything at all on this machine?

The owner's guess about bilibili's invisible white controls is the glass effect, and the panel measurement of 2026-12-04
that first "cleared" the glass rested on a fixture with ``backdrop-filter: blur()`` being pixel-identical to the same
fixture without it. Pixel-identical is the fingerprint of the filter changing nothing, not of a layer surviving: bilibili's
bar draws its scrim as a frosted band, so if the frost is a no-op the white glyphs sit on bright video with no contrast
until the pointer forces an opaque hover state.

This tool turns that into two numbers. Two shots of tooling/native/assets/video-overlay-repro.html, both paused at the same
point of the clip:

    shot   #thin=1     the two thin blue tints, the lower one asking for backdrop-filter: blur(16px)
    ref    #bars=0     the same paused frame with no fixture chrome over the clip

A tint scales the video behind it by (1-alpha) and leaves its detail alone; a blur that is really applied smooths that
detail away. So for each box compare the edge energy inside the box with the edge energy of the very same rectangle in the
untinted reference: a plain tint keeps roughly (1-alpha) of it, and a blur that works keeps far less. Because both boxes
carry the same tint, the ratio of the two ratios needs no knowledge of the alpha, the clip or the panel scale.

  python tooling/native/backdrop-pixels.py out/shots/thin.png out/shots/ref.png
"""
import argparse
import sys

from PIL import Image

# Where the page put a tint: rgba(0,120,255,.25) over the clip takes a quarter of the red away and adds to blue, which reads the
# same whatever the clip is showing. The reference frame is what makes that a delta rather than a guess about the video's colour.
def tinted(ref, px, x, y):
    # The tint adds a quarter of 255 to blue whatever is underneath, so the blue step is the signal. Requiring red to fall by a
    # visible amount only works over a bright clip: on a paused frame that is mostly dark (the fixture's clip is), there is no red
    # to take away, every candidate row failed, and the pair read "0 thin tint boxes" over a panel that plainly showed both bands.
    r0, g0, b0 = ref[x, y]
    r, g, b = px[x, y]
    return (b - b0) >= 20 and r <= r0 + 2


def clusters(ref, px, w, h, step=2):
    """The tinted rectangles: rows that are mostly tinted, grouped, with gaps of more than a box-height apart kept apart."""
    runs = []
    for y in range(0, h, step):
        xs = [x for x in range(0, w, step) if tinted(ref, px, x, y)]
        if len(xs) * step < max(120, w // 12):
            continue
        runs.append((y, min(xs), max(xs)))
    boxes = []                      # each one [x0, y0, x1, y1]: a band of tinted rows that start at the same x
    for (y, x0, x1) in runs:
        if boxes and y - boxes[-1][3] <= step * 3 and abs(x0 - boxes[-1][0]) < step * 6:
            boxes[-1][3] = y
            boxes[-1][0] = min(boxes[-1][0], x0)
            boxes[-1][2] = max(boxes[-1][2], x1)
        else:
            boxes.append([x0, y, x1, y])
    wide = [(b[0], b[1], b[2], b[3]) for b in boxes if (b[2] - b[0]) * step > 150 and 20 <= (b[3] - b[1]) * step <= 240]
    return wide


def edge_energy(px, box, step=2):
    """Mean horizontal + vertical luma step inside a box: detail, not brightness."""
    x0, y0, x1, y1 = box
    tot = 0
    n = 0
    for y in range(y0, max(y0, y1 - step), step):
        for x in range(x0, max(x0, x1 - step), step):
            a = px[x, y]
            b = px[min(x + step, x1), y]
            c = px[x, min(y + step, y1)]
            la = (a[0] * 3 + a[1] * 6 + a[2]) // 10
            lb = (b[0] * 3 + b[1] * 6 + b[2]) // 10
            lc = (c[0] * 3 + c[1] * 6 + c[2]) // 10
            tot += abs(la - lb) + abs(la - lc)
            n += 1
    return (tot / n) if n else 0.0


def pair(shot, ref, step=2):
    a = Image.open(shot).convert('RGB')
    b = Image.open(ref).convert('RGB')
    if a.size != b.size:
        return None, ('the two shots are different sizes (%s vs %s), so a rectangle in one is not the same rectangle in the other'
                      % (a.size, b.size))
    pa, pb = a.load(), b.load()
    w, h = a.size
    found = clusters(pb, pa, w, h, step)
    if len(found) != 2:
        return None, ('the shot shows %d thin tint boxes, not 2 (upper = no backdrop-filter, lower = blur asked), so the page'
                      ' is not on the panel the way this reading needs' % len(found))
    # Two bands of the same tint at the same x: the fixture's pair. Anything else (a Dock icon, a blue sky) is not a pair.
    found = sorted(found, key=lambda bx: bx[1])
    if len(found) > 2:
        widest = max(found, key=lambda bx: bx[2] - bx[0])
        span = widest[2] - widest[0]
        found = [bx for bx in found if (bx[2] - bx[0]) > span * 0.75 and abs(bx[0] - widest[0]) < span * 0.1]
    if len(found) != 2:
        return None, ('the shot shows %d blue bands of one width, not the fixture pair (upper = no backdrop-filter, lower = blur '
                      'asked)' % len(found))
    if abs((found[1][3] - found[1][1]) - (found[0][3] - found[0][1])) * step > 40:
        return None, 'the two bands are different heights (%d px vs %d px), so they are not the fixture pair' % (
            (found[0][3] - found[0][1]) * step, (found[1][3] - found[1][1]) * step)
    out = []
    for (name, box) in zip(('plain tint', 'blur asked'), found):
        ea = edge_energy(pa, box, step)
        eb = edge_energy(pb, box, step)
        if eb < 1.0:
            return None, ('the reference frame is flat inside %s (edge energy %.2f), so a ratio has nothing to be taken against'
                          % (name, eb))
        out.append((name, box, ea, eb, ea / eb))
    return out, None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('shot', help='the page with #thin=1 (the two tints, the lower one filtered)')
    ap.add_argument('ref', help='the same paused frame with #bars=0 (no fixture chrome over the clip)')
    ap.add_argument('--step', type=int, default=2)
    ap.add_argument('--no-effect', type=float, default=0.8, help='a filtered/plain ratio at or above this means the filter did nothing')
    ap.add_argument('--worked', type=float, default=0.6, help='a filtered/plain ratio at or below this means the backdrop was smoothed')
    args = ap.parse_args()

    out, err = pair(args.shot, args.ref, args.step)
    if err:
        print('backdrop: UNKNOWN - ' + err)
        return 0
    plain, filt = out
    ratio = filt[4] / plain[4] if plain[4] > 0 else 1.0
    print('backdrop boxes: %s at %s kept %.3f of the frame%s edge energy, %s at %s kept %.3f; blur/plain = %.2f'
          % (plain[0], plain[1], plain[4], [chr(39)][0], filt[0], filt[1], filt[4], ratio))
    if ratio >= args.no_effect:
        print('backdrop: FAIL - the box that asked for blur kept the same share of the clip%s detail as the plain tint (%.3f vs '
              '%.3f): the filter did nothing here, so a bar whose scrim is a frosted band arrives with no contrast behind its '
              'icons' % ([chr(39)][0], filt[4], plain[4]))
    elif ratio <= args.worked:
        print('backdrop: PASS - the blur smoothed the backdrop to %.3f of the frame%s detail against the plain tint%s %.3f, so '
              'filtering is honoured on this machine and the missing bar is something else'
              % (filt[4], [chr(39)][0], [chr(39)][0], plain[4]))
    else:
        print('backdrop: PARTIAL - the blur took effect but weakly (blur/plain %.2f, expected well under %.2f if it were doing '
              'what the page asks)' % (ratio, args.worked))
    return 0


if __name__ == '__main__':
    sys.exit(main())