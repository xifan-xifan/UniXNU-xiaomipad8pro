#!/bin/sh
# Boot-window census: what is actually runnable while the boot load average is high.
#
# The boot storm was always read from `uptime` twenty-odd minutes after the fact, by which time the spike
# is over and only the 15-minute average still remembers it, and `sshd` does not answer until launchd gets
# round to it (boot+300 s and later). This records the window itself, from launchd's own RunAtLoad.
#
# What a per-process state histogram gets wrong, once, out loud: the load average counts THREADS and
# `ps -Ac` counts PROCESSES, so "load 578, 58 running" and "load 232, 131 running" are the same event read
# twice at different resolution. Every record therefore carries the thread census and the owner names, not
# just the counts, and the heavy `ps -Ace -M` dump is kept so the arithmetic can be redone offline.
#
# The clock is not trustworthy this early (kern.boottime's `sec` is the build-date calendar until the RTC
# patch's offset lands), so elapsed is only relative to the first record, and the raw clock is recorded too.
#
# Nothing here decides anything: it reads, it writes under /var/tmp, it stops after WINDOW iterations. The
# heavy capture is only taken while load1 is over LOAD_TRIGGER, always under `timeout`, at most HEAVY_MAX times.
set -u
out=/var/tmp/piano-storm-census.txt
dir=/var/tmp/piano-storm-census
heavy_dir=$dir/heavy
i=0
WINDOW=${PIANO_CENSUS_WINDOW:-90}
SLEEP=${PIANO_CENSUS_SLEEP:-15}
LOAD_TRIGGER=${PIANO_CENSUS_LOAD:-40}
HEAVY_MAX=${PIANO_CENSUS_HEAVY_MAX:-8}
heavy=0
CLOCK_STEP=${PIANO_CENSUS_CLOCK_STEP:-900}
t0=$(date +%s)
mkdir -p "$heavy_dir" 2>/dev/null
{
  echo "### census start pid=$$ t0=$t0 clock_step=$CLOCK_STEP window=$WINDOW sleep=${SLEEP}s load_trigger=$LOAD_TRIGGER heavy_max=$HEAVY_MAX"
  echo "### boottime: $(sysctl -n kern.boottime) now: $(date)"
} >> "$out" 2>&1
# A second, cheap sampler for the boot minutes, because the loop below cannot answer the question the census exists for.
# `top -l 2` costs seconds, the heavy `ps -Ace -M` dump can take a minute, and a 15 s cadence with a load that decays in
# two minutes gives a handful of instants: load1 345 has been recorded next to a dump with 17 runnable threads, and that
# pair cannot be judged. FAST runs first, once every FAST_EVERY seconds for FAST_WINDOW seconds, and its one line costs one
# `top -l 1 -n 0` (Processes/Threads totals, plus the "stuck" count, which is the uninterruptible number the load average
# is supposed to be counting) and one `iostat -w N -c 2`, whose second sample is the honest us/sy/id for that interval:
# `top`'s CPU line lies here in both directions (it reads cumulative since boot at -l 1, and on 2026-11-29 18:56 a machine
# iostat called 90% idle read "86.84% sys" to top). The clock still steps under us, so a negative elapsed re-anchors.
# The block runs before the slow loop, so it costs the first FAST_WINDOW seconds of it; the heavy owner dumps then land after that window.
FAST=${PIANO_CENSUS_FAST:-1}
FAST_WINDOW=${PIANO_CENSUS_FAST_WINDOW:-180}
FAST_EVERY=${PIANO_CENSUS_FAST_EVERY:-5}
if [ "$FAST" = 1 ] && [ "$FAST_WINDOW" -gt 0 ]; then
  # Ticks are counted, not clocked: the RTC offset lands inside this window (2026-11-29 ul28-fast1 read
  # load1 526/496/453 with id=0 at e=0/10/19s and then the clock jumped 3 d 11 h, so the elapsed test ended
  # a 36-tick window after three lines). top and iostat run together for the same reason: at 0% idle a
  # `top -l 1 -n 0` needs over 4 s, and serializing the two made the tick 6-10 s and dropped the counts.
  ticks=$(( (FAST_WINDOW + FAST_EVERY - 1) / FAST_EVERY ))
  top_file=/tmp/piano-census-top.$$
  n=0
  while [ "$n" -lt "$ticks" ]; do
    ( timeout $((FAST_EVERY + 20)) top -l 1 -n 0 >"$top_file" 2>/dev/null ) &
    top_pid=$!
    fio=$(timeout $((FAST_EVERY + 4)) iostat -w "$FAST_EVERY" -c 2 2>/dev/null | tail -1 | awk '{printf "us=%s sy=%s id=%s", $10, $11, $12}')
    wait "$top_pid"
    fproc=$(awk '/Processes:/{for (i=1; i<=NF; i++) {if ($i=="total,") p=$(i-1); if ($i=="running,") r=$(i-1); if ($i=="stuck,") s=$(i-1); if ($i=="threads") th=$(i-1)} printf "proc=%d run=%d stuck=%d threads=%d", p+0, r+0, s+0, th+0}' "$top_file" 2>/dev/null)
    rm -f "$top_file"
    echo "fast e=$((n * FAST_EVERY))s load=$(sysctl -n vm.loadavg 2>/dev/null | tr -d "{}") $fproc $fio" >> "$out" 2>&1
    # The counts say how many threads were runnable; only a per-process CPU sample says whose. On
    # 2026-11-29 ul28-fast2 the first tick read load1 536 with run=316 and id=0, which is the whole
    # storm, and the heavy `ps -Ace -M` dumps land minutes later, after it. So take one bounded
    # instantaneous owner sample inside the window: top -l 2 -n 24 -o cpu, whose second sample is the
    # per-process CPU for the interval, kept raw under the heavy directory.
    if [ "$n" = 1 ]; then
      timeout 60 top -l 2 -n 24 -o cpu >"$heavy_dir/fast-owners.txt" 2>/dev/null
      echo "fast-owners e=$((n * FAST_EVERY))s -> $heavy_dir/fast-owners.txt ($(wc -l <"$heavy_dir/fast-owners.txt" 2>/dev/null) lines)" >> "$out" 2>&1
    fi
    n=$((n + 1))
  done
