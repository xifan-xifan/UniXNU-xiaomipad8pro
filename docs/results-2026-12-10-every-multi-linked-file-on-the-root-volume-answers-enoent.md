# 2026-12-10 - every multi-linked file on the root volume answers ENOENT, and 407 of them are the board's userland

The nightly round found that `grep`, `ioreg`, `pgrep`, `rm`, `ln`, `chown`, `mount`, `uptime`, `base64`, `unzip` and `python3` cannot be run on the installed
`ul206-net188`: the name is there with the right size, mode, owner and link count, and opening it answers `ENOENT`. `exec` therefore reports 127 while `sed`,
`awk`, `cat`, `ls`, `ps` and `sysctl` in the same directories work. This is what silently emptied the `daily-checks` ioreg/grep legs (see the 2026-12-10 handoff
entry: a `reports=0` NOTE was that empty output, not a healthy board).

## The split is exact: more than one link, more than one name, no data

Scanned on the board with a read per name (no `grep` needed, `tooling/native/link-read-scan.sh`, one shell redirect per name so nothing forks):

```
/bin         total=37  unreadable=6    unreadable_multi=6    readable_multi=0
/sbin        total=53  unreadable=12   unreadable_multi=12   readable_multi=0
/usr/bin     total=894 unreadable=340  unreadable_multi=340  readable_multi=0
/usr/sbin    total=196 unreadable=7    unreadable_multi=7    readable_multi=0
/usr/libexec total=399 unreadable=3    unreadable_multi=3    readable_multi=0
```

Not one single-linked file fails and not one multi-linked file works. The whole 27.3 OS volume carries 41,351 multi-linked files (1,748 MiB), so the same failure
surface reaches far past these five directories; 39 of the 407 names here are readable on the board only because the SystemOS layer carries that name too.

## What it is not

- The image: the same volume mounted read-only on the Mac (`sudo mount_apfs -o ro /dev/diskNs1 /tmp/os`) opens `/usr/bin/grep` and `/bin/rm` fine, and the
  file ids match the board exactly (`/bin/rm` = `/bin/unlink` = 1152921500312619765 on both).
- The kext: the board loads `com.apple.filesystems.apfs (3288.60.7)`, which is the 27.3 System volume's own build.
- Snapshots: the volume has none, on the board or in the IPSW (`diskutil apfs listSnapshots` answers none), so no snapshot-held object record is involved.
- A plain union mount: on macOS 27.2.1, the SystemOS cryptex read-only over the OS volume with `mount_apfs -o ro -o union` opens the lower layer's
  `/usr/bin/grep` (nlink 5) fine. The board's union is the k27 kernel's (`union-hide-lower=1`), which is the difference.
- Making links: `cp -l` on the board's Data volume produces an nlink 2 pair whose both names read fine.

What is left is the read-only union the k27 kernel puts at `/`: a name whose APFS data record is shared by several names never reaches that record. Files the
SystemOS layer carries itself are exempt whatever their link count - `/System/iOSSupport/.../WebCore.framework/.../CodeResources` has nlink 62 and reads fine
from that layer, while every shared name served by the OS volume underneath fails.

## What is in place now, and what that does not fix

`tooling/native/piano-bin-install.sh` reads the 407 real files off the OS volume on the build Mac and lays them under `/private/var/piano-bin/<dir>/<name>` on
the board's Data volume, byte-identical, and the self-test passes (`ioreg -l | grep -c IOKit` returns 14, `pgrep -x WindowServer` returns 157). Board-side probes
have to put the five directories on PATH, which is what `mac-lan:~/Codex/pb.sh` does from now on. Data survives reboots, so this stays.

That is a workaround, not a fix. It does not help a system service that execs an absolute path, and it does not cover the 41k shared names outside these
directories - which is the current best explanation for the blank vibrancy surfaces and the empty desktop widgets: an assets/resource record that opens as
ENOENT paints nothing. Two real fixes are open: carry those names in the SystemOS layer (`tooling/k273/make-systemos-variant.sh` clones the window while keeping
the pinned volume UUID, so the ADT's `owner-systemos-uuid` stays valid) or teach the union lookup to resolve a shared object record. The second is the real one.
