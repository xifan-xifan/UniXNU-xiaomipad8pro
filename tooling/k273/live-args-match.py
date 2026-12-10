#!/usr/bin/env python3
"""Say whether the boot arguments the board is running are the line the ESP record claims it built.

    python3 tooling/k273/live-args-match.py out/persistent/ul129-dailytimer.json logs/live-args.txt

The ESP builder inherits the previous ESP, so a round can write an image, boot, and still be looking at the arguments of
the ESP that was installed before it. The hash proves the bytes that went out; nothing but the running kernel proves
which ESP answered. Measured on the unit on 2026-12-06 with ul129-dailytimer written through fastboot: the record's
`macos` line is 726 characters and `kern.bootargs` is 1014, and the extra 288 characters after it are the driver words
the ADT adds (piano-gpu, piano-touch, piano-wifi and friends). So the record's line has to be a prefix of the live
arguments, and what follows it is reported rather than demanded.

kern.bootargs is the legacy view and is clipped at 1024 bytes by design (k27 0066's PE_boot_args_clip), while a kext reads
the merged 4096-byte line through PE_parse_boot_argn. A round that wants the ADT tail graded against what the drivers can
actually see appends a second line `merged: <kern.piano_bootargs>`; words beyond the clip are then reported as beyond the
clip rather than as lost.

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
    raw = live_path.read_text(encoding="utf-8", errors="replace").strip()
    lines = raw.splitlines()
    # A round may hand over the merged line as well (kern.piano_bootargs, k27 0076). The legacy kern.bootargs is clipped to
    # 1024 bytes by design (0066's PE_boot_args_clip); it is not what a kext's PE_parse_boot_argn reads.
    merged = ""
    for line in lines:
        if line.startswith("merged:"):
            merged = line[len("merged:"):].strip()
    live = lines[0].strip()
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
        seen = set(live.split()) | set(merged.split())
        if merged:
            print("  merged kern.piano_bootargs: %d chars" % len(merged))
        live_words = seen
        missing = [w for w in tail if w not in live_words]
        clipped = [w for w in tail if w not in set(live.split())]
        if clipped and merged:
            print("  beyond the legacy clip: %d of the %d ADT-tail words are absent from kern.bootargs and present in the"
                  " merged line, so the kexts read them" % (len(clipped), len(tail)))
        if missing:
            print("  ABSENT: %d of the %d ADT-tail words are in neither view, so no post-merge reader can see them: %s"
                  % (len(missing), len(tail), " ".join(missing)))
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
