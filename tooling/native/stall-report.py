#!/usr/bin/env python3
"""Turn a kernel shutdown-stall report into a readable, symbolicated stack report.

The tablet writes /Library/Logs/DiagnosticReports/shutdown_stall-*.txt as a text wrapper around the spindump binary
format (a header line, then base64). macOS reads that with `spindump -i`, which is the only supported reader, so this
script runs on the Mac and does the two steps a person would otherwise do by hand:

    python3 tooling/native/stall-report.py logs/shutdown_stall-093836.txt <kernel.macho> [-o out.txt]

<kernel.macho> is the kernel the *stalled boot* ran, chosen by the UUID the report prints for kernel_task. The kernels
this project builds (out/k273/k27-tree/out/k27/kernel-k273-<patch>-s0001-native.macho) carry a full symbol table, but
its nlist values are not plain link addresses: each is the low 24 bits of the address, the region nibble and a page
shift packed together (decode() below, checked against _machine_idle, _assert_wait and _thread_block: the addresses the
report prints land inside the decoded symbols they belong to). Without that decode every atos/nm read of the file
resolves to a data symbol, which is how a stall report came to be filed as "No samples".
"""
import argparse
import base64
import bisect
import re
import struct
import subprocess
import sys


def unpack_report(path):
    """Return (report_text, kernel_task_uuid) from the text wrapper spindump writes at shutdown."""
    lines = open(path, errors="replace").read().splitlines()
    hits = [i for i, line in enumerate(lines[:12]) if "Spindump binary format" in line]
    if not hits:
        raise SystemExit("%s is not a spindump text wrapper (no 'Spindump binary format' line)" % path)
    blob = base64.b64decode("".join(l.strip() for l in lines[hits[0] + 1:]) + "=" * (-len("".join(lines[hits[0] + 1:])) % 4))
    out = subprocess.run(["spindump", "-i", path], capture_output=True, text=True)
    # spindump writes to /tmp/spindump.txt unless -o is given, and prints only a one-line confirmation.
    text = out.stdout if len(out.stdout) > 200 else open("/tmp/spindump.txt", errors="replace").read()
    uuid = re.search(r"Process:\s+kernel_task \[0\]\s*\nUUID:\s+([0-9A-F-]+)", text)
    return text, (uuid.group(1) if uuid else None)


def decode_symbol(value):
    """A k27 kernel nlist value is (region nibble << 32) | (address without its region byte) << 8."""
    region = (value >> 32) & 0xF
    low = (value & 0xFFFFFFFF) >> 8
    return 0xFFFFFFF000000000 + (region << 24) + low


def kernel_symbols(path):
    data = open(path, "rb").read()
    ncmds = struct.unpack_from("<I", data, 16)[0]
    off, symtab = 32, None
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, off)
        if cmd == 0x2:                                  # LC_SYMTAB
            symtab = struct.unpack_from("<IIII", data, off + 8)
        off += size
    if not symtab:
        raise SystemExit("%s has no LC_SYMTAB" % path)
    symoff, nsyms, stroff, strsize = symtab
    strings = data[stroff:stroff + strsize]
    syms = []
    for i in range(nsyms):
        rec = symoff + i * 16
        strx, ntype, _sect, _desc, value = struct.unpack_from("<IBBBQ", data, rec)
        if ntype & 0xE0 or (ntype & 0x0E) not in (0x0E, 0x04):    # stabs and undefined are no use here
            continue
        name = strings[strx:strings.index(b"\0", strx)].decode("latin1")
        addr = decode_symbol(value)
        if 0xFFFFFFF007000000 <= addr <= 0xFFFFFFF00D000000 and name.startswith("_"):
            syms.append((addr, name))
    syms.sort()
    seen, out = None, []
    for addr, name in syms:                            # the table repeats every symbol as N_SECT and N_PSEQ
        if addr != seen:
            out.append((addr, name))
            seen = addr
    return out


def symbolicate(text, uuid, syms):
    addrs = sorted({int(m.group(2), 16) for m in re.finditer(re.escape("??? (<" + uuid + "> + ") + r"(\d+)\) \[(0x[0-9a-f]+)\]", text)})
    values = [a for a, n in syms]

    def name(addr):
        i = bisect.bisect_right(values, addr) - 1
        return "%s+0x%x" % (syms[i][1], addr - syms[i][0]) if i >= 0 else hex(addr)

    table = {a: name(a) for a in addrs}
    ann = re.sub(re.escape("??? (<" + uuid + "> + ") + r"(\d+)\) \[(0x[0-9a-f]+)\]",
                 lambda m: table[int(m.group(2), 16)], text)
    return ann, table


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("report", help="the shutdown_stall-*.txt / .spin wrapper as the tablet wrote it")
    ap.add_argument("kernel", help="the kernel Mach-O this boot ran, matching the report's kernel_task UUID")
    ap.add_argument("-o", "--out", default="", help="where to write the annotated report (default <report>.annot.txt)")
    args = ap.parse_args()

    text, uuid = unpack_report(args.report)
    if not uuid:
        raise SystemExit("no kernel_task UUID in the report; it is not a kernel stackshot")
    syms = kernel_symbols(args.kernel)
    import subprocess as sp
    uuid_bin = sp.run(["xcrun", "dwarfdump", "--uuid", args.kernel], capture_output=True, text=True).stdout
    note = "" if (uuid in uuid_bin) else "  (note: this kernel's UUID is %s, the report booted %s)" % (
        re.search(r"UUID: ([0-9A-F-]+)", uuid_bin).group(1) if uuid_bin else "?", uuid)
    ann, table = symbolicate(text, uuid, syms)
    out = args.out or (args.report + ".annot.txt")
    open(out, "w").write(ann)
    un = sum(1 for v in table.values() if v.startswith("0x"))
    print("kernel_task %s, %d kernel frames, %d unresolved, %d decoded symbols%s" % (uuid, len(table), un, len(syms), note))
    print("annotated report: %s" % out)


if __name__ == "__main__":
    sys.exit(main())
