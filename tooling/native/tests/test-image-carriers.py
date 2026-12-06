#!/usr/bin/env python3
"""Grade the image-carrier checker without a board and without a real ESP.

    python tooling/native/tests/test-image-carriers.py

Three things have to stay true for the gate to be worth anything: the scanner has to find a needle that straddles a chunk
boundary and must not count it twice; removing a fix has to turn its row MISSING with a non-zero exit, or the gate would
pass any image; and a fix registered as a board-side carrier but never as an image-side one is the drift that let a guard
- less build walk onto the unit unnoticed, so the two catalogues are pinned against each other, and the writer is pinned to
actually call the checker.
"""
import importlib.util, json, pathlib, re, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parents[3]
CHECKER = ROOT / "tooling" / "k273" / "check-image-carriers.py"
SPEC = json.loads((ROOT / "configs" / "image-carriers.json").read_text(encoding="utf-8"))
REQUIRED = SPEC.get("required", [])
FAILED = []


def check(name, ok, detail=""):
    print(("ok   " if ok else "FAIL ") + name + ((" | " + detail) if detail and not ok else ""))
    if not ok:
        FAILED.append(name)


def run(args, cwd):
    out = subprocess.run([sys.executable, str(CHECKER)] + [str(a) for a in args], capture_output=True, text=True, cwd=str(cwd))
    return out.returncode, (out.stdout + out.stderr)


spec = importlib.util.spec_from_file_location("image_carriers", CHECKER)
image_carriers = importlib.util.module_from_spec(spec)
spec.loader.exec_module(image_carriers)

# The scanner, at a chunk size where a needle cannot fit inside one read: the overlap is what makes a straddle findable and
# counted_until is what stops the same hit from being reported twice.
saved_chunk = image_carriers.CHUNK
try:
    image_carriers.CHUNK = 16
    with tempfile.TemporaryDirectory() as td:
        tmp = pathlib.Path(td)
        needle = "quiet holds"
        data = b"x" * 11 + needle.encode() + b"y" * 40 + needle.encode() + b"z" * 5
        fixture = tmp / "straddle.bin"
        fixture.write_bytes(data)
        found = image_carriers.scan(fixture, [needle])
        count, offset = found[needle]
        check("a straddling needle is found once, not twice", count == 2 and offset == 11,
              "count=" + str(count) + " first=" + str(offset))

        # The whole catalogue through the real CLI, over a fixture that carries everything it asks for.
        good = tmp / "good.img"
        good.write_bytes(b"\x00" * 100 + b"".join(e["needle"].encode() + b"\x00" * 13 for e in REQUIRED))
        code, out = run([good, "--only", "audio-guard-verdict"], tmp)
        check("--only grades one entry", code == 0 and out.count("image carrier ") == 1, out.strip()[:160])

        catalogue = tmp / "catalogue.json"
        catalogue.write_text(json.dumps(SPEC), encoding="utf-8")
        full = tmp / "full.img"
        full.write_bytes(b"\x00" * 7 + b"".join((e["needle"].encode() + b"\x00" * 19) for e in
                                                REQUIRED + SPEC.get("reported", [])))
        code, out = run([full, "--catalogue", catalogue], tmp)
        check("a complete image exits 0", code == 0, out.strip()[:160])

        # Mutation: each required fix, removed one at a time, has to be named MISSING and change the exit.
        for entry in REQUIRED:
            others = [e for e in REQUIRED + SPEC.get("reported", []) if e["id"] != entry["id"]]
            mutated = tmp / ("mut-" + entry["id"] + ".img")
            mutated.write_bytes(b"\x00" * 9 + b"".join((e["needle"].encode() + b"\x00" * 21) for e in others))
            code, out = run([mutated, "--catalogue", catalogue], tmp)
            named = ("image carrier " + entry["id"] + ": MISSING") in out
            check("removing " + entry["id"] + " is refused", code == 3 and named, "exit=" + str(code) + " " + out.strip()[:160])

        code, out = run([tmp / "nope.img"], tmp)
        check("a missing file is READ FAILED, not a pass", code == 3 and "READ FAILED" in out, out.strip()[:120])
finally:
    image_carriers.CHUNK = saved_chunk

# Drift gate: the board-side catalogue and the image-side catalogue name the same fixes.
ps = (ROOT / "tooling" / "native" / "set-carriers.ps1").read_text(encoding="utf-8")
board_ids = set(re.findall(r"id = '([a-z0-9-]+)'", ps))
image_ids = {e["id"] for e in REQUIRED + SPEC.get("reported", [])}
check("every board-side carrier has an image-side needle", board_ids and board_ids <= image_ids,
      "missing from configs/image-carriers.json: " + ", ".join(sorted(board_ids - image_ids)))
# Some ids name a line that only prints when its defect happens, so a healthy boot cannot be asked about them and a board
# carrier would cry wolf: for those the bytes are the proof, and they are exempt by name. Four belong to a restart (the console
# reset's watchdog door, reboot_kernel's arm line, the door's kernel-side reason write, and the panic reset that only fires when
# a restart is panicking), one to a stalled ADC (the stall line only prints once the loop has been quiet for three periods, and
# the acceptance row reads the captures for it). A required daily fix may never be exempt, and that is graded here too.
restart_only = {"restart-arm-trace", "console-reset-door", "kernel-writer-door", "panic-reset-during-restart"}
silent_until_needed = {"adc-stall-line"}
exempt = restart_only | silent_until_needed
check("no image-side id the board never grades", image_ids - board_ids <= exempt,
      "unknown to set-carriers.ps1: " + ", ".join(sorted(image_ids - board_ids - exempt)))
check("a daily fix is never exempt from the board", not exempt & {e["id"] for e in REQUIRED},
      "required ids exempted from the board catalogue: " + ", ".join(sorted(exempt & {e["id"] for e in REQUIRED})))

# The gate has to be wired into the only path that writes an ESP, or it is documentation.
writer = (ROOT / "tooling" / "native" / "esp-write-round.ps1").read_text(encoding="utf-8")
check("esp-write-round runs the checker before it writes", "check-image-carriers.py" in writer)

print("FAILURES: " + (", ".join(FAILED) if FAILED else "none"))
sys.exit(1 if FAILED else 0)