fi

prev=0
while [ "$i" -lt "$WINDOW" ]; do
  now=$(date +%s)
  if [ "$prev" -gt 0 ]; then
    d=$((now - prev))
    ad=$d
    [ "$ad" -lt 0 ] && ad=$((0 - ad))
    if [ "$ad" -gt "$CLOCK_STEP" ]; then
      { echo "### clock-step prev=$prev now=$now delta=${d}s re-anchored t0=$now"; } >> "$out" 2>&1
      t0=$now
    fi
  fi
  prev=$now
  e=$((now - t0))
  load=$(sysctl -n vm.loadavg 2>/dev/null | tr -d '{}')
  l1=$(echo "$load" | awk '{printf "%d", $1}')
  case "$l1" in ''|*[!0-9]*) l1=0 ;; esac
  {
    echo "### e=${e}s load=$load clock=$(date +%H:%M:%S) nproc=$(ps -Ac 2>/dev/null | tail -n +2 | wc -l | tr -d ' ')"
    echo "cpu: $(timeout 45 top -l 2 -n 0 -s 3 2>/dev/null | grep 'CPU usage' | tail -1)"
    echo "pstates: $(timeout 30 ps -Arc -o state= 2>/dev/null | tr -d ' \n' | fold -w1 2>/dev/null | sort | uniq -c | tr -d '\n')"
    echo "prun: $(timeout 30 ps -Arc -o pid,state,comm 2>/dev/null | awk '$2 ~ /^R/ && $3 != "ps" {print $3}' | sort | uniq -c | sort -rn | head -8 | tr '\n' '|')"
    echo "hotcpu: $(timeout 45 top -l 2 -n 8 -o cpu -stats pid,command,cpu,th -s 3 2>/dev/null | tail -8 | awk 'NF>3{printf "%s %s %s|", $3, $2, $4}')"
  } >> "$out" 2>&1
  if [ "$l1" -gt "$LOAD_TRIGGER" ] && [ "$heavy" -lt "$HEAVY_MAX" ]; then
    heavy=$((heavy + 1))
    f=$heavy_dir/e${e}-load${l1}.txt
    timeout 120 ps -Ace -M > "$f" 2>&1
    echo "heavy: $f rc=$? bytes=$(wc -c < "$f" | tr -d ' ') (load1=$l1, $heavy/$HEAVY_MAX)" >> "$out" 2>&1
  fi
  i=$((i + 1))
  sleep "$SLEEP"
done
echo "### census done at ${e}s heavy=$heavy" >> "$out" 2>&1
exit 0