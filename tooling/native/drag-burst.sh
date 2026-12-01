#!/bin/sh
# A burst of panel-scanout shots with their sizes, so "the screen is frozen" becomes a set of hashes.
#   sh drag-burst.sh 8 120     eight shots, 1.2 s apart
# gop-shot refuses a frame while the scanout is still changing, so a 0-byte entry means "it refused", not "black panel".
cd /Users/Shared || exit 1
n=${1:-8}; gap=${2:-120}
i=1
while [ "$i" -le "$n" ]; do
  rm -f f-$i.png
  /usr/local/bin/gop-shot /Users/Shared/f-$i.png >/dev/null 2>&1
  sleep 0.$gap
  i=$((i+1))
done
for f in f-*.png; do wc -c < $f | tr -d ' ' | tr '\n' ' '; echo $f; done
rm -f frames.tgz
tar czf frames.tgz f-*.png
wc -c < frames.tgz | tr -d ' '
