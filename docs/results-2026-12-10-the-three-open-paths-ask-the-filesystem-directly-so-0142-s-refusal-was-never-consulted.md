# 2026-12-10 - ul217 refused nothing: the three open paths ask `vnode_compound_open_available` directly, not 0142's wrapper

ul217-unionfix.img (`48c677be5c29d355...`, kernel built 08:50, the 0143 printf found in the image at 238,621,442) was written at 09:04:46
through the console door (`phase 2: into ABL over the console` answered in 10 s, so `reset fastboot` works now that the restart series is
installed) and booted. Grades from the COM6 shell on `Darwin Kernel Version 27.0.0: Thu Dec 10 08:50:53 CST 2026`:

    /usr/bin/grep rc=127    /usr/bin/stat rc=127    /bin/rm rc=127    /usr/sbin/ioreg rc=0

and the console (`logs/ul217-com.log`, 12,396 `piano-union` lines, so tracing was on) holds **no** `compound refused` line. The refusal
never ran, which means `namei_compound_available()` was never consulted for these opens.

Reading the tree explains it, and it also says why 0142 could never have worked. `vn_open_auth` decides the batched path three times, in
three different functions, and all three ask the filesystem capability directly:

    bsd/vfs/vfs_vnops.c:221   batched = vnode_compound_open_available(ndp->ni_dvp);   (vn_open_auth_do_create)
    bsd/vfs/vfs_vnops.c:488   batched = vnode_compound_open_available(dvp);           (vn_open_auth)
    bsd/vfs/vfs_vnops.c:615   batched = vnode_compound_open_available(dvp);           (the namei loop that then calls VNOP_COMPOUND_OPEN)

Only `vfs_subr.c:8064` asks `namei_compound_available()`, the wrapper 0142 put the refusal inside. So for an open of an existing name the
kernel still ran `VNOP_COMPOUND_OPEN` (vfs_vnops.c:548), that vnop answered ENOENT, and `goto bad` skipped the `piano_union_note()` that
0142 left after `VNOP_OPEN` at line 721 - which is exactly the signature measured on ul216 and ul217: no union-retry trace line for the
name, and no open note.

`patches/k27/0144-*.patch` (45ca2ee1) makes the three sites ask `namei_compound_available(dvp, ndp)` instead, which is the same capability
answer with the union refusal in front of it, and keeps `piano-union-compound=1` as the way to ask for the combined open back. ul218 is
that patch on the ul217 line. The grade is unchanged: `grep`, `stat` and `rm` must answer with output instead of 127, and
`piano-union: compound refused dir=/usr/bin` must appear on the console - the note is the proof that the refusal, and not a rebuild,
changed the behaviour.
