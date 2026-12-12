#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Score a presentation-band directory (tooling/native/presentation-band/presentation-band.sh).

One 60 s probe run is not a measurement: on one build and one phase, three consecutive runs spread about 6% on the counters that
come straight out of the two sides (submissions, GPU completions, unstamped presents) and about 40% on the panel's latch cadence,
and PianoThermal moves the GPU between sets of runs. So every run is printed with the machine state it ran under, the spread of each
number is printed, and a comparison between two sets only uses runs in the same band; with no band in common the comparison is refused.

The band of a run is what constrained it, not what the ceiling happened to say. docs/drivers/gpu-dvfs-thermal.md: `why=demand`
means the voted level is below the cap, so an idle run allowed 1050 MHz and one allowed 1100 MHz that both voted 160 MHz ran under
the same condition, while a run that ran up to its ceiling did not. A ceiling only bands the run when it binds.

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


def field(text, key):
    m = re.search(key + r"=(\d+)", text)
    return int(m.group(1)) if m else None


def word(text, key):
    m = re.search(key + r"=(\S+)", text)
    return m.group(1) if m else "unknown"


def band_key(cap, bind, mhz, why):
    """The condition a run really ran under, or None when the record says nothing."""
    if not mhz:
        return None
    if why == "demand" and (not cap or mhz * 10 < cap * 9):
        return "voted %d MHz" % mhz
    return "ceiling %d MHz, bind %s" % (cap if cap else 0, bind)


def states(path):
    """One state dict per saved `run*.gpu-after.txt`, in run order."""
    out = []
    for f in glob_runs(path, ".gpu-after.txt"):
        text = open(f, errors="replace").read()
        cap, bind, mhz, why = field(text, "cap_mhz"), word(text, "bind"), field(text, "mhz"), word(text, "why")
        out.append({"cap": cap, "bind": bind, "mhz": mhz, "why": why, "key": band_key(cap, bind, mhz, why)})
    return out


def runs(path):
    recorded = states(path)
    out = []
    for i, f in enumerate(glob_runs(path, ".json")):
        st = recorded[i] if i < len(recorded) else {"cap": None, "bind": "missing", "mhz": None, "why": "missing", "key": None}
        try:
            d = json.load(open(f))
        except Exception:
            out.append(dict(st, run=os.path.basename(f), available=False))
            continue
        row = dict(st, run=os.path.basename(f), available=True)
        for name, trail in RATE_FIELDS:
            v = d
            for key in trail:
                v = v.get(key) if isinstance(v, dict) else None
            row[name] = v
        sub, uns = row.get("submitted"), row.get("unstamped")
        row["unreal"] = (100.0 * uns / sub) if isinstance(sub, int) and sub and isinstance(uns, int) else None
        row.update(park_times(d))
        win = d.get("window") or {}
        row["occluded"] = bool(win.get("visibility_lost"))
        out.append(row)
    return out


def spread(values):
    vals = [v for v in values if isinstance(v, (int, float))]
    if len(vals) < 2 or statistics.mean(vals) == 0:
        return None
    return 100 * (max(vals) - min(vals)) / statistics.mean(vals)

