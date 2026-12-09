#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# On the board: for the five userland directories, count the files that have a directory entry but cannot be opened, split by
# link count. Uses a shell redirect instead of cat so nothing forks, which is what makes a 1900-name scan take seconds. The
# split it looks for is docs/results-2026-12-10-every-multi-linked-file-on-the-root-volume-answers-enoent.md: unreadable
# and unreadable only among files with more than one link.
#
#   sh tooling/native/link-read-scan.sh            (run on the board, e.g. through mac-lan:~/Codex/pb.sh)
#!/bin/sh
# count files that have a directory entry but cannot be opened, split by link count
for d in /bin /sbin /usr/bin /usr/sbin /usr/libexec; do
  [ -d "$d" ] || continue
  : > /tmp/hl-l.txt
  ls -l "$d" 2>/dev/null | sed -n "/^-/p" > /tmp/hl-l.txt
  t=0; b=0; bg=0; go=0
  while read p n o g s mo da ye na; do
    [ -n "$na" ] || continue
    t=$((t+1))
    if IFS= read -r -n 1 x < "$d/$na" 2>/dev/null; then
      if [ "$n" -gt 1 ]; then go=$((go+1)); fi
    else
      b=$((b+1))
      if [ "$n" -gt 1 ]; then bg=$((bg+1)); printf "BAD nlink=%s %s/%s\n" "$n" "$d" "$na" >> /tmp/hl.out
      else printf "BAD nlink=1 %s/%s\n" "$d" "$na" >> /tmp/hl.out; fi
    fi
  done < /tmp/hl-l.txt
  printf "%s total=%s unreadable=%s unreadable_multi=%s readable_multi=%s\n" "$d" "$t" "$b" "$bg" "$go"
done
echo LINKSCAN-DONE
