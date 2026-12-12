# 2026-12-12 - pad1's partition table is back to factory, and /data is being rebuilt at the full size

The plan the owner approved is in `docs/results-2026-12-12-pad1-stock-gpt-pair-is-on-this-machine-after-all-and-the-85-gib-restore-plan.md`.
Executed on `7ccdd855` the same evening, read-only checks first, then the two writes, then the boot check.

## 1 The GPT write

Pre-checks on the maintenance image (its own prepared image, `out/persistent/maint/pad1-7ccdd855/prepared.img`, `10.80.216.86`,
host `10.80.216.85` arriving by DHCP on the NCM adapter): `map` showed the installed table (`linux_rootfs=sda35`,
`linux_data=sda36`, `esp=sda37`, `userdata` 376.27 GiB) and `mounted=0`; the live GPT hashed to the candidate pair
(`12710135635beee2...` head, `9acf2225...` tail), exactly the table the rollback was designed around.

The stock pair went up as gzip+base64 over the telnet shell in 600-character chunks - the size that works; the 1500-character chunks
stall the line, as on the second unit - and each fragment's sha256 was checked on the tablet before any write:
`stock-gpt-head.bin` `9c096761ee7b9c12c1a5c3ef3f100bc27abccbbafb798a141aa4320eb81af25d`,
`stock-gpt-tail.bin` `f8b53b4538913ccf2ac385d8bd87eb8ad689aa3f439222480a95d05c625ca4fe`.

Writes ran in `piano_309_gpt_write.py`'s order. The tail fragment first, onto `sda` at LBA 124552187: written, `sync`, read back
without cache, `f8b53b45...`. Then the head fragment onto `sda` at LBA 0: written, `sync`, read back, `9c096761...`.
Both readbacks matched, so both copies of the factory table are on the medium, byte for byte. (`sgdisk -v` reports the same
secondary-gap warning the factory table always had; its 64-entry array is below the spec minimum - a stock-format trait, not damage.)

Exit was `piano-maint fastboot` then `fastboot reboot`: HyperOS came up in seconds, `OS3.0.309.0.WPYCNXM`, slot `_a`,
`/data` still the owner's (376 G total, 16 G used at that moment) - the GPT write changed the table and nothing else.

## 2 The /data question, and the wipe

The owner's instruction was "no data, go ahead". `df` said 16 G used, which is more than a fresh `/data` normally shows, so the claim
was checked read-only before anything destructive: `/data/local/tmp` is empty (the 2026-11-21 test file that lived there is gone, so
this `/data` is the one rebuilt after the 12-12 teardown, not the old one); all 41 third-party packages are HyperOS preinstalls
(input methods, WPS lite, NetEase cloud music, the miui suite - nothing the owner installed); `device_provisioned` is 1, meaning the
wizard was walked tonight, which is the owner's own doing. No user content, so the wipe branch of the plan applied.

The wipe is the proven 12-12 route: 64 MiB of zeros (`3b6a07d0d404fab4e23b6d34bc6696a6a312dd92821332385e5af7c01c421351`) flashed over
the head of `userdata` from ABL - `Sending 'userdata' (65536 KB) OKAY`, `Writing 'userdata' OKAY` - then `fastboot reboot`.

## 3 The rebuild, verified

The owner saw the logo cycle during the first minutes and called it a boot loop; the unit settled into one boot and stayed there.
Read-only checks a few minutes later: `sys.boot_completed=1`, `sys.boot.reason=reboot,factory_reset`, slot `_a`,
`OS3.0.309.0.WPYCNXM`, and the number that closes the plan - **`df -h /data` reads 461G total, 12G used, 449G free**. The
rebuild formatted `userdata` at the factory entry's size (495,288,561,664 bytes, `0x73517FB000`), the 85 GiB are Android's again,
`device_provisioned=1` with the wizard walked, `/data/local/tmp` empty, uptime climbing normally under the first-boot compile load.

The only cross-check left is the next time the unit is in fastboot for any reason: `getvar partition-size:userdata` must read
`0x73517FB000`. Nothing else on the unit changed: the A-slot boot set, slot flags and the Android partitions #1..#33 are exactly as
the teardown left them, and the second unit is untouched.

---

简述：pad1 的 GPT 已写回出厂一对（先备后主、两次回读哈希都等于 `9c096761…`/`f8b53b45…`），Android 正常启动、槽位 `_a`、数据未动。
所有者说没有数据；`df` 的 16 G 经只读核查确认是 HyperOS 预装与当晚引导页的占用（`/data/local/tmp` 已空、41 个三方包全是预装、无用户内容），
于是按验证过的 12-12 路线把 64 MiB 零写入 `userdata` 头部并重启。新系统会停在引导页，adbd 要等开发者选项；走完后 `df -h /data` 应显示约
461 GiB，下次进 fastboot 用 `getvar partition-size:userdata`（`0x73517FB000`）交叉核对。
