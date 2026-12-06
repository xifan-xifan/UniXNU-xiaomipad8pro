#!/bin/sh
# Read chronod's own verdict about the desktop widget plates. Written by widget-gate-check.ps1, which substitutes
# __WIN__ (a log window such as 5m) and __SUDO__ (empty as root, "sudo " as a normal user).
D=/tmp/piano-widget-gate
mkdir -p "$D"
__SUDO__log show --style compact --info --debug --last __WIN__ --predicate 'process=="chronod"' > "$D/chrono.log" 2>/dev/null
N=$(wc -l < "$D/chrono.log"); echo "LINES ${N}"
echo "ADDS $(grep -c 'Add to store' "$D/chrono.log")"
echo "BLOCKED $(grep -c 'Marked as state: blocked' "$D/chrono.log")"
echo "RELOADSTATE $(grep -c 'Marked as state: reload' "$D/chrono.log")"
echo "REJECT $(grep -c 'Rejecting attempt to queue' "$D/chrono.log")"
echo "TS_OK $(grep 'Reload success' "$D/chrono.log" | grep -c 'timeline.store')"
echo "PS_OK $(grep 'Reload success' "$D/chrono.log" | grep -c 'placeholder.store')"
echo "PKFAIL $(grep -c 'extended error 787' "$D/chrono.log")"
echo "HOSTS $(grep 'Updated - activated' "$D/chrono.log" | tail -1 | sed 's/.*configuration: //')"
echo "KB1 $(grep "Has unlocked since boot" "$D/chrono.log" | tail -1 | cut -c1-125)"
echo "KB2 $(grep "Transition: " "$D/chrono.log" | tail -1 | cut -c1-125)"
echo "KB3 $(grep "Data protection level changed" "$D/chrono.log" | tail -1 | cut -c1-125)"
awk '/^ +\[com\.apple\..*\]:$/{last=$0} /State: blocked/{sub(/^[ \t]+/,"",last); print "PLACED " last}' "$D/chrono.log" | sort -u
