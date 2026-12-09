#!/bin/sh
# pt-skip-ab.sh: does the pointer have anything to look like while it moves? A/B on one knob, restored at the end.
#
# While a machine-driven sweep moved the cursor 720 times in 12 s, the DPU put up no new content at all (clean: shown and
# skip both stayed at 1348/1344) even though the panel keeps scanning at 120 Hz (intf1 frame counter). That is the shape of
# "the pointer is laggy": the pixels the cursor needs are not reaching the glass, so it repaints only when something else
# forces a frame. machdep.piano_dpu_clean_skip is the one knob that changes who decides a frame is unchanged, and it is a
# sysctl, so the question gets answered on the installed set instead of after a rebuild. Both legs sweep the same path, the
# counter delta says whether content moved, and the owner's eye says whether it looked smooth.
#   sh /Users/Shared/pt-skip-ab.sh [SECONDS]        default 8
D=${1:-8}
PB=/Users/Shared/piano-pointer
G() { sysctl -n machdep.piano_dpu_snapshot 2>/dev/null | sed -n -e 's/^clean: shown \([0-9]*\).*skip \([0-9]*\).*/shown=\1 skip=\2/p' -e 's/^intf1.*counters en [0-9a-f]* frame \([0-9]*\).*/panel=\1/p'; }
S() { sysctl -n machdep.piano_dpu_clean_skip 2>/dev/null; }
ORIG=$(S)
echo "clean_skip was $ORIG"
for LEG in 1 0; do
  sysctl machdep.piano_dpu_clean_skip=$LEG >/dev/null 2>&1
  echo "== leg clean_skip=$(S)"
  echo "   before: $(G | tr "\n" " ")"
  $PB sweep $D 60 2>&1 | tail -1
  echo "   after:  $(G | tr "\n" " ")"
done
sysctl machdep.piano_dpu_clean_skip=$ORIG >/dev/null 2>&1
echo "clean_skip restored to $(S)"