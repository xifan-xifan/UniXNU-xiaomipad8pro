#!/bin/sh
# pt-flip-check.sh: what the panel really does while the cursor is moved by the machine instead of a hand.
#
# Why this exists. The cover pad hands macOS an absolute pointer through its multitouch route, so the driver's wheel-path
# counter (machdep.piano_keyboard_pointer) reads zero while the pad is working, and a posted drag event that WindowServer
# ignores leaves the cursor exactly where it was (measured on the tablet: 90 dragged events, cursor still at 10,10). That
# leaves nothing to grade "the pointer feels laggy" with. So this moves the cursor with CGWarpMouseCursorPosition
# (piano-pointer sweep) and reads three independent things beside it:
#   - the INTF frame counters against the snapshot stamp: the rate the panel is being refreshed at all;
#   - clean: shown / skip: the copies the DPU path put up and the frames it called unchanged;
#   - gop-shot: a frame that the scanout let be captured, hashed, so two captures with different hashes while the cursor
#     moves mean pixels are actually reaching the glass. gop-shot refuses while the scanout is changing, so the count of
#     refusals is a second reading of the same thing.
# Read only: nothing here writes to disk outside /Users/Shared and /tmp, and no knob is changed.
#   sh /Users/Shared/pt-flip-check.sh [SECONDS]        default 12
D=${1:-12}
PB=/Users/Shared/piano-pointer
GS=/usr/local/bin/gop-shot
[ -x "$PB" ] || { echo "no $PB on the board (built on the Mac, see tooling/native/piano-pointer.c)"; exit 1; }
snap() { sysctl -n machdep.piano_dpu_snapshot 2>/dev/null | sed -n -e 's/^snapshot [0-9]* at \([0-9]*\) us.*/stamp=\1/p' \
  -e 's/^\(intf1\)[^ ]*counters en [0-9a-f]* frame \([0-9]*\).*/intf1=\2/p' -e 's/^clean: shown \([0-9]*\).*skip \([0-9]*\).*/shown=\1 skip=\2/p'; }
echo "== before"; snap
echo "sweeping $D s at 60/s, capturing while it moves"
"$PB" sweep "$D" 60 > /tmp/pt-sweep.log 2>&1 &
SW=$!
i=0; ok=0; ref=0
while [ "$i" -lt 3 ]; do
  sleep $((D / 4))
  rm -f /Users/Shared/pt-shot.png
  if "$GS" /Users/Shared/pt-shot.png >/tmp/pt-shot.log 2>&1; then
    ok=$((ok + 1)); echo "shot $i: $(shasum -a 256 /Users/Shared/pt-shot.png | cut -c1-16) $(stat -f%z /Users/Shared/pt-shot.png) B"
  else
    ref=$((ref + 1)); echo "shot $i refused: $(tail -1 /tmp/pt-shot.log | cut -c1-90)"
  fi
  i=$((i + 1))
done
wait $SW
echo "== after"; snap
echo "shots: $ok captured, $ref refused"
tail -3 /tmp/pt-sweep.log