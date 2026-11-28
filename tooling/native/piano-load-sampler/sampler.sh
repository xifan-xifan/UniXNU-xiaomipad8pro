#!/bin/bash
# Cross-boot load sampler for the piano tablet: Wi-Fi 192.168.31.98 first, the USB address 169.254.80.2 as a second route.
# Runs on the MacBook under launchd (com.piano.load-sampler), reconnects across tablet reboots. One row every 45 s.
#
# Two things this has to survive. A saturated boot (vm.loadavg past 700, 0.0 % idle) does not answer a command at all, and
# `ps -Ac` is the first thing to stop: it walks the process list, and that walk is the thing that blocks. So the count here is
# kern.num_tasks, a sysctl that walks nothing, and ssh gets ServerAliveInterval so a session that stops producing bytes is
# torn down in 10 s instead of holding this loop forever (2026-11-29: it held it from 05:55 to 06:55 and recorded nothing for
# the one boot that never decayed, which is the boot this sampler exists to measure).
DIR=/Users/zhangqi/piano-sampler
KEY=$DIR/dev2
OUT=$DIR/load.csv
RAW=$DIR/raw.log
SSH_OPTS="-n -o ConnectTimeout=5 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 -o StrictHostKeyChecking=no -o BatchMode=yes -p 2222 -i $KEY"
# The guaranteed row is load average and boot time, two sysctls, because those answer even when a saturated boot answers nothing
# else. The task count is a separate attempt whose failure leaves the column blank: `ps` walks the process list, and that walk is
# exactly what a saturated boot blocks on, so it must never be inside the row that carries the load average. (kern.num_tasks and
# kern.num_threads are not counts: they read 1536 and 7680 on a machine with 506 processes, so they are limits.)
REMOTE='sysctl -n vm.loadavg; sysctl -n kern.boottime'
[ -f "$OUT" ] || echo "utc,boot_age_s,load1,load5,load15,ntasks,route" > "$OUT"
while true; do
  R=''
  ROUTE=''
  for TAB in 192.168.31.98 169.254.80.2; do
    R=$(ssh $SSH_OPTS "root@$TAB" "$REMOTE" 2>/dev/null)
    if [ -n "$R" ]; then ROUTE=$TAB; break; fi
  done
  LA=$(printf '%s\n' "$R" | sed -n 1p | tr -d '{}')
  BT=$(printf '%s\n' "$R" | sed -n 2p | grep -o 'sec = [0-9]*' | head -1 | tr -dc '0-9')
  NP=$(ssh $SSH_OPTS "root@${ROUTE:-192.168.31.98}" 'ps -Ac 2> /dev/null | tail -n +2 | wc -l' 2>/dev/null | tr -d ' ')
  NOW=$(date +%s)
  U=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  case "$BT" in ''|*[!0-9]*) BT='' ;; esac
  if [ -n "$LA" ] && [ -n "$BT" ]; then
    AGE=$((NOW - BT))
    set -- $LA
    echo "$U,$AGE,$1,$2,$3,$NP,$ROUTE" >> "$OUT"
    printf '%s age=%ss load=%s ntasks=%s via %s\n' "$U" "$AGE" "$LA" "$NP" "$ROUTE" >> "$RAW"
  else
    echo "$U,,,,,down,," >> "$OUT"
    printf '%s DOWN\n' "$U" >> "$RAW"
  fi
  tail -n 4000 "$OUT" > "$OUT.tmp" && mv "$OUT.tmp" "$OUT"
  sleep 45
done