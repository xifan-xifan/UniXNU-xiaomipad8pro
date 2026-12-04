"""tooling/native/overlay-pixels.py has to tell a bar that reached the panel from a bar whose icon row did not, because that
is the shape of the owner's bilibili report of 2026-12-04: the white controls stayed invisible until the pointer moved onto
them. Both fixtures below carry both bars at full width over the same clip colour, so the only difference is the glyphs.
"""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image

NATIVE = Path(__file__).resolve().parents[1]
TOOL = NATIVE / "overlay-pixels.py"
W, H = 800, 600
CLIP = (28, 34, 46)
RED, GREEN, MAGENTA, WHITE = (232, 30, 34), (30, 205, 60), (220, 20, 210), (248, 247, 249)


def shot(path, glyphs):
    im = Image.new("RGB", (W, H), CLIP)
    px = im.load()
    for y in range(0, 64):                       # the red bar, no backdrop-filter
        for x in range(W):
            px[x, y] = RED
    for y in range(H - 64, H):                   # the green bar, with backdrop-filter
        for x in range(W):
            px[x, y] = GREEN
    for y in range(300, 306):                    # the magenta status line (the page's own marker)
        for x in range(20, 200):
            px[x, y] = MAGENTA
    if glyphs:
        for band in (0, H - 64):
            for gx in range(20, 200, 40):        # three icons, each a 26 px box
                for y in range(band + 19, band + 45):
                    for x in range(gx, gx + 26):
                        px[x, y] = WHITE
    im.save(path)


def run(path):
    p = subprocess.run([sys.executable, str(TOOL), path], capture_output=True, text=True)
    return p.returncode, (p.stdout or "") + (p.stderr or "")


class Glyphs(unittest.TestCase):
    def test_bar_with_its_icons_passes(self):
        with tempfile.TemporaryDirectory() as d:
            p = str(Path(d) / "with.png")
            shot(p, True)
            rc, out = run(p)
        self.assertEqual(rc, 0, out)
        self.assertIn("glyphs included", out)
        self.assertIn("glyph px inside each bar", out)

    def test_bar_without_its_icons_fails_and_says_which_half(self):
        with tempfile.TemporaryDirectory() as d:
            p = str(Path(d) / "without.png")
            shot(p, False)
            rc, out = run(p)
        self.assertEqual(rc, 1, out)
        self.assertIn("icon rows do not", out)
        self.assertNotIn("glyphs included", out)

    def test_a_shot_of_someone_elses_window_is_not_a_verdict(self):
        with tempfile.TemporaryDirectory() as d:
            p = str(Path(d) / "empty.png")
            Image.new("RGB", (W, H), CLIP).save(p)
            rc, out = run(p)
        self.assertEqual(rc, 1, out)
        self.assertIn("neither bar", out)


if __name__ == "__main__":
    unittest.main()
