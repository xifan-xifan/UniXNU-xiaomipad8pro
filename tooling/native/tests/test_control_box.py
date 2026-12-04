"""Fixtures for tooling/native/control-box.py: the page's own bar either reaches the panel or it does not, and the grader has
to tell those apart without ever being told what the video looks like. Each case is a synthetic pair of phases over the same
clip, so the only difference is what the page drew - the same property the real round gets by pausing the clip on a click.
"""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image

NATIVE = Path(__file__).resolve().parents[1]
VIEW = 'x=0 y=0 w=800 h=600 top=0 scale=1.00'
CONTROL = '400,500,36,22'
PEERS = '300,500,29x22;340,500,36x22'
CONTROL_BOX = (400, 500, 436, 522)
PEER_BOXES = [(300, 500, 329, 522), (340, 500, 376, 522)]


def base():
    im = Image.new('RGB', (800, 600), (18, 22, 30))
    px = im.load()
    for y in range(0, 600, 8):
        for x in range(0, 800, 8):
            for dy in range(8):
                for dx in range(8):
                    px[x + dx, y + dy] = ((x * 7 + y * 3) % 90 + 10, (x * 3 + y * 11) % 70 + 10, (x * 5 + y * 5) % 60 + 12)
    return im


def with_bar(im, control=True, peers=True, far=False):
    out = im.copy()
    if control:
        out.paste(Image.new('RGB', (22, 13), (244, 244, 248)), (405, 504))
    if peers:
        for b in PEER_BOXES:
            out.paste(Image.new('RGB', (b[2] - b[0] - 8, b[3] - b[1] - 10), (238, 238, 242)), (b[0] + 4, b[1] + 5))
    if far:
        out.paste(Image.new('RGB', (300, 200), (250, 250, 250)), (0, 0))
    return out


def write(dirpath, name, im):
    p = Path(dirpath) / (name + '.png')
    im.save(p)
    return str(p)


def run(args):
    return subprocess.run([sys.executable, str(NATIVE / 'control-box.py')] + args, capture_output=True, text=True)


class ControlBox(unittest.TestCase):
    def test_geometry_comes_from_a_measured_pair(self):
        # The numbers below were printed by the harness and by bilibili on the build Mac: the view line said
        # x=400 y=276 w=2200 h=1400 top=124 scale=2.00 and the page said the volume button sits at css 502,501 36x22.
        # A shot of that display is 2880x1800, so the expected box is (1404,1126)-(1476,1170).
        with tempfile.TemporaryDirectory() as d:
            im = Image.new('RGB', (2880, 1800), (20, 20, 20))
            shots = [write(d, 'a', im), write(d, 'b', im)]
            r = run(['--view', 'x=400 y=276 w=2200 h=1400 top=124 scale=2.00',
                     '--css', '502,501,36,22', '--peers', '38,501,36x22', '--shown', shots[0], '--hidden', shots[1]])
            self.assertIn('control box  1404,1126 72x44 device px', r.stdout, r.stdout + r.stderr)
            self.assertIn('verdict: UNKNOWN', r.stdout)

    def _round(self, d, shown_mod, hidden_mod=None, peers=PEERS):
        im = base()
        hid = im if hidden_mod is None else hidden_mod(im)
        shown = shown_mod(im)
        s = [write(d, 's1', shown), write(d, 's2', shown)]
        h = [write(d, 'h1', hid), write(d, 'h2', hid)]
        args = ['--view', VIEW, '--css', CONTROL, '--shown'] + s + ['--hidden'] + h
        if peers:
            args += ['--peers', peers]
        return run(args)

    def test_bar_and_control_reach_the_panel(self):
        with tempfile.TemporaryDirectory() as d:
            r = self._round(d, lambda im: with_bar(im))
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn('verdict: PASS', r.stdout)

    def test_peers_arrive_and_the_reported_control_does_not(self):
        with tempfile.TemporaryDirectory() as d:
            r = self._round(d, lambda im: with_bar(im, control=False))
            self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
            self.assertIn('the other controls of this bar reach the panel and this one does not', r.stdout)

    def test_the_bar_never_arrives(self):
        with tempfile.TemporaryDirectory() as d:
            r = self._round(d, lambda im: with_bar(im, control=False, peers=False, far=True))
            self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
            self.assertIn('the page raised its bar', r.stdout)
            self.assertIn('the panel shows none of it', r.stdout)

    def test_duplicate_shots_are_a_missing_phase_not_a_failure(self):
        with tempfile.TemporaryDirectory() as d:
            r = self._round(d, lambda im: im)
            self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
            self.assertIn('verdict: UNKNOWN', r.stdout)
            self.assertIn('duplicate shots', r.stdout)

    def test_a_control_without_peers_cannot_be_judged(self):
        with tempfile.TemporaryDirectory() as d:
            r = self._round(d, lambda im: with_bar(im), peers=None)
            self.assertIn('verdict: UNKNOWN - no peer control was named', r.stdout)

    def test_a_box_outside_the_shot_is_refused(self):
        with tempfile.TemporaryDirectory() as d:
            r = self._round(d, lambda im: with_bar(im), peers='900,500,36x22')
            self.assertIn('verdict: UNKNOWN', r.stdout)
            self.assertIn('is not inside the 800x600 shot', r.stdout)


if __name__ == '__main__':
    unittest.main()
