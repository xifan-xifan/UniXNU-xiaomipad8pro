#!/usr/bin/env python3
"""Does the daily-argument gate catch both directions? A required knob that a rebuild silently dropped, and a diagnostic
arm that a rebuild silently kept: the ESP builder inherits the previous line, so only the config knows which of the two is
allowed. Records here are synthetic; nothing is built and no board is touched.

    python3 tooling/native/tests/test-daily-args-gate.py
"""
import json, pathlib, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parents[3]
CHECKER = ROOT / "tooling/k273/check-daily-args.py"
SPEC = json.loads((ROOT / "configs/daily-boot-args.json").read_text(encoding="utf-8"))
ARM = SPEC["forbidden"][0]
BASE = "piano-dpu=2 piano-dpu-flip=4 piano-dpu-modes=120 piano-dpu-clean-skip=1 piano-gpu=2 piano-thermal-adc-s=5 smp=1 " \
       "piano-touch=2 piano-audio=9 piano-usb=2 piano-wifi=8 data-persist=2 piano-audio-guard-recover=3 " \
       "native-gop-display-night-shift=1 data-store-write-back=1 piano-touch-mt=1"


def run(tmp, name, line, spec=None):
    record = {"default": "macos", "cmdlines": {"macos": line}, "boot_args_split": {"tail": ""}}
    path = pathlib.Path(tmp) / name
    path.write_text(json.dumps(record), encoding="utf-8")
    argv = [sys.executable, str(CHECKER), str(path)]
    if spec is not None:
        argv.append("--spec=" + str(spec))
    done = subprocess.run(argv, capture_output=True, text=True)
    return done.returncode, done.stdout


def spec_with(tmp, name, **change):
    spec = json.loads(json.dumps(SPEC))
    for key, value in change.items():
        if value is None:
            spec["forbidden"][0].pop(key, None)
        else:
            spec["forbidden"][0][key] = value
    path = pathlib.Path(tmp) / name
    path.write_text(json.dumps(spec), encoding="utf-8")
    return path


def main():
    failures = []

    def check(name, ok, detail):
        print(("ok   " if ok else "FAIL ") + name + ("" if ok else " | " + detail))
        if not ok:
            failures.append(name)

    with tempfile.TemporaryDirectory() as tmp:
        clean, arm, dropped = BASE, BASE + f" {ARM['name']}=" + ARM["value"], BASE.replace("piano-gpu=2", "")
        code, out = run(tmp, "clean.json", clean)
        check("the daily line as approved passes", code == 0, out)
        check("an absent forbidden name is only noted", f"{ARM['name']}=" not in out or "note" in out, out)

        code, out = run(tmp, "arm.json", arm, spec_with(tmp, "block-spec.json", severity=None))
        check("a diagnostic arm that rode along is refused", code == 1, out)
        check("the refusal names the arm", ARM["name"] in out and "ARM" in out, out)
        check("the refusal says which round it came from", ARM["why"] in out, out)

        code, out = run(tmp, "arm-cost.json", arm, spec_with(tmp, "cost-spec.json", severity="cost"))
        check("an accepted cost is named instead of refusing the record",
              code == 0 and "carried cost: " + ARM["name"] + "=" + ARM["value"] in out, out)
        code, out = run(tmp, "clean-cost.json", clean, spec_with(tmp, "cost-spec.json", severity="cost"))
        check("a line that does not carry it is not charged for it", code == 0 and "carried cost" not in out, out)

        any_spec = json.loads(json.dumps(SPEC))
        any_spec["forbidden"].append({"name": "piano-reset-after", "value": "any",
                                      "why": "a restart timer is a timer at any length"})
        any_path = pathlib.Path(tmp) / "any-spec.json"
        any_path.write_text(json.dumps(any_spec), encoding="utf-8")
        code, out = run(tmp, "timer.json", BASE + " piano-reset-after=1200 piano-reset-to=bootloader", any_path)
        check("a forbidden name at any value is refused",
              code == 1 and "ARM" in out and "carried:1200" in out, out)
        code, out = run(tmp, "timer240.json", BASE + " piano-reset-after=240", any_path)
        check("and so is the next length the following round inherits",
              code == 1 and "carried:240" in out, out)
        code, out = run(tmp, "notimer.json", BASE + " piano-reset-to=bootloader", any_path)
        check("the name left out of the line is what a daily record looks like",
              code == 0 and "piano-reset-after=must be unset" in out, out)

        code, out = run(tmp, "dropped.json", dropped)
        check("a required knob that a rebuild dropped is still refused", code == 1 and "MISSING" in out, out)
    print("FAILURES: " + ", ".join(failures) if failures else "daily argument gate: all checks passed")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
