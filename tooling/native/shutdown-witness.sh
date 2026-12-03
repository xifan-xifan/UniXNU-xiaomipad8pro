#!/bin/sh
# Witness for a shutdown that will not finish. Armed by /Users/Shared/witness/arm, this samples the GUI servers
# every 2 s into the persisted store, so the stall can be read back after the reset - a host-side `log stream`
# over ssh delivers nothing when the board dies mid-write, and launchd's own stall report is a 1 s sample taken
# while spindump itself is running, which names only who was still alive, not who was stuck.
# No sync in the loop: calling sync from here during a stalled unmount would be a second writer in the very
# path being measured. The page cache gets these pages out on its own within seconds.
LOG=/Users/Shared/witness.log
ARM=/Users/Shared/witness/arm
N=/Users/Shared/witness/n
while :; do
  if [ -f "$ARM" ]; then
    n=$(cat "$N" 2>/dev/null || echo 0); n=$((n + 1)); echo "$n" > "$N"
    {
      echo "=== $n $(date '+%H:%M:%S')"
      sysctl -n machdep.piano_gpu_hold machdep.piano_data_io 2>&1 | head -2
      ps -Ao pid,comm 2>/dev/null | egrep "WindowServer|runningboardd|opendirectoryd|diskarbitrationd|loginwindow" | head -8
      sample WindowServer 1 2>/dev/null | sed -n '/Call graph:/,$p' | head -45
    } >>"$LOG" 2>&1
  fi
  sleep 2
done
