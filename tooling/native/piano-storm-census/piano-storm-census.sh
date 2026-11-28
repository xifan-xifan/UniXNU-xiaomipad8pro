#!/bin/sh
# Boot-window census: what is actually runnable or stuck while the boot load average is high.
#
# The boot storm was always read from `uptime` twenty-odd minutes after the fact, by which time the spike
# is over and only the 15-minute average still remembers it, and `sshd` does not answer until launchd gets
# round to it (boot+300 s and later). This records the window itself, from launchd's own RunAtLoad, and adds
# the one thing the older probe left out: a per-thread state census, so a load average of 200 can be checked
# against how many threads are really in RUN or UNINT.
#
# Nothing here is decided by the census: it reads, it writes under /var/tmp, it stops after WINDOW iterations.
# The heavy capture (`ps -Ace -M`) is only taken while load1 is over LOAD_TRIGGER, always under `timeout`, and
# at most HEAVY_MAX times, because a census of a wedged kernel is itself the expensive case.
set -u
out=/var/tmp/piano-storm-census.txt
dir=/var/tmp/piano-storm-census
heavy_dir=$dir/heavy
i=0
WINDOW=${PIANO_CENSUS_WINDOW:-80}
SLEEP=${PIANO_CENSUS_SLEEP:-15}
LOAD_TRIGGER=${PIANO_CENSUS_LOAD:-60}
HEAVY_MAX=${PIANO_CENSUS_HEAVY_MAX:-6}
heavy=0
boot=$(sysctl -n kern.boottime 2>/dev/null | sed -n 's/.*sec = \([0-9][0-9]*\).*/\1/p')
[ -n "$boot" ] || boot=$(date +%s)
mkdir -p "$heavy_dir" 2>/dev/null
{
  echo "### census start pid=$$ boot=$boot window=$WINDOW sleep=${SLEEP}s load_trigger=$LOAD_TRIGGER heavy_max=$HEAVY_MAX"
  echo "### boottime: $(sysctl -n kern.boottime)"
} >> "$out" 2>&1
while [ "$i" -lt "$WINDOW" ]; do
  now=$(date +%s)
  e=$((now - boot))
  load=$(sysctl -n vm.loadavg 2>/dev/null | tr -d '{}')
  l1=$(echo "$load" | awk '{print $1}')
  {
    echo "### e=${e}s load=$load nproc=$(ps -Ac 2>/dev/null | tail -n +2 | wc -l)"
    echo "cpu: $(timeout 40 top -l 2 -n 0 -s 3 2>/dev/null | grep 'CPU usage' | tail -1)"
    echo "states: $(timeout 25 ps -Arc -o state= 2>/dev/null | tr -d ' \n' | fold -w1 2>/dev/null | sort | uniq -c | tr -d '\n')"
    echo "ustuck: $(timeout 25 ps -Arc -o state=,comm= 2>/dev/null | grep -c '^U')"
  } >> "$out" 2>&1
  case "$l1" in
    ''|*[!0-9]*) l1=0 ;;
  esac
  if [ "$l1" -gt "$LOAD_TRIGGER" ] && [ "$heavy" -lt "$HEAVY_MAX" ]; then
    heavy=$((heavy + 1))
    f=$heavy_dir/e${e}-load${l1}.txt
    (timeout 90 ps -Ace -M > "$f" 2>&1; echo "### rc=$? bytes=$(wc -c < "$f")" >> "$f") 
    echo "heavy: $f (load1=$l1, $heavy/$HEAVY_MAX)" >> "$out" 2>&1
  fi
  i=$((i + 1))
  sleep "$SLEEP"
done
echo "### census done at ${e}s heavy=$heavy" >> "$out" 2>&1
exit 0