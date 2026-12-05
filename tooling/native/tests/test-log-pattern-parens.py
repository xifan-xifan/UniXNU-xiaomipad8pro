r"""Every acceptance row is a regular expression matched against text another script printed, so a parenthesis that belongs to
the printed sentence has to be escaped in the reader. On 2026-12-05 the row `the fullscreen churn keeps its frames on the flip
path` was written as `flip-lossless A/B (rate):`, which reads as a group: it could never match, and a row that can never match
reads `missing` forever, which is how an acceptance table quietly stops being one. This scans the readers for that shape, and
plants the original bug so the scan cannot rot into a vacuous green.

    python3 tooling/native/tests/test-log-pattern-parens.py
"""
import io, os, re, glob

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
PS1 = sorted(glob.glob("tooling/**/*.ps1", recursive=True))
corpus = "".join(io.open(p, encoding="utf-8", errors="ignore").read() for p in PS1)

# What some tool emits inside parentheses: the text a reader has to match, so the parenthesis is data, not syntax.
EMITTED = set()
for m in re.finditer(r"'([^'\n]{6,})'", corpus):
    for g in re.finditer(r"\(([A-Za-z][A-Za-z0-9 .:%_+-]{2,})\)", m.group(1)):
        if "|" not in g.group(1):
            EMITTED.add(g.group(1))

GROUP = re.compile(r"\(([A-Za-z][A-Za-z0-9 .:%_+-]{2,})\)")
ARG_PATTERN = re.compile(r"-Pattern\s+'([^']+)'", re.I)      # -Pattern 'x'
ARG_MATCH = re.compile(r" -match\s+'([^']+)'", re.I)         # $x -match 'x'
GRAB_LINE = re.compile(r"Grab(?:Files)?\s*\(")               # GrabFiles <filter> <pattern>: the pattern is last


def patterns_of(line):
    """The strings PowerShell would compile as a regular expression on this line."""
    out = ARG_PATTERN.findall(line) + ARG_MATCH.findall(line)
    if GRAB_LINE.search(line) and "Select-String" not in line:
        quoted = re.findall(r"'([^']{6,})'", line)
        if quoted:
            out.append(quoted[-1])
    return out


def scan(items):
    bad = []
    for name, text in items:
        for n, line in enumerate(text.split("\n"), 1):
            for pat in patterns_of(line):
                for g in GROUP.finditer(pat):
                    if "|" in g.group(1):
                        continue                       # an alternation is a branch, and branches are why the group is there
                    if g.group(1) in EMITTED:
                        bad.append((name, n, pat, g.group(1)))
    return bad


failures = []
for p in PS1:
    for name, n, pat, word in scan([(p, io.open(p, encoding="utf-8", errors="ignore").read())]):
        failures.append("%s:%d: pattern %r matches %r without the parenthesis some script prints" % (name, n, pat, word))

# Plant the original bug: the same line, escapes removed. A scanner that misses this has no right to be green.
planted = []
for p in PS1:
    for line in io.open(p, encoding="utf-8", errors="ignore").read().split("\n"):
        if "flip-lossless A/B" in line and "GrabFiles" in line:
            planted.append((p + " (planted)", line.replace(chr(92), "")))
if not planted:
    failures.append("no flip-lossless GrabFiles line to plant into, so the self-check proves nothing")
elif not scan(planted):
    failures.append("the scanner missed the planted (rate) bug, so its green means nothing")

if failures:
    print("FAILURES:")
    for f in failures:
        print("  " + f)
    raise SystemExit(1)
print("log-pattern parenthesis: all checks passed (%d scripts, %d parenthesised phrases some script prints)"
      % (len(PS1), len(EMITTED)))
