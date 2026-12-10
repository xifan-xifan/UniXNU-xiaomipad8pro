# 2026-12-10 - `k27-volgrp-ids=0` opens the multi-linked names: the folded file-id space of 0083 was what answered ENOENT

One argument, one kernel. ul219-volgrp0.img (`4c93d7cdf68a1a94...`) runs the **same kernel cache as ul216** (`out/k27/kc-ul215.bin`, built
07:45, `Darwin Kernel Version 27.0.0: Thu Dec 10 07:45` on the board) on the same base, and carries one extra argument on the line:
`k27-volgrp-ids=0`, the off switch for 0083's folded id space. `live args: MATCH`.

The names that could not be opened on ul216 (same kernel, no such argument) and their return codes here:

    /usr/bin/grep rc=2 (usage, from its own argv)   /usr/bin/stat rc=0   /bin/rm rc=64   /usr/sbin/ioreg rc=0   /usr/bin/sed rc=0
    /usr/bin/grep -c . /etc/hosts -> 9

and the process list of the same boot answers the question the login window had been asking since 12-09:

      158 WindowServer   161 loginwindow   1257 Dock   1263 Finder   1314 com.apple.dock.extra

Finder and Dock - a real GUI session, first one on this line. The open failure was never in `open()` at all: 0083 makes the root report
one file-id space across the paired volumes, and an object reached through that folded space is resolved by id, which is the resolution
that answers ENOENT for every object with more than one link - 41,351 names, `grep` and `mount` included. The three open paths, the
compound open and the union retry were all downstream noise, which is what ul217 and ul218 measured.

What this does not settle, in the order it should be settled: 0083 exists because CoreServices names objects of the System and Data
volumes by (volume, file id) when the root reports `VOL_CAP_FMT_VOL_GROUPS`, so with the fold off, app launches, bookmarks and
Spotlight have to be graded rather than assumed (0085's volfs paths are the other half of by-id resolution and may be the real fix -
`openbyid_np` answering EPERM on every id is a symptom worth reading again). Modes 1 and 2 of `k27-volgrp-ids` are the middle settings
the patch already defines. And the daily line now has to say `k27-volgrp-ids=0` out loud, because the compiled default is 3.
