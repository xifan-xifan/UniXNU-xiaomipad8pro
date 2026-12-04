#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause-Patent
"""Host regressions for tooling/native/pulse-controls.py, the reader that decides whether a control the page shows over
a playing clip actually reaches the panel. Synthetic shots, so a broken reader cannot let a real round pass."""
import importlib.util
from pathlib import Path
import tempfile
import unittest

from PIL import Image, ImageDraw

NATIVE = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('pulse_controls', NATIVE / 'pulse-controls.py')
pc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pc)

CLIP = (24, 30, 26)               # what the clip paints where the fiducials sit
WRAP_LEFT, WRAP_TOP = 200, 20     # the page's 900 px column, drawn at one panel pixel per page pixel


def page_box(left, top):
    return (WRAP_LEFT + left, WRAP_TOP + top, WRAP_LEFT + left + pc.BOX_W, WRAP_TOP + top + pc.BOX_H)


def anchor_rect():
    return (WRAP_LEFT, WRAP_TOP + pc.ANCHOR_TOP, WRAP_LEFT + pc.ANCHOR_W, WRAP_TOP + pc.ANCHOR_TOP + pc.ANCHOR_H)


def shown_boxes():
    """What the three treatments look like over a dark clip: opaque white, and .55 magenta twice (alpha .55 over
    (24,30,26) is (151,13,151), the blur variant paints the same fill and differs only in what it blurs)."""
    return [(page_box(40, 200), (255, 255, 255)), (page_box(40, 280), (151, 13, 151)), (page_box(40, 360), (151, 13, 151))]


def write_shot(d, name, lit, boxes):
    im = Image.new('RGB', (1600, 1068), CLIP)
    draw = ImageDraw.Draw(im)
    if lit:
        a = anchor_rect()
        draw.rectangle(a, fill=(0, 255, 255))
    for box, fill in boxes:
        draw.rectangle(box, fill=fill)
    path = Path(d) / name
    im.save(path)
    return str(path)


def shot(d, name, lit, shown):
    im = Image.open(write_shot(d, name, lit, shown_boxes() if shown else [])).convert('RGB')
    return pc.grade_shot(im)


class PulseReader(unittest.TestCase):
    def test_an_opaque_and_a_translucent_control_are_both_seen_over_a_dark_clip(self):
        with tempfile.TemporaryDirectory() as d:
            shots = [shot(d, 'on%d.png' % i, True, True) for i in range(2)] + [shot(d, 'off.png', False, False)]
            code, _lines, results = pc.grade(shots)
            self.assertEqual(0, code)
            self.assertEqual('on', shots[0]['phase'])
            self.assertEqual('off', shots[2]['phase'])
            for (name, _left, _top) in pc.PAGE:
                self.assertEqual('OK', results[name][0], name)

    def test_a_control_the_panel_never_shows_fails_every_treatment(self):
        with tempfile.TemporaryDirectory() as d:
            shots = [shot(d, 'on%d.png' % i, True, False) for i in range(3)]
            code, lines, results = pc.grade(shots)
            self.assertEqual(1, code)
            for (name, _left, _top) in pc.PAGE:
                self.assertEqual('FAIL', results[name][0], name)
                self.assertIn(name, '\n'.join(lines))

    def test_a_dark_anchor_is_read_as_the_hidden_phase_and_a_round_with_too_few_is_unknown(self):
        with tempfile.TemporaryDirectory() as d:
            dark = Image.open(write_shot(d, 'off.png', False, [])).convert('RGB')
            self.assertIsNone(pc.find_anchor(dark.resize((800, 534))))
            shots = [shot(d, 'hid%d.png' % i, False, False) for i in range(4)] + [shot(d, 'on.png', True, True)]
            code, lines, _results = pc.grade(shots)
            self.assertEqual(2, code)
            self.assertIn('anchor was lit too rarely', '\n'.join(lines))

    def test_a_control_that_reaches_the_panel_only_sometimes_is_reported_as_intermittent(self):
        with tempfile.TemporaryDirectory() as d:
            three_of_four = [shot(d, 'good%d.png' % i, True, True) for i in range(3)] + [shot(d, 'bad.png', True, False)]
            code, _lines, results = pc.grade(three_of_four)
            self.assertEqual(0, code)
            for (name, _left, _top) in pc.PAGE:
                self.assertEqual('OK', results[name][0], name)
            one_of_three = [shot(d, 'g.png', True, True), shot(d, 'b1.png', True, False), shot(d, 'b2.png', True, False)]
            code2, _l2, results2 = pc.grade(one_of_three)
            self.assertEqual(1, code2)
            for (name, _left, _top) in pc.PAGE:
                self.assertEqual('PARTIAL', results2[name][0], name)


if __name__ == '__main__':
    unittest.main()


class RampTest(unittest.TestCase):
    """?ramp=1 asks what coverage the panel really puts up for a layer alpha. The reader is only worth running if it
    separates a compositor that blends as asked from one that applies the alpha twice, which is the shape that would turn
    bilibili's 0.6-white icons into the smudge the owner describes."""

    BG = (90, 90, 106)

    def shot(self, exponent, path):
        im = Image.new('RGB', (1100, 700), self.BG)
        d = ImageDraw.Draw(im)
        d.rectangle([WRAP_LEFT, WRAP_TOP + pc.ANCHOR_TOP, WRAP_LEFT + pc.ANCHOR_W, WRAP_TOP + pc.ANCHOR_TOP + pc.ANCHOR_H],
                    fill=(0, 255, 255))
        for (asked, left, top) in pc.RAMP:
            a = asked ** exponent
            colour = tuple(round(a * 255 + (1 - a) * bg) for bg in self.BG)
            d.rectangle([WRAP_LEFT + left, WRAP_TOP + top, WRAP_LEFT + left + pc.RAMP_W, WRAP_TOP + top + pc.RAMP_H],
                        fill=colour)
        im.save(path)

    def ramp_code(self, exponent, tmp, name):
        paths = []
        for k in range(3):
            path = str(Path(tmp) / ('%s-%d.png' % (name, k)))
            self.shot(exponent, path)
            paths.append(path)
        shots = [pc.grade_ramp_shot(Image.open(path).convert('RGB')) for path in paths]
        self.assertTrue(all(shots), 'the reader could not find the anchor in a synthetic ramp shot')
        return pc.grade_ramp(shots)

    def test_blends_as_asked(self):
        with tempfile.TemporaryDirectory() as tmp:
            code, lines = self.ramp_code(1.0, tmp, 'plain')
        self.assertEqual(code, 0, '\n'.join(lines))

    def test_double_alpha_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            code, lines = self.ramp_code(2.0, tmp, 'twice')
        self.assertEqual(code, 1, '\n'.join(lines))
        self.assertTrue(any('alpha^' in line or 'coverage is off' in line for line in lines), '\n'.join(lines))

    def test_unlit_anchor_is_unknown(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = str(Path(tmp) / 'dark.png')
            Image.new('RGB', (1100, 700), self.BG).save(path)
            shots = [pc.grade_ramp_shot(Image.open(path).convert('RGB')) for _ in range(3)]
            code, lines = pc.grade_ramp(shots)
        self.assertEqual(code, 2, '\n'.join(lines))