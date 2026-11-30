#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-2-Clause-Patent
# One verdict table for every self-contained host test. These tests read this repository (and the pins it names) and grade
# source, policy, packaging, ESP layout and on-host algorithms; none of them needs the tablet or a built kernel. Tests that do
# need a build product report their own SKIP and stay listed here, because the point of the script is that nothing is quietly
# left out of a review.
#
#   tooling/ci/host-tests.sh [NAME ...]      all tests, or only the named ones (with or without the test- prefix)
#   PER_TEST_TIMEOUT=300 PYTHON=python3 tooling/ci/host-tests.sh
#
# One line per test, then a summary. Exit status is 0 only when nothing failed or timed out. On Windows these fail on
# os.symlink (WinError 1314, no privilege), so run this where symlinks work - see docs/ci.md.
set -uo pipefail
D=$(cd "$(dirname "$0")/../.." && pwd)
cd "$D" || exit 1
PY=${PYTHON:-python3}
TMO=${PER_TEST_TIMEOUT:-300}

pass=0; fail=0; skipped=0; failed=""
for f in $(ls tooling/*/test-*.py tooling/*/*/test-*.py 2>/dev/null | sort -u); do
  name=${f##*/}; name=${name%.py}
  if [ "$#" -gt 0 ]; then
    wanted=0
    for a in "$@"; do
      case "$name" in "$a"|"test-$a") wanted=1 ;; esac
    done
    [ "$wanted" = 1 ] || continue
  fi
  log=$(mktemp)
  "$PY" "$f" >"$log" 2>&1 &
  pid=$!
  ( sleep "$TMO"; kill -9 "$pid" 2>/dev/null ) &
  wpid=$!
  wait "$pid"; rc=$?
  kill "$wpid" 2>/dev/null; wait "$wpid" 2>/dev/null
  if [ "$rc" = 0 ]; then
    verdict=PASS; pass=$((pass + 1))
  elif [ "$rc" = 137 ] || [ "$rc" = 143 ]; then
    verdict="TIMEOUT ${TMO}s"; fail=$((fail + 1)); failed="$failed $name"
  elif grep -qiE 'SKIP|not available on this host' "$log"; then
    verdict=SKIP; skipped=$((skipped + 1))
  else
    verdict="FAIL rc=$rc"; fail=$((fail + 1)); failed="$failed $name"
  fi
  printf '%-34s %s  %s\n' "$name" "$verdict" "$(tail -1 "$log" | cut -c1-110)"
  rm -f "$log"
done
echo "host tests: $pass passed, $fail failed, $skipped skipped${failed:+ - failed:$failed}"
[ "$fail" = 0 ]