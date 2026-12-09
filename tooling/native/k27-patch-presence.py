#!/usr/bin/env python3
"""Check which patches/k27 are actually present in a prepared k27 source tree.

Each patch contributes added file names (checked as paths) and identifiers that only that patch
adds (checked as grep). A patch reads MISSING when none of its candidates are in the tree,
OK when every added file is there and at least one unique identifier is found.
"""
import os, re, sys, glob

tree = sys.argv[1] if len(sys.argv) > 1 else "out/k273/k27-tree/out/k27/xnu"
pat = sorted(glob.glob("patches/k27/0*.patch"))
IDENT = re.compile(r"\b(piano_[A-Za-z0-9_]{5,}|PIANO_[A-Z0-9_]{4,})\b")

def added_lines(path):
    with open(path, "r", errors="replace") as fh:
        for line in fh:
            if line.startswith("+") and not line.startswith("+++"):
                yield line[1:]

def added_files(path):
    out = []
    with open(path, "r", errors="replace") as fh:
        for line in fh:
            m = re.match(r"diff --git a/\S+ b/(\S+)", line)
            if m:
                out.append(m.group(1))
    return out

# Identifiers unique to one patch, so a shared helper does not mask a missing patch.
own = {}
for p in pat:
    own[p] = set()
    for line in added_lines(p):
        own[p].update(IDENT.findall(line))
shared = {}
for p in pat:
    for name in own[p]:
        shared.setdefault(name, []).append(p)

cache = {}
def present(sym):
    if sym in cache:
        return cache[sym]
    hit = False
    for root, dirs, files in os.walk(tree):
        dirs[:] = [d for d in dirs if d not in (".git", "build")]
        for f in files:
            if not f.endswith((".c", ".h", ".m", ".cpp", ".S", ".s")):
                continue
            fp = os.path.join(root, f)
            try:
                with open(fp, "rb") as fh:
                    if sym.encode() in fh.read():
                        hit = True
                        break
            except OSError:
                pass
        if hit:
            break
    cache[sym] = hit
    return hit

rows = []
for p in pat:
    num = os.path.basename(p)[:4]
    uniq = sorted(n for n in own[p] if len(shared.get(n, [])) == 1)
    files = added_files(p)
    missing_files = [f for f in files if not os.path.exists(os.path.join(tree, f))]
    probes = (uniq or sorted(own[p]))[:4]
    hits = [n for n in probes if present(n)]
    if probes and not hits:
        verdict = "MISSING"
    elif missing_files:
        verdict = "PARTIAL"
    else:
        verdict = "OK"
    detail = ",".join(os.path.basename(f) for f in missing_files[:2]) or (hits[0] if hits else "")
    rows.append((num, verdict, detail[:44]))

for num, verdict, detail in rows:
    if verdict != "OK":
        print(f"{num} {verdict:7} {detail}")
print(f"total {len(rows)}: " + " ".join(f"{v}={sum(1 for r in rows if r[1]==v)}" for v in ("OK", "PARTIAL", "MISSING")))
