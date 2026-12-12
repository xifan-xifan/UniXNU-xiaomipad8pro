# 2026-12-12 - `erase userdata` answers OKAY and leaves the data intact, so the head has to be written

Board `7ccdd855`, installed set `ul257-blendalpha.img`, owner instruction 21:2x: 拆成只有安卓并清空数据。The plan and the verified
backups are in `WRITE-PLAN-android-teardown.md`; this is what actually happened on the wire, because two of its steps behaved
differently from what fastboot said.

## 1 The Android boot triplet went back, and this ABL has no readback

`tools/piano-switch.py` (upstream, imported under `out/tmp-upstream-mainline/`) runs unmodified on Windows with
`out/pt33/platform-tools` on PATH. Two things it needs that the docs do not mention: the `--rollback` directory must carry its own
`SHA256SUMS` with exactly the three `NAMES` (an extra line for another file is ignored, an empty line is a crash), and this ABL
answers `getvar max-fetch-size` with nothing, so the RAM readback the tool suggests at the end is not available:

    product piano / unlocked yes / current-slot a / is-userspace no
    partition-size boot_a 0x6000000  init_boot_a 0x800000  vendor_boot_a 0x6000000
    Sending/Writing init_boot_a, vendor_boot_a, boot_a  all OKAY
    -> adb: 7ccdd855 device, OS3.0.309.0.WPYCNXM, sys.boot_completed=1, ro.boot.slot_suffix=_a

Desired set `retained/backups/android-set` (boot `ec345e82`, init_boot `15b8ea5d`, vendor_boot `26d3269b`), rollback set
`out/persistent/teardown-rollback-macoset` (boot `a3dd49b0`, init_boot `56197797`, vendor_boot `7f766f1d`).

## 2 `erase userdata` and `erase metadata` are lies on this ABL

    21:33:06 erase userdata   Erasing 'userdata'  OKAY [ 0.179s]
    21:33:06 erase metadata   Erasing 'metadata'  OKAY [ 0.138s]

and after the reboot that followed, read from the running system:

    stat -c %y /data                      2026-09-06 17:17:45     (a format would date it today)
    df -h /data | tail -1                 376G 12G 364G 4%
    settings get global device_provisioned 1
    adbd                                    up: unauthorized, then device

Nothing was erased. 0.18 s for a 376 GiB partition is a single UNMAP, and this UFS does not return deterministic zeros, so the old
f2fs - superblock at 1024, checkpoint and node trees - is still readable and `init` mounts it as if nothing had happened. The same
holds for `metadata`, which Android went on mounting as `/metadata` afterwards. An unattended round must not trust the OKAY: the check
that costs nothing is `/data`'s own date, or whether adbd is still there.

## 3 What did clear it

64 MiB of zeros flashed over the head of `userdata`, then a reboot:

    Sending userdata (65536 KB) / Writing userdata   OKAY
    -> adb: no device at all five minutes later, PnP: Xiaomi Pad 8 Pro present and enumerating

The f2fs superblock and checkpoint area are gone, so the old filesystem is not mountable, and `/data` is inlinecrypt: the keys lived
with the data that was destroyed, so the blocks behind the head are not readable again either. The absence of adbd is the signature of
a fresh system (no developer options to turn it on) against the old one, where adbd answered within a minute. This is the route to use
next time, and it needs no key presses; a fresh system then shows the setup wizard, which is the owner's to walk through.

## 4 How much space macOS actually held, and who could use it

LUN 0 is 475.1 GiB (4 KiB LBAs, `12710135635beee2...` unchanged across all 145 pre-write backups):

| partition | LBA | size |
| --- | --- | --- |
| `userdata` | 3632128-102269695 | 376.27 GiB |
| `linux_rootfs` | 102269696-107512575 | 20.00 GiB |
| `linux_data` | 107512576-124289791 | 64.00 GiB |
| `esp` | 124289792-124551935 | 1.00 GiB |

Inside `linux_data` the Data store claimed LBA 117735999-124027647, 24.0 GiB. All three partitions were erased at 21:40
(`esp`, `linux_data`, `linux_rootfs`, each OKAY) and HyperOS came back unchanged, because HyperOS never had them: `/proc/mounts` has no
entry for any of the three and no fstab under `/vendor/etc` names them. So the erases release macOS's claim on 85 GiB - and they do not
enlarge Android's usable capacity by one byte, because Android's capacity is `userdata`, which was always its own 376.27 GiB.

Handing that 85 GiB to `userdata` means a GPT rewrite, and there is no pre-project GPT for this unit to copy: the earliest backup on
file (2026-11-28) already contains the three partitions, and `out/unit-profile/piano-7ccdd855-shim.json` pins exactly this geometry
while a reference unit carries a different GPT hash with `rootfs_first` at 56060928. The reference has to come from an untouched unit of
the same SKU, which is what the first read-only dump of the second pad should be.

## 5 What is still reversible

`out/persistent/teardown-rollback-macoset` holds this unit's macOS boot triplet with hashes verified, and the ESP sets are on the PC
(`ul257-blendalpha.img` installed tonight, `ul258-pixelalpha.img` `04cced30...` built after it). Going back to macOS is that triplet
through the same tool in the other direction plus an ESP write, per persistent-boot.md's macOS line - only the data is gone for good.

`04e6382f` counted outstanding views on `descriptor_` only, and its first build came back red on the board test because the host stub
has no retain count on `IOMultiMemoryDescriptor`; `16831597` guards it the way the `descriptor_` side was already guarded, so the
decision stays graded through `NativeAdrenoViewOutstanding` and the count itself stays a board-only reading.
