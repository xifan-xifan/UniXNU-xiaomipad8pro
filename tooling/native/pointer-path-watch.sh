#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# One second per line, one line per sample: the per-second deltas of the four counters a laggy pointer can hide behind.
# Sample the pointer counters once a second and print the per-second deltas.
# touch_native = the touch screen, native_gop_cursor = the cursor plane, piano_keyboard_pointer = the cover,
# native_gop_gpu_presenter = the presented frames. Deltas tell which of the four a drag actually drives.
N=${1:-25}
W1="reports downs pointer"
W2="plane shown moves flips copies"
W3="reports sent"
W4="offered gpu_frames"
pick() {
  line=$2
  out=""
  for w in $1; do
    val=""
    for tok in $line; do
      case $tok in "$w="*) val=${tok#*=} ;; esac
    done
    [ -n "$val" ] || val=0
    out="$out $val"
  done
  echo $out
}
i=0
first=1
while [ $i -lt $N ]; do
  l1=$(sysctl -n machdep.piano_touch_native 2>/dev/null)
  l2=$(sysctl -n machdep.native_gop_cursor 2>/dev/null)
  l3=$(sysctl -n machdep.piano_keyboard_pointer 2>/dev/null)
  l4=$(sysctl -n machdep.native_gop_gpu_presenter 2>/dev/null)
  cur="$(pick "$W1" "$l1") $(pick "$W2" "$l2") $(pick "$W3" "$l3") $(pick "$W4" "$l4")"
  if [ $first = 1 ]; then
    echo "want: touch[reports downs pointer] cursor[plane shown moves flips copies] cover[reports sent] presenter[offered gpu_frames]"
    echo "base $cur"
    first=0
  else
    n=1
    line=$(printf 't=%02d' $i)
    for c in $cur; do
      eval "p=\${p$n:-0}"
      eval "p$n=$c"
      line="$line $(($c - $p))"
      n=$((n + 1))
    done
    echo $line
  fi
  i=$((i + 1))
  sleep 1
done
# Run it on the board through the rescue-PATH wrapper (it survives a reboot of the shell, not of the board):
#   scp tooling/native/pointer-path-watch.sh mac-lan:~/Codex/pcs-body.sh
#   ssh mac-lan 'bash ~/Codex/pb.sh "sh -s 80" < ~/Codex/pcs-body.sh' > logs/pointer-path-$(date +%H%M%S).log
# Read the columns: touch reports/downs = the touch screen served contacts; cursor moves/flips = WindowServer moved the
# hardware cursor and the DPU presented; cover reports/sent = the keyboard cover's pointer path (kind 19 only, so a cover
# that answers with its own kind-02 mouse reports stays at zero: see docs/drivers/keyboard.md's machdep row); presenter
# offered/gpu_frames = frames the GPU presented at all. A drag that drives touch and cursor at 60/s and still feels laggy is
# a composition question; a drag whose cursor column is 5 means the link, not the compositor.
