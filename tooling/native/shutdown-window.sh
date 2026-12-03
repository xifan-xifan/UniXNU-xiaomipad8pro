#!/bin/sh
# One shutdown window out of the persisted log, bounded by a stall report's own timestamp.
# Why: `log show --end` is not honoured here, and the board clock jumps at every boot, so a window
# given to log(1) pulls in other boots. Cut the tail in awk against a literal timestamp instead.
#   shutdown-window.sh "2026-12-03 09:58:00" [seconds-before] [seconds-after]
T="$1"; PRE="${2:-25}"; POST="${3:-80}"
START=$(date -j -v-${PRE}S -f "%Y-%m-%d %H:%M:%S" "$T" "+%Y-%m-%d %H:%M:%S")
STOP=$(date -j -v+${POST}S -f "%Y-%m-%d %H:%M:%S" "$T" "+%Y-%m-%d %H:%M:%S")
echo "window: $START .. $STOP"
log show --style compact --start "$START" 2>/dev/null |
  awk -v stop="$STOP" 'NR>1 { if (substr($0,1,19) > stop) exit; print }' |
  grep -v -e "failed lookup" -e "activating connection" -e "watchdog timeout" -e "invalidated because" -e "service state"
