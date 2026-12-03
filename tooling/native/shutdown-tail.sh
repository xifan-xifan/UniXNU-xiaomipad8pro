#!/bin/sh
# The shutdown state machine plus our drivers, with the background chatter filtered out.
# Why: the raw window is unusable - Safari and the update notifier retry a missing softwareupdated at
# 10 Hz, and PianoA830 prints a gpu-idle-rails line per rail change. Both are noise for this question.
# Three gotchas found the hard way: `log show --end` is not honoured; the store is not strictly ordered
# across boots (the clock comes from droidvm-utc at boot), so cut a window instead of stopping at the
# first line past it; and the level column in compact style is one or two characters ("Df", "E").
#   shutdown-tail.sh "2026-12-03 09:57:46" [seconds-after]
T="$1"; POST="${2:-90}"
START=$(date -j -f "%Y-%m-%d %H:%M:%S" "$T" "+%Y-%m-%d %H:%M:%S")
STOP=$(date -j -v+${POST}S -f "%Y-%m-%d %H:%M:%S" "$T" "+%Y-%m-%d %H:%M:%S")
echo "tail from: $START for ${POST}s"
log show --style compact --start "$START" 2>/dev/null |
  awk -v a="$START" -v b="$STOP" 'NR>1 { t=substr($0,1,19); if (t >= a && t <= b) print }' |
  grep -E "^2[0-9]{3}-[0-9]{2}-[0-9]{2} [0-9:]{8}\.[0-9]{3} [^ ]{1,2} +((launchd|WindowServer|loginwindow)\[|kernel)" |
  grep -v -e "service state" -e "gpu-idle-rails" -e "watchdog" -e "activating connection" -e "invalidated" -e "failed lookup" -e "spawn scheduled" -e "Successfully spawned" |
  grep -E -i -e shutdown -e halt -e reboot -e unmount -e syncing -e PianoDpu -e NativeUfs -e NativeGop -e PianoPower -e SIGKILL -e waiting -e remain
