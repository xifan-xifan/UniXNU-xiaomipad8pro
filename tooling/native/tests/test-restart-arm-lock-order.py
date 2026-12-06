#!/usr/bin/env python3
"""The restart's clock must never be claimed with a mutex-taking call inside the lock.

k27 0088 exists because the arm did exactly that: 0079 claimed `piano_restart_failover_at` under
`piano_failover_lock` (a simple lock, so preemption is disabled) and called `kernel_thread_start` inside it, and starting a
kernel thread allocates, and an allocation takes a mutex. Every `shutdown -r` on ul137 therefore had a chance of dying at
`lock_mtx.c:184` - the restart of 2026-12-06 14:20:47 did, and left the tablet alive with no user space and nothing on the
host able to reach it. The ordering is the whole fix, so it is worth a check that outlives the patch author.

    tooling/native/tests/test-restart-arm-lock-order.py
"""
import glob
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
PATTERN = os.path.join(ROOT, "patches", "k27", "00*-k27-*.patch")
LOCK = "simple_lock(&piano_failover_lock"
UNLOCK = "simple_unlock(&piano_failover_lock"
THREAD = "kernel_thread_start(piano_restart_failover_thread"
CLAIM = "piano_restart_failover_at = now +"


def post_image(text):
    """The lines a hunk leaves behind: added lines plus the unchanged context, in order, per hunk."""
    hunks, cur, in_hunk = [], None, False
    for line in text.splitlines():
        if line.startswith("@@"):
            if cur:
                hunks.append("".join(cur))
            cur, in_hunk = [], True
            continue
        if not in_hunk or line.startswith("--- ") or line.startswith("+++ "):
            continue
        if line.startswith("+"):
            cur.append(line[1:])
        elif line.startswith(" "):
            cur.append(line[1:])
        elif line.startswith("-"):
            continue
    if cur:
        hunks.append("".join(cur))
    return [h for h in hunks if (UNLOCK in h or THREAD in h)]


def check(series):
    """Every patch that touches the lock or the thread start, in series order, read as the final shape of the function."""
    spans = []
    for path in series:
        text = open(path, encoding="utf-8", errors="replace").read()
        if THREAD not in text and UNLOCK not in text and LOCK not in text:
            continue
        spans.append((os.path.basename(path), text))
    if not spans:
        return ["FAIL: no patch in the series mentions piano_failover_lock, so the arm is not what this check knows"]
    last, text = spans[-1]
    hunks = post_image(text)
    out = ["last patch touching the failover lock: " + last]
    ok = True
    joined = "".join(hunks)
    if not hunks:
        out.append("FAIL: no hunk of this patch contains the failover lock or the failover thread, so the order is unverifiable here")
        return out, False
    if joined.find(UNLOCK) > joined.find(THREAD):
        out.append("FAIL: kernel_thread_start is reached before the clock's lock is dropped")
        ok = False
    else:
        out.append("ok: the clock's lock is dropped before kernel_thread_start")
    if CLAIM not in joined:
        out.append("FAIL: the clock is no longer claimed in this function, which is a different design than the one tested")
        ok = False
    if CLAIM in joined and joined.find(CLAIM) > joined.find(UNLOCK):
        out.append("FAIL: the clock is claimed after the unlock, so two callers could both start a failover thread")
        ok = False
    else:
        out.append("ok: the clock is claimed inside the lock, so one clock per boot still holds")
    if "piano_restart_failover_at = 0" in joined or "no thread" in joined:
        out.append("ok: the no-thread branch still hands the clock back")
    else:
        out.append("note: this hunk stops before the no-thread branch, so that branch is graded on the tablet, not here")
    return out, ok


if __name__ == "__main__":
    series = sorted(glob.glob(PATTERN))
    if not series:
        print("restart arm lock order: no patches under patches/k27")
        sys.exit(2)
    lines, ok = check(series)
    for line in lines:
        print(line)
    print("restart arm lock order: " + ("PASS" if ok else "FAIL"))
    sys.exit(0 if ok else 1)
