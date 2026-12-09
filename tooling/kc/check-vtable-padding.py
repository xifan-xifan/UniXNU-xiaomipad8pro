#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (c) 2026, Leo Zhang. All rights reserved.
"""Fail when a staged kext header set reserves vtable slots that the pinned base collection already implements.

Why (2026-12-10): a native kext is compiled against the host's Kernel.framework headers and linked against
out/inputs/k273/kc/kc273-mac17j.bin. Apple moves a family's reserved slots into real methods without waiting for the
SDK, so a header one OS release behind still declares a slot with OSMetaClassDeclareReservedUnused while the base's
class already answers there. The derived kext's vtable then names a thunk that does not exist, which surfaced as
"unresolved symbol __ZN19IONetworkController29_RESERVEDIONetworkController5Ev" after ten kexts had linked, about
twenty minutes into the collection build; a kext that never calls one of those methods would have linked with a wrong
entry and called reservedCalled() at run time. Both sides are readable here in seconds, so they are compared first.

    check-vtable-padding.py --kc <base.kc> --headers <K27_KEXT_HEADERS> [--xnu-iokit <dir>] [--kext-dir <dir>]

Every base class named by a kext descriptor is checked: the header set's reserved-unused indices must all be inside
the base class's own padding band. A class the base does not carry is reported and skipped.
"""

import argparse
import json
import re
import sys
from pathlib import Path

from fileset_kc import Kernelcache
from kc_vtable import Vtables

UNUSED = "OSMetaClassDeclareReservedUnused"
USED = "OSMetaClassDeclareReservedUsed"

# The staged sets the native kexts actually compile against, the same list tooling/kernel/build-kernel.py hashes.
KEXT_PRODUCTS = ("inc-hid", "inc-net-piano", "inc-gfx", "storage-abi/include")


def header_parents(roots):
    """class -> parent, read from the staged headers (class X : public Y), to walk what a kext really inherits."""
    parents = {}
    for root in roots:
        if not root.is_dir():
            continue
        for path in sorted(root.rglob("*.h")):
            try:
                text = path.read_text(encoding="utf-8", errors="ignore")
            except OSError:
                continue
            for match in re.finditer(r"class\s+(\w+)[^;{]*:\s*public\s+(\w+)", text):
                parents.setdefault(match.group(1), match.group(2))
    return parents


def header_reserved(roots, classes):
    """class -> {slot: the header that reserves it}, over every header under the roots.

    A private SPI header declares one slot twice, a real method in the #ifdef __PRIVATE_SPI__ branch and padding
    in the #else, and these kexts compile the private branch: within a header, a slot Used anywhere is a method.
    That reading is per file, because two staged copies of a family can disagree and then the include order
    decides silently: PianoDwc3 passes inc-hid before inc-net-piano, and a 27.2 IONetworkController.h left in
    inc-hid handed it padding for the four slots the 27.3 base answers with real methods. A slot that any staged
    copy reserves is checked, so the duplicate has to be refreshed or removed rather than out-ordered.
    """
    found = {name: {} for name in classes}
    for root in roots:
        if not root.is_dir():
            continue
        for path in sorted(root.rglob("*.h")):
            try:
                text = path.read_text(encoding="utf-8", errors="ignore")
            except OSError:
                continue
            if UNUSED not in text:
                continue
            for name in classes:
                used = {int(m.group(1)) for m in re.finditer(rf"{USED}\(\s*{name}\s*,\s*(\d+)\s*\)", text)}
                for match in re.finditer(rf"{UNUSED}\(\s*{name}\s*,\s*(\d+)\s*\)", text):
                    slot = int(match.group(1))
                    if slot not in used:
                        found[name].setdefault(slot, path)
    return found


def main():
    here = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[2])
    parser.add_argument("--kc", type=Path, required=True, help="the base collection the kexts link against")
    parser.add_argument("--headers", type=Path, required=True, help="K27_KEXT_HEADERS: inc-hid, inc-net-piano, inc-gfx, storage-abi")
    parser.add_argument("--xnu-iokit", type=Path, help="the build's xnu/iokit, where IOMobileFramebuffer's headers live")
    parser.add_argument("--kext-dir", type=Path, default=here.parent.parent / "tooling/k27/kext")
    args = parser.parse_args()

    classes = set()
    for path in sorted(args.kext_dir.glob("*.json")):
        base = json.loads(path.read_text(encoding="utf-8")).get("vtable", {}).get("base")
        if base:
            classes.add(base)
    if not classes:
        parser.exit(1, f"{args.kext_dir}: no descriptor declares a vtable base class\n")

    table = Vtables(Kernelcache(args.kc.read_bytes()))
    # Only the four staged sets are read, so a stale copy that sits under the root but is not one of them (an old
    # out/x12377 staging tree was) cannot answer for the headers the compile actually uses.
    roots = [args.headers] + ([args.xnu_iokit] if args.xnu_iokit else [])
    products = [args.headers / name for name in KEXT_PRODUCTS if (args.headers / name).is_dir()]
    if products:
        roots = products + ([args.xnu_iokit] if args.xnu_iokit else [])
    # A kext descriptor names the class it derives from, but the padding of every class above it is inherited too, so
    # the chain is walked through the headers: IONetworkController is not a descriptor's base and was the one that disagreed.
    parents = header_parents(roots)
    for name in list(classes):
        while name in parents and parents[name] not in classes:
            name = parents[name]
            classes.add(name)
    reserved = header_reserved(roots, sorted(classes))
    bad = []
    for name in sorted(classes):
        try:
            _, slots = table.raw(name)
        except (KeyError, ValueError) as error:
            print(f"skip {name}: the base collection does not carry it ({error})")
            continue
        band = [int(m.group(1)) for address, _ in slots if address for m in
                [re.search(rf"_RESERVED{name}(\d+)Ev", table.symbol_at(address) or "")] if m]
        low, high = (min(band), max(band)) if band else (None, None)
        offenders = sorted(slot for slot in reserved[name] if low is None or slot < low or slot > high)
        head = f"{name}: base pads {low}..{high} of {len(slots)} slots" if band else f"{name}: base has no padding"
        if not offenders:
            print(f"ok   {head}, header reserves {len(reserved[name])}")
            continue
        first = reserved[name][offenders[0]]
        bad.append((name, offenders, first))
        print(f"FAIL {head}, but {first} reserves {' '.join(str(i) for i in offenders)}")

    if bad:
        sys.exit(f"{len(bad)} class(es) reserved too low: the header set is older than {args.kc.name}. "
                 "Take IOKit's headers from the OS the base collection came from; padding also moves what a derived "
                 "class inherits, so the objects have to be rebuilt, not relinked.")
    print(f"{len(classes)} base classes match {args.kc.name}")


if __name__ == "__main__":
    main()
