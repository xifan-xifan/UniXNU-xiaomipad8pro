#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# Run the submit-load probe N times in one boot and keep the counters with the machine state, because one 60 s run of the same build
# disagrees with the next by about 40% on the panel's latch cadence, and the skin-band governor moves the GPU ceiling between sets of
# runs (docs/results-2026-12-12-three-runs-of-the-same-build-differ-40-in-latch-cadence-and-the-unit-was-thermally-banded-between-sets.md).
#
#   sh presentation-band.sh [runs] [label]        defaults: 3 runs, label band
#
# The probe runs through the LaunchAgent in gui/501 (piano-frametime refuses to run as root and writes its report once, at the end of
# the window). Per run this keeps the report, the boot it ran on, machdep.piano_gpu_state before and after, and the knobs that were
# live, under /Users/Shared/LABEL-band/. Fetch that directory and score it with tooling/native/presentation-band/presentation-band.py.
set -u
N=${1:-3}
LABEL=${2:-band}
D=/Users/Shared/$LABEL-band
AGENT=/Users/piano/Library/LaunchAgents/com.unixnu.ftprobe.plist
RUNDIR=$(grep -h -o "/Users/Shared/p[0-9]*/run.sh" "$AGENT" | head -1 | xargs dirname 2>/dev/null)
[ -f "$AGENT" ] || { echo "presentation-band: no probe agent at $AGENT"; exit 2; }
[ -n "${RUNDIR:-}" ] && [ -d "$RUNDIR" ] || { echo "presentation-band: the agent points at no run directory"; exit 2; }
mkdir -p $D
i=1
while [ $i -le $N ]; do
  sysctl -w machdep.native_gop_frame_info_phase_us=${PHASE:-500} >/dev/null 2>&1
  sysctl -n machdep.piano_gpu_state > $D/run$i.gpu-before.txt 2>&1
  date +%s > $D/run$i.clock.txt
  sysctl -n kern.boottime >> $D/run$i.clock.txt
  rm -f $RUNDIR/ft.json $RUNDIR/ft.err
  launchctl asuser 501 launchctl bootout gui/501/com.unixnu.ftprobe 2>/dev/null
  launchctl asuser 501 launchctl bootstrap gui/501 "$AGENT" 2>&1
  sleep ${WINDOW:-72}
  launchctl asuser 501 launchctl bootout gui/501/com.unixnu.ftprobe 2>/dev/null
  pkill -x piano-frametime 2>/dev/null
  if [ -s $RUNDIR/ft.json ]; then cp $RUNDIR/ft.json $D/run$i.json; else echo empty > $D/run$i.json; fi
  sysctl -n machdep.piano_gpu_state > $D/run$i.gpu-after.txt 2>&1
  sysctl -n machdep.native_gop_frame_info_send machdep.native_gop_display_defer > $D/run$i.args.txt 2>&1
  echo "run $i: $(wc -c < $D/run$i.json) bytes, $(cut -c1-70 $D/run$i.gpu-after.txt)"
  i=$((i + 1))
  sleep ${GAP:-10}
done
ls -l $D/run*.json | awk '{print $5, $9}'
echo DONE-band
