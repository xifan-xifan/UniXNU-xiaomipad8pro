#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause-Patent
"""Host regressions for tooling/native/topband-diff.py, the reader that decides whether a scripted press changed the page at
all. Synthetic panel shots, so a reader that always answers "no change" cannot let a blind press round pass."""
import importlib.util
from pathlib import Path
import sys
import tempfile
import unittest

from PIL import Image

NATIVE = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('topband_diff', NATIVE / 'topband-diff.py')
topband_diff = importlib.util.module_from_spec(spec)
spec.loader.exec_module(topband_diff)

W, H = 3200, 2136                 # the panel, so the band is a real fraction of a real shot


def shot(path, band=False, below=False):
    im = Image.new('RGB', (W, H), (40, 40, 40))
    px = im.load()
    if band:                      # Safari's chrome: a bright strip at the very top
        for y in range(0, 120):
            for x in range(0, W, 4):
                px[x, y] = (250, 250, 250)
    if below:                     # the page's own content, well under the band
        for y in range(int(H * 0.5), int(H * 0.5) + 200):
            for x in range(0, W, 4):
                px[x, y] = (250, 0, 250)
    im.save(str(path))
    return path


class ChromeBand(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())

    def p(self, name):
        return self.dir / name

    def test_a_chrome_that_changed_is_a_change(self):
        a = shot(self.p('a.png'))
        b = shot(self.p('b.png'), band=True)
        frac, mean, bot, total = topband_diff.compare(Image.open(a), Image.open(b))
        self.assertGreater(frac, 0.015)
        self.assertEqual(bot, int(H * 0.08))
        self.assertGreater(total, 100)

    def test_two_identical_shots_are_not_a_change(self):
        a = shot(self.p('c.png'), band=True)
        b = shot(self.p('d.png'), band=True)
        frac = topband_diff.compare(Image.open(a), Image.open(b))[0]
        self.assertEqual(frac, 0.0)

    def test_a_change_below_the_band_is_the_page_not_the_chrome(self):
        a = shot(self.p('e.png'))
        b = shot(self.p('f.png'), below=True)
        frac = topband_diff.compare(Image.open(a), Image.open(b))[0]
        self.assertEqual(frac, 0.0)

    def test_the_printed_line_says_changed(self):
        a = shot(self.p('g.png'))
        b = shot(self.p('h.png'), band=True)
        out = []
        real = sys.stdout
        try:
            sys.stdout = type('Cap', (), {'write': staticmethod(lambda s: out.append(s)), 'flush': staticmethod(lambda: None)})()
            rc = topband_diff.main([str(a), str(b)])
        finally:
            sys.stdout = real
        self.assertEqual(rc, 0)
        self.assertIn('chrome changed: yes', ''.join(out))

    def test_two_different_sized_shots_are_an_error_not_a_quiet_no(self):
        a = shot(self.p('i.png'))
        b = self.p('j.png')
        Image.new('RGB', (1600, 1200), (1, 2, 3)).save(str(b))
        self.assertIsNone(topband_diff.compare(Image.open(a), Image.open(b)))


if __name__ == '__main__':
    unittest.main()