def park_times(d):
    """How long the app waited for a drawable, and what it then spent encoding.

    `drawable_acquired_s` minus the display-link callback is the park a client feels: when WindowServer
    hands a surface back late it is a whole period, and nothing on the driver side shows it. Schema 2
    reports have no such column and score as missing rather than as zero.
    """
    cols = d.get("frame_columns") or []
    missing = {"park_p50": None, "park_p95": None, "encode_p50": None}
    if "drawable_acquired_s" not in cols or "cpu_submit_s" not in cols:
        return missing
    i_acq, i_sub, i_tick = cols.index("drawable_acquired_s"), cols.index("cpu_submit_s"), cols.index("display_link_callback_s")
    parked, encoded = [], []
    for frame in d.get("frames") or []:
        if len(frame) <= i_acq:
            continue
        tick, acquired, submitted = frame[i_tick], frame[i_acq], frame[i_sub]
        if not isinstance(tick, (int, float)) or not isinstance(acquired, (int, float)) or acquired <= 0:
            continue
        parked.append((acquired - tick) * 1000.0)
        if isinstance(submitted, (int, float)) and submitted >= acquired:
            encoded.append((submitted - acquired) * 1000.0)

    def quantile(values, part):
        values = sorted(values)
        return None if not values else values[min(len(values) - 1, int(part * len(values)))]

    return {"park_p50": quantile(parked, 0.5), "park_p95": quantile(parked, 0.95), "encode_p50": quantile(encoded, 0.5)}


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
            print("   %s: band [%s] cap %s bind %s voted %s MHz why %s | submitted %s completed %s errors %s unstamped %s unreal %s link %s latches %s park p50 %s p95 %s encode p50 %s%s" % (
                r["run"], r["key"], r["cap"], r["bind"], r["mhz"], r["why"],
                r["submitted"], r["gpu_completed"], r["gpu_errors"], r["unstamped"],
                "%.1f%%" % r["unreal"] if r["unreal"] is not None else "n/a",
                "%.2f" % r["link_hz"] if r["link_hz"] else "n/a",
                "%.2f" % r["latches_hz"] if r["latches_hz"] else "n/a",
                "%.1f ms" % r["park_p50"] if r["park_p50"] is not None else "n/a",
                "%.1f ms" % r["park_p95"] if r["park_p95"] is not None else "n/a",
                "%.1f ms" % r["encode_p50"] if r["encode_p50"] is not None else "n/a",
                " OCCLUDED" if r["occluded"] else ""))
        for name, _ in RATE_FIELDS + (("unreal", None),):
            s = spread([r.get(name) for r in rows if r["available"]])
            if s is not None:
                verdict = "usable" if s <= PRECISION else "too noisy for a single-run claim"
                print("   %-12s spread %.0f%% - %s" % (name, s, verdict))
        if any(r["occluded"] for r in rows if r["available"]):
            print("   note: a run whose window lost visibility never reached the panel, so its drawables did not queue and the link "
                  "free-runs at the requested rate - it measures nothing and is excluded below")
        if not states(path) and len(rows) > 1:
            print("   note: no machdep.piano_gpu_state was saved, so these runs cannot be banded")

    dirs = [p for p in sets if sets[p]]
    if len(dirs) < 2:
        return 0
    keys = {p: {r["key"] for r in sets[p] if r["available"] and r["key"] and not r["occluded"]} for p in dirs}
    shared = set.intersection(*[keys[p] for p in dirs]) if all(keys.values()) else set()
    if not shared:
        print("REFUSED: the sets share no band %s - re-run under the same condition" % sorted(
            "%s: %s" % (os.path.basename(p.rstrip("/\\")), sorted(v)) for p, v in keys.items()))
        return 3
    print("-- compared only in the shared band(s) %s, at most %d%% run-to-run precision" % (sorted(shared), int(PRECISION)))
    for key in sorted(shared):
        for f in ("unreal", "submitted", "park_p50"):
            per = []
            for p in dirs:
                vals = [r[f] for r in sets[p] if r["available"] and r["key"] == key]
                per.append((os.path.basename(p.rstrip("/\\")), mean(vals), len(vals)))
            line = "   [%s] %-10s" % (key, f)
            for name, v, n in per:
                line += " %s=%s(%d)" % (name, ("%.1f" % v) if v is not None else "n/a", n)
            vals = [v for _, v, _ in per if v is not None]
            if len(per) == 2 and len(vals) == 2 and mean(vals):
                delta = 100 * abs(vals[0] - vals[1]) / mean(vals)
                line += "  delta %.0f%% - %s" % (delta, "above the run-to-run spread"
                                                if delta > PRECISION else "within the run-to-run spread")
            print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
