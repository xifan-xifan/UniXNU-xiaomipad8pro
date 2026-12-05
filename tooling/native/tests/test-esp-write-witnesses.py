#!/usr/bin/env python3
"""Host tests for the two witnesses a fastboot ESP write needs (tooling/k273/esp-span.py, live-args-match.py).

    python3 tooling/native/tests/test-esp-write-witnesses.py

Both run against a scratch directory: a synthetic ESP whose used region and zero tail are known, and a record whose
entry line the board either starts with or does not. Neither tool is allowed to call a board, so everything they can
get wrong has to show up here.
"""
import importlib.util, json, pathlib, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parents[3]


def load(name, rel):
    spec = importlib.util.spec_from_file_location(name, ROOT / rel)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main():
    span = load("esp_span", "tooling/k273/esp-span.py")
    live = load("live_args_match", "tooling/k273/live-args-match.py")
    block = 4096
    with tempfile.TemporaryDirectory() as tmp:
        t = pathlib.Path(tmp)
        image = t / "esp.img"                      # three used blocks, then nothing but zeros
        with image.open("wb") as handle:
            handle.write(b"\x5a" * (block * 3))
            handle.write(b"\x00" * (block * 900))
        assert span.last_used(image, block) == (image.stat().st_size, block * 3), span.last_used(image, block)
        far = t / "far.img"                        # and one image where the used region runs to the last block
        with far.open("wb") as handle:
            handle.write(b"\x00" * (block - 8) + b"\x07" + b"\x00" * 7)
            handle.write(b"\x00" * (block * 40))
            handle.write(b"\x00" * (block - 1) + b"\x01")
        assert span.last_used(far, block)[1] == far.stat().st_size, "a byte in the last block is used space"
        allzero = t / "zero.img"
        allzero.write_bytes(b"\x00" * (block * 5))
        assert span.last_used(allzero, block)[1] == 0, "an empty ESP has no span, and a zero-byte write is not our problem here"
        assert span.main([str(image), "--out", str(t / "span.img"), "--limit", str(block * 3)]) == 0
        assert (t / "span.img").stat().st_size == block * 3
        assert span.main([str(image), "--limit", str(block * 2)]) == 2, "a span over the download buffer must not be sent"
        assert span.main([str(t / "missing.img")]) == 1

        record = t / "esp.json"
        record.write_text(json.dumps({"default": "macos", "cmdlines": {"macos": "a=1 b=2 piano-reset-to=bootloader"}}), encoding="utf-8")
        agreed = t / "live.txt"
        agreed.write_text("a=1 b=2 piano-reset-to=bootloader piano-gpu=2 piano-touch=2\n", encoding="utf-8")
        assert live.main([str(record), str(agreed)]) == 0, "the ADT words after the record line are reported, not demanded"
        dropped = t / "dropped.txt"
        dropped.write_text("a=1 b=2 piano-boot-args=macos piano-gpu=2\n", encoding="utf-8")
        assert live.main([str(record), str(dropped)]) == 3, "a dropped argument must show as a difference, not a prefix miss"
        older = t / "older.txt"
        older.write_text("a=1 b=2 piano-reset-after=1200 piano-reset-to=bootloader\n", encoding="utf-8")
        assert live.main([str(record), str(older)]) == 3
        empty = t / "empty.txt"
        empty.write_text("\n", encoding="utf-8")
        assert live.main([str(record), str(empty)]) == 1
    print("esp-span and live-args-match: %d checks pass" % 9)
    return 0


if __name__ == "__main__":
    sys.exit(main())
