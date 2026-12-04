#!/usr/bin/env python3
"""Check an ESP image's bytes for the code a fix is supposed to have delivered.

    tooling/k273/check-image-carriers.py out/persistent/ul113-budget.img [--json] [--only ID] [--catalogue FILE]

tooling/k273/check-daily-args.py proves the arguments survived a rebuild; nothing proved the code did. An ESP builder takes
the previous ESP as its base and swaps the files it is handed, so a payload that came from an older bundle silently
un-fixes a board. On 2026-12-04 the unit every fullscreen round was graded on carried no audio guard at all - out/persistent
/ul102-rootuuid.img still has no trace of either guard commit - while "the sound died again" was being read as a code
regression. A needle here is a string literal, so a hit means the code is physically in what is about to be written;
whether an argument arms it is the other checker's and set-carriers.ps1's business.

Exit: 0 every required fix is in the image, 3 a required fix is missing, 2 no image given or the image cannot be read.
"""
import json, pathlib, sys

CHUNK = 16 << 20
HITS_CAP = 8          # these needles occur once or twice; counting past that would only cost time


def catalogue(path=None):
    spec = pathlib.Path(path) if path else (pathlib.Path(__file__).resolve().parents[2] / "configs" / "image-carriers.json")
    return json.loads(spec.read_text(encoding="utf-8"))


def scan(path, needles):
    """Return {needle: [count, first offset]} over a stream, so a 1 GiB ESP costs the same as a fixture.

    Chunks are joined with an overlap so a needle can straddle a boundary, and counted_until keeps that overlap from
    counting one hit twice: only a match starting at or past it is new, and it moves to the last offset whose match is
    already fully inside what has been read.
    """
    found = {n: [0, None] for n in needles}
    keys = {n: n.encode("utf-8") for n in needles}
    counted_until = {n: 0 for n in needles}
    overlap = max(len(k) for k in keys.values()) - 1
    tail = b""
    start_of_tail = 0
    read_to = 0
    with open(path, "rb") as handle:
        while True:
            buf = handle.read(CHUNK)
            if not buf:
                break
            window = tail + buf
            for needle, key in keys.items():
                cell, floor = found[needle], counted_until[needle]
                if cell[0] >= HITS_CAP:
                    continue
                at = 0
                while True:
                    i = window.find(key, at)
                    if i < 0:
                        break
                    at = i + 1
                    offset = start_of_tail + i
                    if offset < floor:
                        continue
                    cell[0] += 1
                    if cell[1] is None:
                        cell[1] = offset
                    if cell[0] >= HITS_CAP:
                        break
            read_to += len(buf)
            for needle, key in keys.items():
                counted_until[needle] = max(counted_until[needle], read_to - len(key) + 1)
            if overlap > 0:
                tail = window[-overlap:]
                start_of_tail = read_to - len(tail)
            else:
                tail = b""
                start_of_tail = read_to
    return found


def main(argv):
    as_json = "--json" in argv
    only = ""
    spec_path = None
    paths = []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--only":
            only = argv[i + 1] if i + 1 < len(argv) else ""
            i += 2
            continue
        if a == "--catalogue":
            spec_path = argv[i + 1] if i + 1 < len(argv) else ""
            i += 2
            continue
        if not a.startswith("-"):
            paths.append(a)
        i += 1
    if not paths:
        print(__doc__)
        return 2
    spec = catalogue(spec_path)
    groups = [("required", spec.get("required", []), True), ("reported", spec.get("reported", []), False)]
    entries = [dict(e, required=must) for _, items, must in groups for e in items
               if not only or e.get("id") == only]
    if not entries:
        print("no catalogue entry matches " + (only or "(none)"))
        return 2
    needles = sorted({e["needle"] for e in entries})
    bad = 0
    for path in paths:
        image = pathlib.Path(path)
        if not image.is_file():
            print("image carrier: READ FAILED | " + str(image) + " is not a file")
            bad += 1
            continue
        found = scan(image, needles)
        for e in entries:
            count, at = found[e["needle"]]
            if count:
                state, why = "CARRIED", str(count) + " hit(s)" + (", first at 0x%x" % at if at is not None else "")
            else:
                state = "MISSING"
                why = "nothing in " + str(image.stat().st_size) + " bytes contains " + repr(e["needle"])
                if e["required"]:
                    bad += 1
            line = "image carrier " + e["id"] + ": " + state + " | " + why
            if as_json:
                line = json.dumps({"id": e["id"], "state": state, "why": why, "required": e["required"],
                                   "needle": e["needle"], "answers": e.get("answers", "")})
            print(line)
    return 0 if bad == 0 else 3


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
