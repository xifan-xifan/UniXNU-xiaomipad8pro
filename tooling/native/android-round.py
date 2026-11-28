# -*- coding: utf-8 -*-
"""Android half of a switch round over adb.

Reads back a marker written before the tablet went to macOS (proving /data survived the
other OS), records the build identity, then writes the next marker.

    python tooling/native/android-round.py --read ul16-rt1-android --write ul16-rt2-android
"""
import argparse
import datetime
import hashlib
import os
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ADB = os.path.join(ROOT, "out", "pt33", "platform-tools", "adb.exe")
DIR = os.path.join(ROOT, "logs", "android-rounds")
SERIAL = os.environ.get("PIANO_SERIAL", "7ccdd855")
PROPS = [
    "sys.boot_completed",
    "ro.build.version.incremental",
    "ro.build.version.release",
    "ro.product.model",
    "ro.boot.slot_suffix",
]
MOTES = {}


def run(words, t=90):
    r = subprocess.run([ADB, "-s", SERIAL] + words, capture_output=True, text=True, timeout=t)
    return (r.stdout + r.stderr).strip()


def sh(line, t=60):
    return run(["shell", line], t)


def md5_local(data):
    return hashlib.md5(data).hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--read", default="", help="marker under /data/local/tmp to verify")
    ap.add_argument("--expect-md5", default="")
    ap.add_argument("--write", default="", help="marker name to write under /data/local/tmp")
    ap.add_argument("--boot-wait", type=int, default=180)
    args = ap.parse_args()
    os.makedirs(DIR, exist_ok=True)
    name = args.write or args.read or "probe"
    lines = []

    def say(msg):
        stamp = datetime.datetime.now().strftime("%H:%M:%S")
        line = "%s %s" % (stamp, msg)
        print(line, flush=True)
        lines.append("- " + line)

    def dump():
        with open(os.path.join(DIR, name + ".md"), "w", encoding="utf-8") as fh:
            fh.write("# android round %s\n\n" % name)
            fh.write("\n".join(lines) + "\n")

    deadline = time.time() + args.boot_wait
    bc = ""
    while time.time() < deadline:
        if SERIAL not in run(["devices"]):
            time.sleep(3)
            continue
        bc = sh("getprop sys.boot_completed")
        if bc == "1":
            break
        time.sleep(5)
    say("boot_completed=%s" % bc)
    if bc != "1":
        say("FAIL: Android not booted inside %d s" % args.boot_wait)
        dump()
        return 1
    for p in PROPS:
        say("prop %s = %s" % (p, sh("getprop " + p)))
    say("uptime: %s" % sh("uptime"))
    say("df /data: %s" % sh("df -h /data")[-200:].replace("\n", " | "))

    bad = 0
    if args.read:
        remote = "/data/local/tmp/%s.txt" % args.read
        got = sh("md5sum %s" % remote)
        body = sh("cat %s" % remote)
        say("read back %s: %s" % (remote, got.replace("\n", " | ")))
        say("content: %s" % body.replace("\n", " "))
        cur = got.split()[0] if got and len(got.split()[0]) == 32 else ""
        if args.expect_md5 and cur != args.expect_md5:
            bad += 1
            say("MISMATCH: want %s got %r" % (args.expect_md5, cur))
        elif cur:
            say("intact: %s" % cur)
        else:
            bad += 1
            say("MISMATCH: marker unreadable")

    if args.write:
        remote = "/data/local/tmp/%s.txt" % args.write
        body = "PIANO-%s host=WIN01 %s\n" % (args.write, datetime.datetime.now().strftime("%Y-%m-%d_%H:%M:%S"))
        want = md5_local(body.encode())
        local = os.path.join(DIR, args.write + ".txt")
        with open(local, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(body)
        say("push: %s" % run(["push", local, remote]))
        say("wrote %s md5(local)=%s" % (remote, want))
        say("verify: %s" % sh("md5sum %s; sync %s 2>/dev/null; sync" % (remote, remote)).replace("\n", " | "))
    dump()
    say("log -> %s" % os.path.join(DIR, name + ".md"))
    dump()
    return 2 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
