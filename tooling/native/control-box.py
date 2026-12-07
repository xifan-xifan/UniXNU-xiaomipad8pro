#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause-Patent
"""Does the real page's own control bar reach the panel?

The owner's report of 2026-12-04 is that bilibili's white controls (volume, settings, fullscreen, wide) stay invisible until the
pointer is on them, while our own repro page - measured the same day, over a playing clip, in a window and in real fullscreen -
shows an opaque, a translucent and a blurred control without trouble. What the repro page cannot test is the path bilibili
actually takes: an element fullscreen whose controls live inside the fullscreened element, drawn as SVG over a video that the
GPU path owns.

So this grades the real page. The harness (tooling/native/piano-fs-loop.m) clicks the page's own player, which pauses the clip
and raises the bar; the bar hides again on the page's own timer. Shots taken shortly after a click are the shown phase and shots
taken just before the next click are the hidden phase. With the clip paused, the only thing that can differ between the phases
is what the page drew, which is what makes this a differential instead of a guess about what a white pixel means on top of a
video that is itself sometimes white.

Geometry is read, never assumed: the page says where each control is in CSS pixels (tooling/native/assets/control-rect-probe.js)
and the harness says where its own view sits in device pixels (`fs: view backing x=.. y=.. w=.. h=.. top=.. scale=..`).

The interesting comparison is not control-vs-empty-space, because that page draws no bar background at all (measured:
`background: rgba(0,0,0,0)` on the bar and its mask, `backdrop-filter: none` on every button). It is control-vs-its-own-peers:
if the other buttons on the same bar move on the panel while the reported one does not, the layer order is not the explanation.
"""
import argparse
import sys

from PIL import Image

MOVED_LIMIT = 24


