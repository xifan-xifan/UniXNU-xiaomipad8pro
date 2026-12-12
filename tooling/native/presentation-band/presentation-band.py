#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Score a presentation-band directory (tooling/native/presentation-band/presentation-band.sh).

One 60 s probe run is not a measurement: on one build and one phase, three consecutive runs spread about 6% on the counters that
come straight out of the two sides (submissions, GPU completions, unstamped presents), about 14% on the client link and about 40%
on the panel's latch cadence, and the skin-band governor moves the GPU ceiling between runs. So every run is printed with its own
recorded ceiling, the spread of each number is printed, and a comparison between two sets only uses runs taken at a ceiling the two
sets have in common; with no ceiling in common the comparison is refused.

The headline ratio is `unreal`: presents whose drawable carried no real presentation time
(counts.zero_presented_time / counts.submitted). Run-to-run precision on it is about 6%.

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

PRECISION = 6.0


def runkey(name):
    """Sort run10 after run2 so the json and the gpu-after record of one run stay paired."""
    m = re.search(r"run(\d+)", os.path.basename(name))
    return (int(m.group(1)) if m else 1 << 30, name)


def glob_runs(path, suffix):
    return sorted(glob.glob(os.path.join(path, "run*" + suffix)), key=runkey)


def bands(path):
    """One (cap_mhz, bind) per saved `run*.gpu-after.txt`, in run order, empty when nothing was recorded."""
    out = []
    for f in glob_runs(path, ".gpu-after.txt"):
        text = open(f, errors="replace").read()
        cap = re.search(r"cap_mhz=(\d+)", text)
        bind = re.search(r"bind=(\S+)", text)
        out.append((int(cap.group(1)) if cap else None, bind.group(1) if bind else "unknown"))
    return out


def runs(path):
    recorded = bands(path)
    out = []
    for i, f in enumerate(glob_runs(path, ".json")):
        cap, bind = recorded[i] if i < len(recorded) else (None, "missing")
        try:
            d = json.load(open(f))
        except Exception:
            out.append({"run": os.path.basename(f), "available": False, "cap": cap, "bind": bind})
            continue
        row = {"run": os.path.basename(f), "available": True, "cap": cap, "bind": bind}
        for name, trail in RATE_FIELDS:
            v = d
            for key in trail:
                v = v.get(key) if isinstance(v, dict) else None
            row[name] = v
        sub = row.get("submitted")
        uns = row.get("unstamped")
        row["unreal"] = (100.0 * uns / sub) if isinstance(sub, int) and sub and isinstance(uns, int) else None
        out.append(row)
    return out


def spread(values):
    vals = [v for v in values if isinstance(v, (int, float))]
    if len(vals) < 2 or statistics.mean(vals) == 0:
        return None
    return 100 * (max(vals) - min(vals)) / statistics.mean(vals)


def mean(values):
    vals = [v for v in values if isinstance(v, (int, float))]
    return statistics.mean(vals) if vals else None


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    sets = {}
    for path in argv[1:]:
        rows = runs(path)
        sets[path] = rows
        print("== %s: %d run(s)" % (path, len(rows)))
        for r in rows:
            if not r["available"]:
                print("   %s: no report" % r["run"])
                continue
            print("   %s: cap %s bind %s | submitted %s completed %s errors %s unstamped %s unreal %s link %s latches %s" % (
                r["run"], r["cap"], r["bind"], r["submitted"], r["gpu_completed"], r["gpu_errors"], r["unstamped"],
                "%.1f%%" % r["unreal"] if r["unreal"] is not None else "n/a",
                "%.2f" % r["link_hz"] if r["link_hz"] else "n/a",
                "%.2f" % r["latches_hz"] if r["latches_hz"] else "n/a"))
        for name, _ in RATE_FIELDS + (("unreal", None),):
            s = spread([r.get(name) for r in rows if r["available"]])
            if s is not None:
                verdict = "usable" if s <= PRECISION else "too noisy for a single-run claim"
                print("   %-12s spread %.0f%% - %s" % (name, s, verdict))
        if not bands(path) and len(rows) > 1:
            print("   note: no machdep.piano_gpu_state was saved, so these runs cannot be banded")

    dirs = [p for p in sets if sets[p]]
    if len(dirs) < 2:
        return 0
    caps = {p: {r["cap"] for r in sets[p] if r["available"] and r["cap"]} for p in dirs}
    shared = set.intersection(*[caps[p] for p in dirs]) if all(caps.values()) else set()
    if not shared:
        print("REFUSED: the sets share no GPU ceiling %s - re-run, or let the unit idle" % sorted(
            "%s: %s" % (os.path.basename(p.rstrip("/\\")), sorted(v)) for p, v in caps.items()))
        return 3
    print("-- compared only at the shared ceiling(s) %s, at most %d%% run-to-run precision" % (
        sorted(shared), int(PRECISION)))
    for cap in sorted(shared):
        for field in ("unreal", "submitted"):
            per = []
            for p in dirs:
                vals = [r[field] for r in sets[p] if r["available"] and r["cap"] == cap]
                per.append((os.path.basename(p.rstrip("/\\")), mean(vals), len(vals)))
            line = "   cap %-5s %-10s" % (cap, field)
            for name, v, n in per:
                line += " %s=%s(%d)" % (name, ("%.1f" % v) if v is not None else "n/a", n)
            vals = [v for _, v, _ in per if v is not None]
            if len(vals) == len(per) and len(per) == 2 and mean(vals):
                delta = 100 * abs(vals[0] - vals[1]) / mean(vals)
                line += "  delta %.0f%% - %s" % (delta, "above the run-to-run spread"
                                                if delta > PRECISION else "within the run-to-run spread")
            print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
