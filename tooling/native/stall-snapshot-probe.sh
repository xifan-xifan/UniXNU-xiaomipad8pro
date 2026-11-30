#!/bin/sh
# Read-only state of the frame path while the desktop looks stuck.
echo "== uptime =="
uptime
echo "== top cpu =="
ps -arcwwwxo pcpu=,comm= | head -4
echo "== gui clients =="
ps -axo pid=,pcpu=,comm= | grep -Ei "WindowServer|Safari|WebKit|coreaudiod|Dock|Finder|Control" | grep -v grep | head -12
echo "== dpu snapshot =="
sysctl -n machdep.piano_dpu_snapshot 2>&1 | tr "\n" "|" | cut -c1-700
echo
echo "== gpu paged =="
sysctl -n machdep.piano_gpu_paged 2>&1 | tr "\n" "|" | cut -c1-900
echo
echo "== gpu state =="
sysctl -n machdep.piano_gpu_state 2>&1 | tr "\n" "|" | cut -c1-500
echo
echo "== audio live (last 4 min) =="
log show --style compact --last 4m --predicate "eventMessage CONTAINS \"workgroup\" OR eventMessage CONTAINS \"live: speaker\" OR eventMessage CONTAINS \"IO Stopped\"" 2>/dev/null | rg -v "^Filtering|^Timestamp" | tail -6