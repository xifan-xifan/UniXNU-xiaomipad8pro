#!/bin/sh
# One display sample for tooling/native/display-watch.ps1: what the panel is scanning, what surface the compositor last
# swapped in, and what the GPU was allowed to run at. Piped to sh on the board, so keep it POSIX and one fact per line.
sysctl -n machdep.piano_dpu_snapshot 2>/dev/null | tr "\r\n" "  " | sed -e "s/  */ /g"
echo
ioreg -l -w 0 2>/dev/null > /tmp/dw.ioreg
printf "swap %sx%s surf=%s\n" \
  "$(grep -o "\"Last Swap Layer Width\"=[0-9]*" /tmp/dw.ioreg | head -1 | cut -d= -f2)" \
  "$(grep -o "\"Last Swap Layer Height\"=[0-9]*" /tmp/dw.ioreg | head -1 | cut -d= -f2)" \
  "$(grep -o "\"Last Swap Layer Surface ID\"=[0-9]*" /tmp/dw.ioreg | head -4 | cut -d= -f2 | paste -sd. -)"
printf "gpu %s\n" "$(sysctl -n machdep.piano_gpu_state 2>/dev/null)"
printf "busy %s\n" "$(sysctl -n machdep.piano_gpu_busy 2>/dev/null)"
printf "top %s\n" "$(ps -arcwwwxo pid=,pcpu=,comm= 2>/dev/null | head -5 | tr "\r\n" "  " | tr -s " ")"
printf "now %s\n" "$(date +%T)"
