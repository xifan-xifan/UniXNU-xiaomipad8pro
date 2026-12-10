# 2026-12-10 - the 0142 refusal never fired on the covering member, because that member is its own union top

ul216-unionfix.img (`3a40afb0f31fb0d6...`, kernel cache `kc-ul215.bin` built 07:45 at head `3afa9f51`) was written at 08:11 through the
spent-retry door and booted. Its ADT carries both arguments (`piano-union-nocompound=1 piano-union-trace=1`), and the kernel proves it:
`piano_union_tracing()` returns true only when `piano-union-trace` is set, and the trace lines are printing.

Measured on that boot, from the COM6 shell (`/usr/bin/uname -v` = `Thu Dec 10 07:45:10 CST 2026`):

    /usr/bin/grep  rc=127    /usr/bin/stat rc=127    /bin/rm rc=127    /bin/egrep rc=127    /usr/bin/uptime rc=127
    /usr/bin/sed   rc=0      /usr/bin/tail rc=0      /usr/bin/printf rc=1     /bin/cp rc=64

so the refusal changed nothing for the multi-linked names. The same capture (90 s, `logs/ul216-uniontrace.log`) holds 313,156 union-retry
trace lines and all of them read `error=0`; `lookup grep`, `lookup rm`, `lookup stat` and `lookup ln` appear zero times. The open of
`/usr/bin/grep` also reaches no `piano-union: vnop_open` line, while the only `vnop_open` notes this boot are devfs `error=6` ones. So
neither the covered-volume retry nor `VNOP_OPEN` is on this path: the name resolves in the covering volume and the open is answered
inside the combined (compound) open, below the retry and before the ordinary open.

Outside the root union a hard link opens normally. A hardlinked pair was packed on the build Mac (`a` plus `b link to a`), written to the
Data volume through the gadget ssh, and read back there:

    1467638 -rw-r--r--  2 piano  staff  6 Dec 10  2026 b
    hello
    cat=0

so `nlink > 1` is not the term by itself; the term is the union at `/`, and 0142's test was aimed at the wrong member.

`piano_union_compound_refused()` returned `virt_union_top(mp) != mp`. In xnu's union mount the covering member is the mount that carries
`MNT_UNION` at `/`, and `virt_union_top()` answers that mount with itself - the same reading the earlier 0083/0085 hunks take when they
write `virt_union_top(vp->v_mount) == vp->v_mount ? va.va_fsid : ...` for st_dev. Every directory of the covering volume therefore
compared equal and kept the combined open, which is exactly where the ENOENT is generated. `patches/k27/0143-*.patch` refuses on either
side of a union (`MNT_UNION` on the covering member, a different `virt_union_top` on a covered one), keeps
`piano-union-compound=1` as the way to ask for the combined open back, and names the first 40 refusals so the grade can see the refusal
firing rather than infer it.

To be graded on the ul217 boot: `/usr/bin/grep -c . /etc/hosts` answers a count instead of ENOENT, the same for `/usr/bin/stat -f %Su
/dev/console` and `/bin/rm`, launchd stops printing `Missing executable detected`, and `piano-union: compound refused dir=/usr/bin`
appears in the console. A build is not a boot: none of this is accepted until the tablet says so.
