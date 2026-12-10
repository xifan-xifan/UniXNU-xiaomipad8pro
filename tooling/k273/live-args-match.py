#!/usr/bin/env python3
"""Say whether the boot arguments the board is running are the line the ESP record claims it built.

    python3 tooling/k273/live-args-match.py out/persistent/ul129-dailytimer.json logs/live-args.txt

The ESP builder inherits the previous ESP, so a round can write an image, boot, and still be looking at the arguments of
the ESP that was installed before it. The hash proves the bytes that went out; nothing but the running kernel proves
which ESP answered. Measured on the unit on 2026-12-06 with ul129-dailytimer written through fastboot: the record's
`macos` line is 726 characters and `kern.bootargs` is 1014, and the extra 288 characters after it are the driver words
the ADT adds (piano-gpu, piano-touch, piano-wifi and friends). So the record's line has to be a prefix of the live
arguments, and what follows it is reported rather than demanded.

Exit 0 means the board starts with the record's line, 3 means it does not (and the first place they part is named), 1
means an input is missing or empty.
"""
import json, pathlib, sys


def record_line(record):
    entry = record.get("default", "macos")
    return record["cmdlines"].get(entry, ""), entry


def main(argv):
    paths = [a for a in argv if not a.startswith("-")]
    if len(paths) < 2:
        print(__doc__.strip().splitlines()[2])
        return 2
    record_path, live_path = pathlib.Path(paths[0]), pathlib.Path(paths[1])
    if not record_path.is_file() or not live_path.is_file():
        print("missing input:", str(record_path) if not record_path.is_file() else str(live_path))
        return 1
    record = json.loads(record_path.read_text(encoding="utf-8"))
    wanted, entry = record_line(record)
    live = live_path.read_text(encoding="utf-8", errors="replace").strip()
    if not wanted or not live:
        print("empty side: record %d chars, live %d chars" % (len(wanted), len(live)))
        return 1
    print("record entry %s: %d chars; live kern.bootargs: %d chars" % (entry, len(wanted), len(live)))
    if live.startswith(wanted):
        extra = live[len(wanted):].strip()
        print("MATCH: the board is running the arguments this record built")
        print("  beyond the record (%d chars, the ADT adds these): %s" % (len(extra), extra if extra else "(nothing)"))
        # The prefix only proves the loader line landed. A word put in the ADT tail reaches a driver only while the
        # merged line still fits the kernel copy: measured 2026-12-11 on ul229-defer0, whose record tail is 1128 bytes
        # and whose kern.bootargs stops at 1016, 43 of the 56 tail words - among them the native-gop-display-defer=0
        # this record added - are not in the live arguments. The same trap made ul228-vblrun a copy of the installed
        # set under a different hash. So the tail is graded here, and a word this record meant to add is a failure.
        split = record.get("boot_args_split") or {}
        tail = (split.get("tail") or "").split()
        live_words = set(live.split())
        missing = [w for w in tail if w not in live_words]
        if missing:
            print("  TRUNCATED: the live line stops at %d bytes, so %d of the %d ADT-tail words reach no driver: %s"
                  % (len(live), len(missing), len(tail), " ".join(missing)))
        lost = [w for w in ((record.get("arg_edits") or {}).get("add") or []) if w not in live_words]
        if lost:
            print("MISSING: the board is not running words this record added: %s" % " ".join(lost))
            return 3
        return 0
    keep = 0
    while keep < min(len(wanted), len(live)) and wanted[keep] == live[keep]:
        keep += 1
    print("DIFFER: they agree to character %d and then part" % keep)
    print("  record: %s" % wanted[keep:keep + 120])
    print("  board:  %s" % live[keep:keep + 120])
    return 3


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
