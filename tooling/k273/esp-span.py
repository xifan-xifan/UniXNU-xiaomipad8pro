#!/usr/bin/env python3
"""Cut an ESP image down to the span that a fastboot write can carry, and name the rest of it.

    python3 tooling/k273/esp-span.py out/persistent/ul129-dailytimer.img [--out FILE] [--block 4096] [--limit BYTES]

The ESP of the unit is 1 GiB and the whole of it is stored in the image, but everything the loader reads sits in the
first few hundred MiB: measured on ul127-noinject and ul129-dailytimer the last non-zero 4 KiB block ends at
265797632 bytes, and the remaining 783 MiB is zeros. That matters because of what `fastboot flash` does to a file that
does not fit the download buffer. Measured on the unit on 2026-12-06 with the board in ABL fastboot:

    fastboot flash esp ul129-dailytimer.img   -> Sending sparse esp 1/1 (196069 KB), Writing esp OKAY [0.17 s]
    fastboot flash:raw esp ul129-espspan.img  -> creating boot image - 265799680 bytes (the span plus a 2048 B header)

The first hands ABL a sparse stream instead of the ESP, and a sparse stream onto a raw partition is only correct where
the image and the medium already agree about the zeros; the second shifts every byte by a boot image header. Neither
boots. A span under the limit is sent as itself: `Sending esp (259568 KB)` of raw bytes, no conversion, no header.

So write the span, and let the erase put the zeros: `fastboot erase esp` leaves the partition reading zero, which is
what the image holds beyond the span anyway. Exit is 0 when the span fits the limit, 2 when it does not (that image
needs the maintenance image, which writes with dd and is not this path's business), 1 on a missing file.
"""
import hashlib, pathlib, sys

DEFAULT_LIMIT = 805306368  # ABL getvar max-download-size on piano, 2026-12-06


def last_used(path, block):
    """Bytes from the start of the image through the last block that is not all zeros."""
    size = path.stat().st_size
    used = 0
    with path.open("rb") as handle:
        for offset in range(0, size, block):
            if handle.read(block).strip(b"\x00"):
                used = offset + block
    return size, min(used, size)


def main(argv):
    paths = [a for a in argv if not a.startswith("-")]
    if not paths:
        print(__doc__.strip().splitlines()[2])
        return 2
    path = pathlib.Path(paths[0])
    if not path.is_file():
        print("missing", path)
        return 1
    block = _opt(argv, "--block", 4096)
    limit = _opt(argv, "--limit", DEFAULT_LIMIT)
    size, span = last_used(path, block)
    digest = hashlib.sha256(path.open("rb").read(span)).hexdigest()
    print("%s: image %d B, span %d B (%.1f MiB), beyond it all zero in %d B blocks"
          % (path, size, span, span / 1048576, block))
    print("span sha256 %s" % digest)
    out = _opt(argv, "--out", None)
    if out:
        target = pathlib.Path(out)
        with path.open("rb") as src, target.open("wb") as dst:
            dst.write(src.read(span))
        print("wrote %s" % target)
    if span > limit:
        print("span is larger than the %d B download buffer: fastboot will re-encode it, and ABL will not boot what it stores" % limit)
        return 2
    print("span fits the download buffer, so fastboot sends it as it is")
    return 0


def _opt(argv, name, default):
    if name in argv:
        value = argv[argv.index(name) + 1]
        return value if not isinstance(default, int) else int(value, 0)
    return default


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
