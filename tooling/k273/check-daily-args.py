#!/usr/bin/env python3
"""Check an ESP build record against the approved daily boot arguments (configs/daily-boot-args.json).

    tooling/k273/check-daily-args.py out/persistent/ul32-120.json [--json]

The ESP builder takes the previous ESP as its base and only replaces the names given with --arg, so a knob that was
never re-specified is inherited -- and a knob that was once dropped stays dropped through every later rebuild. This
reads the record's own command line (the fixed entry line plus the ADT tail it split off) and reports, per required
name, whether it is present with the approved value. Missing is a non-zero exit; opt-in names are only reported.
"""
import json, pathlib, sys

def words(record):
    line = record["cmdlines"].get(record.get("default", "macos"), "")
    tail = record.get("boot_args_split", {}).get("tail", "")
    return (line + " " + tail).split()

def main(argv):
    as_json = "--json" in argv
    paths = [a for a in argv if not a.startswith("-")]
    if not paths:
        print(__doc__)
        return 2
    spec = json.loads((pathlib.Path(__file__).resolve().parents[2] / "configs" / "daily-boot-args.json").read_text(encoding="utf-8"))
    for path in paths:
        record = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
        present = {}
        for w in words(record):
            if "=" in w:
                k, v = w.split("=", 1)
                present.setdefault(k, []).append(v)
        rows, missing = [], []
        for kind in ("required", "opt_in"):
            for want in spec[kind]:
                got = present.get(want["name"], [])
                state = "absent" if not got else ("ok" if want["value"] in got else "other:" + ",".join(got))
                if kind == "opt_in" and state == "absent":
                    state = "unset"
                if kind == "required" and state != "ok":
                    missing.append(want["name"])
                rows.append((kind, want["name"], want["value"], state, want["why"]))
        if as_json:
            print(json.dumps({"record": path, "missing": missing, "rows": [dict(zip(("kind", "name", "want", "state", "why"), r)) for r in rows]}, ensure_ascii=False))
        else:
            for kind, name, want, state, why in rows:
                mark = {"ok": "ok      ", "absent": "MISSING ", "unset": "note    ", "other": "VALUE   "}[state.split(":")[0]]
                print(f"{mark} {kind:8} {name}={want}  ({state})  {why}" if state != "ok" else f"ok       {kind:8} {name}={want}")
            print(f"{path}: {'PASS' if not missing else 'MISSING ' + ', '.join(missing)}")
        if missing:
            return 1
    return 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
