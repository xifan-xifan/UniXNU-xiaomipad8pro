# 2026-12-10 - the open-only half of the multi-link ENOENT: a compound open never reaches the union retry

The 06:4x note (`docs/results-2026-12-10-every-multi-linked-file-on-the-root-volume-answers-enoent.md`) narrowed the failure to
open time: `stat` of the name answers, `open` of the same name answers ENOENT. This round put numbers on that and found the code
path, on the installed `ul206-net188`, reached over PianoDwc3's USB user pipe (COM6) because the Wi-Fi lease answers nothing while
`ifconfig en0` still reads `status: active`.

## The measurement

`tooling/native/union-probe/unionprobe.c`, built on the build Mac, ad-hoc, pushed to the board and run as root. Three `open`
flavours and the file-id form, with `lstat` first so the name is resolved and cached before any open is attempted:

```
/usr/bin/grep      mode=100755 nlink=5 size=251680 dev=16777219 fileid=3179955131252748
   open RDONLY       -> No such file or directory
   open SYMLINK      -> No such file or directory
   open EVTONONLY    -> No such file or directory
   openbyid_np id=3179955131252748 -> Operation not permitted
/usr/bin/sed       mode=100755 nlink=1 size=268256 dev=16777219 fileid=3184396127436812
   open RDONLY       -> OK, read1=1
   open SYMLINK      -> OK, read1=1
   open EVTONONLY    -> OK, read1=1
   openbyid_np id=3184396127436812 -> Operation not permitted
```

Three things fall out of it. `O_EVTONONLY` asks the kernel for nothing but a reference (no read, no write, no data), and it fails
too, so the error is not about reading a shared data record. `O_SYMLINK` fails the same way, so it is not a permission or vnode-type
check either. And `openbyid_np` answers EPERM for a single-linked file as well, which makes it useless as an instrument here. The
last two lines of the earlier scan still hold: `paste` and `join` (nlink 1) read fine in the same directory, `egrep` and `sum` do not.

## The path, in the tree that builds

`open()` is the only caller that sets `NAMEI_COMPOUNDOPEN`, and `namei_compound_available()` (bsd/vfs/vfs_lookup.c) returns
`vnode_compound_open_available(dp)` only in that case. With it set, `lookup1()` returns at `ISLASTCN` with `NAMEI_UNFINISHED` -
before the `lookup_error:` block that carries the union retry, including the two k27 fixes for the SystemOS-over-OS union at `/`
(baseline 0015 and 0024). So an open of a name the covering volume does not carry is handed to one filesystem as a combined
lookup-and-open, and that volume answers ENOENT for a name only the covered volume has. `stat`, `lstat` and `getattrlist` take the
ordinary lookup, walk into the covered mount, and answer, which is exactly the asymmetry the scan measured.

Why link count appeared to be the variable: it is the proxy, not the cause. The names that fail are the ones the OS volume carries
alone, and on this volume that is what a shared object record looks like from userland.

## What was changed, and what is still open

`patches/k27/0142-k27-a-compound-open-skips-the-union-retry-and-answers-enoent-for-covered-names.patch` (repo `a75a170c`):
`piano-union-nocompound=1` refuses a compound open wherever `virt_union_top(vp->v_mount) != vp->v_mount`, so the open is resolved
the ordinary way and reaches the union retry; `piano-union-trace=1` prints stage, error, whether the open was batched, the mount
and the path for every `VNOP_OPEN` failure and every union traverse. Both default off, so an image without the arguments behaves
as before.

The mechanism is inferred from the code plus an open-only asymmetry; it is not yet proven on hardware. The kernel that carries it
(ul214, from `213eaa87` + the re-anchored restart series + 0142, `k27-patch-presence.py` 73/73) has to boot, and the verdict is
narrow: `/usr/bin/grep` opens and executes, `who` on the console reads `piano` after auto-login, and launchd stops printing
`Missing executable` every five seconds. If grep still answers ENOENT, the trace names the stage instead, and this file gets a
follow-up rather than an edit.