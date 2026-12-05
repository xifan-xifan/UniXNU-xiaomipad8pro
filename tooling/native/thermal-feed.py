"""Whether the GPU's thermal feed is still fresh, from the console's own A830 rows.

A board reading that stops moving is not a cold tablet: the governor calls the data stale,
takes the hard branch and pins the GPU at its floor clock, which the owner feels as "too slow"
rather than as a thermal event (docs/results-2026-11-29-the-thermal-adc-period-was-holding-the-
gpu-at-160-mhz.md, and the same shape again on the warm console reset of 2026-12-05). A round
that measures the fullscreen churn while the clock is floored measures the governor, not the
display path, so this grades the feed before any of those rows are believed.

  python tooling/native/thermal-feed.py logs/usb-console/live1205.log
"""
import re
import sys

BOOT_SETTLE_US = 120_000_000


def records(text):
    """The console writes one record per kernel line but several can share a line, so split on the prefix."""
    return [chunk for chunk in text.split("PianoA830: ")[1:]]


def field(rec, name):
    m = re.search(name + r"=(\d+)", rec)
    return int(m.group(1)) if m else None


def temp_rows(recs):
    out = []
    for rec in recs:
        if rec.startswith("R3a TEMP"):
            at = field(rec, "at-us")
            rounds = field(rec, "rounds")
            period = field(rec, "period")
            if at is not None and rounds is not None:
                out.append((at, rounds, period or 5000))
    return out


def lv_rows(recs):
    out = []
    for rec in recs:
        if rec.startswith("R3b LV"):
            at = field(rec, "at-us")
            lvl = field(rec, "lvl")
            cap = field(rec, "cap")
            if at is not None and lvl is not None:
                hard = "cause=hard" in rec
                out.append((at, lvl, cap, hard))
    return out


def grade(path):
    with open(path, "r", errors="replace") as handle:
        recs = records(handle.read())
    temps = temp_rows(recs)
    lvs = lv_rows(recs)
    if len(temps) < 2 or not lvs:
        return {"verdict": "missing", "why": "no A830 TEMP/LV rows in " + path}
    first, last = temps[0], temps[-1]
    span_s = (last[0] - first[0]) / 1_000_000.0
    period_s = max(1, last[2] // 1000)
    want = int(span_s / period_s) if span_s else 0
    gained = last[1] - first[1]
    stalled = span_s > 120 and gained <= max(1, want // 4)
    late = [row for row in lvs if row[0] > BOOT_SETTLE_US]
    floored_rows = [row for row in late if row[1] == 1 and row[3]]
    floored = bool(late) and len(floored_rows) * 2 > len(late)
    state = "stalled" if stalled else "fresh"
    why = ("rounds " + str(first[1]) + "->" + str(last[1]) + " over " + str(int(span_s)) + " s (want ~"
           + str(want) + " at a " + str(period_s) + " s period), so the feed is " + state
           + "; LV rows after boot+120 s: " + str(len(late)) + ", of which " + str(len(floored_rows))
           + " sit at lvl=1 cause=hard")
    verdict = "FAIL" if (stalled or floored) else "PASS"
    return {"verdict": verdict, "why": why, "max_lvl": max(row[1] for row in lvs), "state": state}


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("usage: thermal-feed.py <console log>")
        sys.exit(2)
    result = grade(sys.argv[1])
    print("thermal feed: " + result.get("state", "unknown") + " | " + result["why"] + " | verdict: " + result["verdict"])
