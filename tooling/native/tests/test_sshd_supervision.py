"""The board is driven over ssh, so the command channel dying mid-run is not a harness detail: the ul102 acceptance
pass on 2026-12-04 lost sshd somewhere after 13:10 while the GUI kept answering the owner, and every one of the 13
legs in logs/ul102acc-acceptance.md then reported "missing" with nothing to say why. Two properties keep that from
repeating, and both are cheap enough to hold as a test rather than remember.
"""
import plistlib
import unittest
from pathlib import Path

NATIVE = Path(__file__).resolve().parents[1]
PLIST = NATIVE / "piano-sshd" / "com.unixnu.piano-sshd.plist"
SCRIPT = NATIVE / "piano-sshd" / "piano-sshd.sh"


class Plist(unittest.TestCase):
    def setUp(self):
        with PLIST.open("rb") as fh:
            self.job = plistlib.load(fh)

    def test_label_and_log_path(self):
        self.assertEqual(self.job["Label"], "com.unixnu.piano-sshd")
        self.assertEqual(self.job["StandardErrorPath"], "/private/var/log/piano-sshd.log")

    def test_keep_alive_is_unconditional(self):
        # sshd -D leaves 0 when it is signalled, and a KeepAlive keyed on SuccessfulExit=false
        # treats that as "finished on purpose" and never starts it again.
        self.assertIs(self.job["KeepAlive"], True,
                      "KeepAlive must be the plain boolean; the SuccessfulExit form strands the channel on a clean exit")

    def test_it_restarts_promptly(self):
        self.assertLessEqual(self.job["ThrottleInterval"], 30)


class Script(unittest.TestCase):
    def setUp(self):
        self.text = SCRIPT.read_text(encoding="utf-8")
        self.lines = self.text.split("\n")
        body = self.lines
        self.loop = next((i for i, l in enumerate(body) if l.startswith("while :")), None)
        self.sshd = next((i for i, l in enumerate(body) if "/usr/sbin/sshd -D" in l and "say" not in l), None)

    def test_sshd_is_supervised_not_execed(self):
        self.assertIsNotNone(self.loop, "the job must supervise sshd in a loop")
        self.assertIsNotNone(self.sshd)
        self.assertNotIn("exec /usr/sbin/sshd", self.text,
                         "exec hands the process slot to sshd, so a clean exit ends the job")
        self.assertGreater(self.sshd, self.loop, "the sshd call belongs inside the loop")
        self.assertIn("rc=$?", self.text)
        self.assertIn("sleep", "\n".join(self.lines[self.loop:self.sshd + 4]),
                      "a tight respawn loop would spin the log if sshd dies at once")

    def test_the_guards_that_refuse_to_start_are_intact(self):
        # Starting a root ssh with no authorized_keys is the one thing this script must never do.
        for guard in ("no key in $keys after", "/usr/sbin/sshd is missing", "no host key in $hostkey"):
            self.assertIn(guard, self.text)

    def test_the_port_and_root_login_are_what_the_harness_connects_to(self):
        self.assertIn('-p "$port"', self.text)
        self.assertIn("-o PermitRootLogin=yes", self.text)
        self.assertIn("-o UsePAM=no", self.text)


if __name__ == "__main__":
    unittest.main()
