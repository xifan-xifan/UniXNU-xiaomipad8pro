#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-2-Clause-Patent
# The Python host tests under tooling/, in one verdict table. They read this repository and the pins it names and grade source,
# policy, packaging, ESP layout and on-host algorithms; none needs the tablet or a built kernel.
#
#   tooling/ci/host-tests.sh [NAME ...]      all of them, or only the named ones (with or without the test- prefix)
#   PER_TEST_TIMEOUT=300 PYTHON=python3 tooling/ci/host-tests.sh
#
# One line per test, then a summary; exit status 0 only when nothing failed or timed out.
# The budget is 600 s because test-piano-policy-agent measured 306 s on 2026-11-30 (CI gives each command 1,500 s),
# so a 300 s default reported a suite that passes as TIMEOUT. Two kinds of test cannot run like
# this and are reported SKIP with the command that does cover them, because the point of the script is that nothing is quietly
# left out of a review. Tests needing a built tool are listed in NEEDS below. The full gate, which also builds and runs the
# shell and C/C++ suites under package/, firmware/ and scripts/, is scripts/ci/self-tests.py (docs/ci.md).
#
# On Windows the tests that create symlinks fail with WinError 1314 (no privilege), which is the host and not the code: run
# this on macOS or Linux.
set -uo pipefail
D=$(cd "$(dirname "$0")/../.." && pwd)
cd "$D" || exit 1
PY=${PYTHON:-python3}
TMO=${PER_TEST_TIMEOUT:-600}

# test path -> the command that runs it properly
NEEDS='tooling/native/piano-mic-check/test-mic-check.py=make -C tooling/native/piano-mic-check SDK=macosx test
tooling/persist/test-persist.py=PIANO_CRITICAL_BACKUP=<the reference unit CRITICAL-BACKUP set> bash tooling/ci/host-tests.sh test-persist
tooling/persist/test-switch-pair.py=PIANO_CRITICAL_BACKUP=<the reference unit CRITICAL-BACKUP set> bash tooling/ci/host-tests.sh test-switch-pair
tooling/persist/test-window-capture.py=PIANO_CRITICAL_BACKUP=<the reference unit CRITICAL-BACKUP set> bash tooling/ci/host-tests.sh test-window-capture
tooling/switch/test-pack-selector.py=bash tooling/switch/run-tests.sh builds firmware/selector and passes its selector.bin'

needs_for() {
  local pair
  # one entry per line: the commands hold spaces, so word splitting would cut the reason after the first word.
  while IFS= read -r pair; do
    [ -z "$pair" ] && continue
    [ "${pair%%=*}" = "$1" ] && { printf '%s' "${pair#*=}"; return 0; }
  done <<EOF
$NEEDS
EOF
  return 1
}

pass=0; fail=0; skipped=0; failed=""
for f in $(find tooling -name 'test-*.py' -not -path '*/out/*' | sort -u); do
  name=${f##*/}; name=${name%.py}
  if [ "$#" -gt 0 ]; then
    wanted=0
    for a in "$@"; do
      case "$name" in "$a"|"test-$a") wanted=1 ;; esac
    done
    [ "$wanted" = 1 ] || continue
  fi
  if covers=$(needs_for "$f"); then
    printf '%-34s SKIP  covered by: %s\n' "$name" "$covers"
    skipped=$((skipped + 1)); continue
  fi
  log=$(mktemp)
  "$PY" "$f" >"$log" 2>&1 &
  pid=$!
  # bash 3.2 (the macOS default) has no wait -n, so the deadline is polled: a ( sleep; kill ) subshell leaks its sleep when
  # the subshell is killed, and a timer that only kills the timer lets a test that never answer hang the whole set.
  start=$(date +%s); timed_out=0
  while kill -0 "$pid" 2>/dev/null; do
    if [ $(( $(date +%s) - start )) -ge "$TMO" ]; then
      kill -9 "$pid" 2>/dev/null; timed_out=1; break
    fi
    sleep 2
  done
  wait "$pid"; rc=$?
  [ "$timed_out" = 1 ] && rc=124
  if [ "$rc" = 0 ]; then
    verdict=PASS; pass=$((pass + 1))
  elif [ "$rc" = 124 ] || [ "$rc" = 137 ] || [ "$rc" = 143 ]; then
    verdict="TIMEOUT ${TMO}s"; fail=$((fail + 1)); failed="$failed $name"
  elif grep -qiE 'SKIP|not available on this host' "$log"; then
    verdict=SKIP; skipped=$((skipped + 1))
  else
    verdict="FAIL rc=$rc"; fail=$((fail + 1)); failed="$failed $name"
  fi
  printf '%-34s %-12s %s\n' "$name" "$verdict" "$(tail -1 "$log" | cut -c1-110)"
  rm -f "$log"
done
echo "host tests: $pass passed, $fail failed, $skipped skipped${failed:+ - failed:$failed}"
[ "$fail" = 0 ]