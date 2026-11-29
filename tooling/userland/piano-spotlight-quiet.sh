#!/bin/sh
# piano-spotlight-quiet: keep Spotlight off on the volume that holds /Users, so a boot does not spend its first
# minutes indexing it. Seen 2026-11-29 on the boot storm's own census (/private/var/tmp/piano-storm-census.txt):
# at boot+5 min the runnable list is `11 mdworker_shared` deep with `CPU usage: 55.82 % user, 44.17 % sys,
# 0.0 % idle` and load1 between 272 and 539, while `mdutil -s /` says "Indexing disabled" and
# `mdutil -s /System/Volumes/Data` says "Indexing enabled". The volume under /Users is the one being indexed,
# and each boot starts it again; a 25 GiB store plus a desktop of test markers is enough to saturate eight CPUs.
# File search is the price, and it is a deliberate one here: the lag being measured is this pad's own. The owner
# can take Spotlight back with `mdutil -i on /System/Volumes/Data`, and this script keeps whatever state it finds
# under "unknown" (a volume that does not answer is left alone).
#
# com.unixnu.piano-spotlight-quiet (RunAtLoad, LaunchOnlyOnce: once per boot; nothing to do once indexing is off).
# PIANO_MDUTIL names the mdutil to run, PIANO_VOLUME the volume: the host test uses both against a stub.

MDUTIL=${PIANO_MDUTIL:-/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/Metadata.framework/Versions/A/Support/mdutil}
[ -x "$MDUTIL" ] || MDUTIL=$(command -v mdutil)
VOL=${PIANO_VOLUME:-/System/Volumes/Data}
say() { echo "piano-spotlight-quiet: $*"; logger -t piano-spotlight-quiet -- "$*" 2> /dev/null; }

if [ ! -x "$MDUTIL" ]; then say "mdutil not found: left as it is"; exit 1; fi

state() { "$MDUTIL" -s "$VOL" 2> /dev/null | tail -1 | sed 's/^[[:space:]]*//'; }

case "$(state)" in
  *disabled*) say "indexing is off on $VOL already"; exit 0 ;;
  *enabled*)  : ;;
  *)          say "indexing state of $VOL is not readable: left as it is"; exit 1 ;;
esac

"$MDUTIL" -i off "$VOL" > /dev/null 2>&1
after=$(state)
case "$after" in
  *disabled*) say "indexing off on $VOL: a boot no longer spends its first minutes in mdworker" ;;
  *)          say "indexing still reads '$after' after the write: reported, not retried"; exit 1 ;;
esac

exit 0