def median_pixels(images, boxes):
    """Per-pixel median over shots, for the union of several crop boxes."""
    if not images:
        return None
    crops = []
    for im in images:
        rgb = im.convert('RGB')
        one = []
        for b in boxes:
            c = rgb.crop(b)
            one.extend(list(c.getdata()))
        crops.append(one)
    n = len(crops[0])
    out = []
    for i in range(n):
        col = sorted(c[i] for c in crops)
        out.append(col[len(col) // 2])
    return out


def changed_fraction(a, b, limit=MOVED_LIMIT):
    if not a or not b or len(a) != len(b):
        return None, 0.0
    moved = 0
    total = 0
    for pa, pb in zip(a, b):
        d = max(abs(pa[0] - pb[0]), abs(pa[1] - pb[1]), abs(pa[2] - pb[2]))
        total += d
        if d > limit:
            moved += 1
    return moved / float(len(a)), total / float(len(a))


def white_fraction(pixels, floor=185, spread=28):
    if not pixels:
        return 0.0
    n = sum(1 for p in pixels if min(p) >= floor and (max(p) - min(p)) <= spread)
    return n / float(len(pixels))


def parse_css(text):
    """'38,501 36x22' or '38,501,36,22' -> rect dict."""
    parts = [p for p in text.replace('x', ',').replace(' ', ',').split(',') if p != '']
    if len(parts) != 4:
        raise ValueError('want x,y,w,h like 38,501,36,22: ' + text)
    x, y, w, h = [float(p) for p in parts]
    return {'x': x, 'y': y, 'w': w, 'h': h}


def parse_view(text):
    """`x=400 y=276 w=2200 h=1400 top=124 scale=2.00`, the fields of the harness line, in any order."""
    out = {'x': 0.0, 'y': 0.0, 'w': 0.0, 'h': 0.0, 'top': 0.0, 'scale': 1.0}
    for tok in text.replace(',', ' ').split():
        if '=' not in tok:
            continue
        k, v = tok.split('=', 1)
        if k in out:
            try:
                out[k] = float(v)
            except ValueError:
                pass
    if out['w'] <= 0 or out['h'] <= 0:
        raise ValueError('the view line needs w= and h=: ' + text)
    return out


def box_from(css, view, scale):
    """CSS rect + view backing rect (device px, measured from the top edge) -> a crop box in shot pixels."""
    x0 = int(round(view['x'] + css['x'] * scale))
    y0 = int(round(view['top'] + css['y'] * scale))
    return (x0, y0, int(round(x0 + css['w'] * scale)), int(round(y0 + css['h'] * scale)))


def load(paths):
    out = []
    for p in paths:
        try:
            im = Image.open(p)
            # Image.open is lazy, and a shot scp'd while gop-shot was still writing it opens cleanly and then blows up
            # inside convert() (ul145d-ctlf-1 at 08:11: a zero-length PNG took the whole grade down with a traceback and
            # the flip arm came back UNKNOWN although both phases were on disk). Decode here, and drop what will not.
            im.load()
            out.append(im)
        except Exception as e:
            print('cannot read %s: %s' % (p, e))
    return out


def main():
    ap = argparse.ArgumentParser(description='grade whether a real page raises its own bar on the panel')
    ap.add_argument('--view', required=True, help='the harness line: x=.. y=.. w=.. h=.. top=.. scale=..')
    ap.add_argument('--css', required=True, help='the reported control, page CSS px: x,y,w,h')
    ap.add_argument('--peers', default='', help='the other controls of the same bar, CSS rects separated by ;')
    ap.add_argument('--shown', nargs='+', required=True, help='shots taken while the page holds the bar up')
    ap.add_argument('--hidden', nargs='+', required=True, help='shots taken after the page hid it')
    ap.add_argument('--dpr', type=float, default=0.0, help='device pixel ratio; defaults to the view scale')
    ap.add_argument('--min-changed', type=float, default=0.05, help='fraction of a region that must move to count as drawn')
    ap.add_argument('--min-frame-mean', type=float, default=0.05,
                    help='below this mean movement the two phases are the same picture, whatever their fraction says')
    args = ap.parse_args()

    try:
        view = parse_view(args.view)
        css = parse_css(args.css)
        peers = [parse_css(p) for p in args.peers.split(';') if p.strip()]
    except ValueError as e:
        print('verdict: UNKNOWN - ' + str(e))
        return 2
    scale = args.dpr if args.dpr > 0 else view['scale']

    shown = load(args.shown)
    hidden = load(args.hidden)
    if not shown or not hidden:
        print('verdict: UNKNOWN - one phase has no readable shot (%d shown, %d hidden)' % (len(shown), len(hidden)))
        return 2

    size = shown[0].size
    box = box_from(css, view, scale)
    peer_boxes = [box_from(p, view, scale) for p in peers]
    for name, b in [('control', box)] + [('peer', b) for b in peer_boxes]:
        if b[0] < 0 or b[1] < 0 or b[2] > size[0] or b[3] > size[1] or b[2] <= b[0] or b[3] <= b[1]:
            print('verdict: UNKNOWN - the %s box (%d,%d,%d,%d) is not inside the %dx%d shot'
                  % (name, b[0], b[1], b[2], b[3], size[0], size[1]))
            return 2
    if not peer_boxes:
        print('verdict: UNKNOWN - no peer control was named, so there is nothing to compare the reported one against')
        return 2

    small = (160, 100)
    whole_box = (0, 0, small[0], small[1])
    whole, whole_d = changed_fraction(
        median_pixels([im.convert('RGB').resize(small) for im in shown], [whole_box]),
        median_pixels([im.convert('RGB').resize(small) for im in hidden], [whole_box]), limit=10)
    box_c, box_d = changed_fraction(median_pixels(shown, [box]), median_pixels(hidden, [box]))
    peer_c, peer_d = changed_fraction(median_pixels(shown, peer_boxes), median_pixels(hidden, peer_boxes))
    print('control box  %d,%d %dx%d device px from css %s at scale %.2f'
          % (box[0], box[1], box[2] - box[0], box[3] - box[1], args.css, scale))
    print('peers        %d other control box(es) of the same bar' % len(peer_boxes))
    print('shown %d shot(s), hidden %d shot(s)' % (len(shown), len(hidden)))
    print('frame moved %.3f (mean %.1f), peers moved %.3f (mean %.1f), control moved %.3f (mean %.1f)'
          % (whole, whole_d, peer_c, peer_d, box_c, box_d))
    print('white in the control box: shown %.2f, hidden %.2f'
          % (white_fraction(median_pixels(shown, [box])), white_fraction(median_pixels(hidden, [box]))))

    # A downsampled fraction cannot tell a small bar from no bar at all - a control row is about a percent of a panel - so the
    # duplicate test is on movement itself: if nothing anywhere moved, there are no two phases to compare.
    if whole_d < args.min_frame_mean:
        print('verdict: UNKNOWN - nothing moved anywhere between the phases (mean %.2f), so these are either duplicate shots or a'
              ' page that never raised its bar; the round log says how many clicks the page was given' % whole_d)
        return 1
    if peer_c >= args.min_changed and box_c >= args.min_changed:
        print('verdict: PASS - the panel shows the bar the page raised, the reported control included (peers %.2f, control %.2f moved)'
              % (peer_c, box_c))
        return 0
    if peer_c >= args.min_changed:
        print('verdict: FAIL - the other controls of this bar reach the panel and this one does not (peers %.2f, control %.2f)'
              % (peer_c, box_c))
        return 1
    print('verdict: FAIL - the page raised its bar (%.3f of the frame moved) and the panel shows none of it (peers %.3f, control %.3f)'
          % (whole, peer_c, box_c))
    return 1


if __name__ == '__main__':
    sys.exit(main())
