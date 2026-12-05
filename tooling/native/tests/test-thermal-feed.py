"""Grades thermal-feed.py against two synthetic consoles: a feed that keeps sampling and one that froze at boot.

The stalled shape is the real one from the console of 2026-12-05 (rounds frozen at 6, every late LV row at
lvl=1 cause=hard); the fresh shape is the same kext on a boot where the ADC kept its 5 s period.
"""
import importlib.util
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
GRADER = os.path.join(ROOT, "tooling", "native", "thermal-feed.py")
spec = importlib.util.spec_from_file_location("thermal_feed", GRADER)
feed = importlib.util.module_from_spec(spec)
spec.loader.exec_module(feed)

TEMP = "PianoA830: R3a TEMP at-us={at} gpu-valid=ff gpu-max=575 board-ok=1 state=2 valid=3 disabled=0 rounds={rounds} period=5000 msm=50000 quiet=37000 age-ms={age},0 sample-us=26030441,26030441\n"
LV_HARD = "PianoA830: R3b LV at-us={at} lvl=1 mhz=160 cap=1 cause=hard raw=594 filt=594 skin=405 skin-ok=0 xo=446 acd=1 bind=hard why=hard tab=1\n"
LV_FINE = "PianoA830: R3b LV at-us={at} lvl=2 mhz=222 cap=13 cause=skinband raw=575 filt=575 skin=417 skin-ok=1 xo=461 acd=1 bind=skinband why=demand tab=1\n"


def console(rows):
    return "".join(rows)


def stalled():
    rows = []
    for step in range(60):
        at = 200_000_000 + step * 10_000_000
        rows.append(TEMP.format(at=at, rounds=6, age=step * 10_000))
        rows.append(LV_HARD.format(at=at))
    return console(rows)


def fresh():
    rows = []
    for step in range(60):
        at = 200_000_000 + step * 10_000_000
        rows.append(TEMP.format(at=at, rounds=40 + step * 2, age=4_000))
        rows.append(LV_FINE.format(at=at))
    return console(rows)


checks = 0
failed = 0
with tempfile.TemporaryDirectory() as tmp:
    for name, text, want in (("stalled", stalled(), "FAIL"), ("fresh", fresh(), "PASS")):
        path = os.path.join(tmp, name + ".log")
        with open(path, "w") as handle:
            handle.write(text)
        got = feed.grade(path)
        checks += 1
        if got["verdict"] != want:
            failed += 1
            print("FAIL " + name + ": wanted " + want + ", got " + got["verdict"] + " (" + got["why"] + ")")
        else:
            print("PASS " + name + ": " + got["why"])
        line = subprocess.run([sys.executable, GRADER, path], capture_output=True, text=True).stdout
        checks += 1
        if ("verdict: " + want) not in line:
            failed += 1
            print("FAIL " + name + ": the printed row does not carry the verdict: " + line.strip())

print("thermal feed: " + str(checks - failed) + "/" + str(checks) + " checks passed")
sys.exit(1 if failed else 0)
