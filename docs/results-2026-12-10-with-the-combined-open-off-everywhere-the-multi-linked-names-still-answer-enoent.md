# 2026-12-10 - with the combined open turned off everywhere, the single-linked names still open and the multi-linked ones still do not

ul218-unionfix.img (`05ba90972aea9343...`, kernel 09:14:28, 0143 + 0144) was written at 09:31:07 and booted; `live args: MATCH`. On that
kernel every open takes the traditional `VNOP_OPEN`, because all three `batched =` sites now ask `namei_compound_available()` and
`NAMEI_COMPOUNDOPEN` is not set on the open path - grepping the tree for the flag's setter found none in `bsd/vfs/vfs_lookup.c`.

    /usr/bin/grep rc=127   /usr/bin/stat rc=127   /bin/rm rc=127   /usr/bin/ioreg rc=127
    /usr/bin/sed rc=0      /usr/bin/tail rc=0     /bin/cat rc=0    /bin/ps rc=0   /usr/bin/head rc=0   /bin/ls rc=0

against the same names on ul217 (combined open still allowed): `ioreg rc=0`, everything else identical. So the combined path is what let
`ioreg` open, and refusing it costs that without touching the failing set: the multi-linked names answer ENOENT on **both** open paths,
and `logs/ul218-com.log` (2,438 `piano-union` lines, tracing on) holds no `compound refused` line and no `vnop_open` note - the error is
produced before either instrument, inside the filesystem's own resolution of a name that has more than one link.

That is the observation that redirects the work: the open paths are not the term, so 0144 is withdrawn (`git rm` in this commit) and the
next boot changes one argument instead - `k27-volgrp-ids=0`, the id-space folding of 0083, on the ul216 kernel (`kc-ul215.bin`) that was
measured answering 127 for these names. `ul219-volgrp0` therefore differs from a measured line by that argument alone. If `grep` opens
there, the id space is the term and the fix belongs in 0083/0085; if it still answers 127, the term is inside APFS's own multi-link
resolution and the instrument has to move into the filesystem call.
