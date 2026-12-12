#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Score a presentation-band directory (tooling/native/presentation-band/presentation-band.sh).

One 60 s probe run is not an measurement: on one build and one phase, three consecutive runs spread about 6% on the counters that
come straight out of the two sides (submissions, GPU completions, unstamped presents), about 14% on the client link and about 40% on
the panel's latch cadence, and the skin-band governor moves the GPU ceiling between sets. So this prints every run, the spread of
each number, and refuses the comparison when the runs were not taken under the same GPU cap.

    python3 presentation-band.py DIR [DIR ...]      each DIR is a fetched /Users/Shared/LABEL-band
"""
import glob
import json
import os
import re
import statistics
import sys

RATE_FIELDS = (
    ("submitted", ("counts", "submitted")),
    ("gpu_completed", ("counts", "gpu_completed")),
    ("gpu_errors", ("counts", "gpu_errors")),
    ("unstamped", ("counts", "zero_presented_time")),
    ("link_hz", ("display_link_target", "cadence_hz")),
    ("latches_hz", ("panel", "latches", "cadence_hz")),
)


def band(path):
    """(cap_mhz, bind) from the saved `machdep.piano_gpu_state`, or (None, None) when the run has no record."""
    for f in sorted(glob.glob(os.path.join(path, "run*.gpu-after.txt"))):
        text = open(f, errors="replace").read()
        cap = re.search(r"cap_mhz=(\d+)", text)
        bind = re.search(r"bind=(\S+)", text)
        if cap:
            return (int(cap.group(1)), bind.group(1) if bind else "unknown")
    return (None, None)


def runs(path):
    out = []
    for f in sorted(glob.glob(os.path.join(path, "run*.json"))):
        try:
            d = json.load(open(f))
        except Exception:
            out.append({"run": os.path.basename(f), "available": False})
            continue
        row = {"run": os.path.basename(f), "available": True}
        for name, trail in RATE_FIELDS:
            v = d
            for key in trail:
                v = v.get(key) if isinstance(v, dict) else None
            row[name] = v
        out.append(row)
    return out


def spread(values):
    vals = [v for v in values if isinstance(v, (int, float))]
    if len(vals) < 2 or statistics.mean(vals) == 0:
        return None
    return 100 * (max(vals) - min(vals)) / statistics.mean(vals)


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    for path in argv[1:]:
        rows = runs(path)
        print("== %s: %d run(s), gpu_state %s" % (path, len(rows), band(path)))
        for r in rows:
            if not r["available"]:
                print("   %s: no report" % r["run"])
                continue
            print("   %s: submitted %s completed %s errors %s unstamped %s link %s latches %s" % (
                r["run"], r["submitted"], r["gpu_completed"], r["gpu_errors"], r["stamped"],
                "%.2f" % r["link_hz"] if r["link_hz"] else "n/a",
                "%.2f" % r["latches_hz"] if r["latches_hz"] else "n/a"))
        for name, _ in RATE_FIELDS:
            s = spread([r.get(name) for r in rows if r["available"]])
            if s is not None:
                verdict = "usable" if s <= 10 else "too noisy for a single-run claim"
                print("   %-12s spread %.0f%% - %s" % (name, s, verdict))
        if band(path) == (None, None) and len(rows) > 1:
            print("   note: no machdep.piano_gpu_state was saved, so these runs cannot be banded")
    dirs = [p for p in argv[1:] if len(runs(p)) > 0]
    bands = {band(p) for p in dirs}
    if len(dirs) > 1 and len({b[0] for b in bands}) > 1:
        print("REFUSED: the sets were taken under different GPU ceilings %s - re-run, or let the unit idle" % sorted(
            str(b[0]) for b in bands))
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
