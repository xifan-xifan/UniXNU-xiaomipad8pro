# 2026-12-12 - pad1's factory GPT is on this machine after all, and here is the 85 GiB restore plan

This corrects a claim in `docs/results-2026-12-12-erase-userdata-answers-okay-and-leaves-the-data-intact-so-the-head-has-to-be-written.md`
(section 4): "there is no pre-project GPT for this unit to copy". It is wrong, and the unit's own factory table is verified on this
machine, which also corrects "Android's capacity is `userdata`, which was always its own 376.27 GiB": the stock table gives `userdata`
461.27 GiB, and the table the installer wrote shrank it by exactly the 85 GiB the three macOS partitions took.

## 1 What was verified, read-only, on 2026-12-12

`out/rollback-3.0.309-gpt/stock-gpt-head.bin` (24,576 B) and `stock-gpt-tail.bin` (20,480 B) re-hash to the digests
`docs/results-2026-11-30-recovery-assets-on-this-machine.md` recorded for this unit's stock pair: head
`9c096761ee7b9c12c1a5c3ef3f100bc27abccbbafb798a141aa4320eb81af25d`, tail
`f8b53b4538913ccf2ac385d8bd87eb8ad689aa3f439222480a95d05c625ca4fe`. Those are the bytes read off pad1 on 2026-11-21 while it still
carried the factory table
(`docs/results-2026-11-21-maintenance-gpt-preflight.md`, `docs/results-2026-11-21-direct-gpt-readback.md`), before the candidate pair
(`12710135635beee2...` / `9acf2225...`, the table on the unit since 2026-11-21 and saved in
`out/rollback-3.0.309-gpt/candidate/` and `tooling/persist/common.py`) went on. `tooling/persist/piano_309_gpt_write.py` is the
pad1-specific writer for exactly this pair: backup copy first, readback required before the primary.

Parsing the stock head confirms it is a factory table: 34 entries, `FirstUsable 6`, `LastUsable 124552186`, `userdata` (GUID
`1b81e7e6-f50d-419b-a739-2aeef8da3335`) at LBA 3632128 running to `124552186` = 461.27 GiB on a 124,552,192-LBA disk, and no `esp`,
`linux_data` or `linux_rootfs` entry at all.

The cross-check against the second unit's untouched table, captured yesterday
(`out/unit-probe/9bcdfed5/gpt-head.bin`, `docs/results-2026-12-12-the-second-unit-measured-24-gib-1-tb-and-a-stock-table-of-its-own.md`),
is structural: both are 34 entries with identical starts, identical `userdata` GUID and start, both ending at disk end - 6, differing
only where the disks differ (pad1 461.27 GiB, pad2 969.5 GiB) and in four entry GUIDs that Xiaomi's tool randomises per unit (the two
entries at 512-767/768-1023 and the two at 52738-52769/52770-52801 are swapped between the two tables; the type GUIDs are the same set).
So pad1's stock pair is authentic factory data for this unit, not a borrowed table.

## 2 The write plan (needs the owner's one confirmation; a GPT write)

1. pad1 in, `adb reboot bootloader`; boot its prepared maintenance image
   (`out/persistent/maint/pad1-7ccdd855/prepared.img`); `tablet.sh` is already staged by the bootstrap (base64 over the telnet shell,
   the channel that works while inbound HTTP to the PC is blocked).
2. Read the device's current GPT pair and require it to be the candidate pair (`12710135635beee2...` head, `9acf2225...` tail).
   Anything else stops the plan: the table on the unit is no longer the one the rollback was designed around.
3. Serve the two stock fragments to the tablet the same way (gzip + base64 chunks over telnet; both fragments are mostly zeros),
   sha256-verified on the tablet against `9c096761...` and `f8b53b45...`.
4. Write in `piano_309_gpt_write.py`'s order: the tail fragment (`f8b53b45...`) onto `sda` at LBA 124552187
   (byte offset 510,165,757,952 = 510,165,778,432 - 20,480), read it back, require the digest; then the head fragment
   (`9c096761...`) onto `sda` at LBA 0, read back, require the digest. A primary mismatch rewrites the primary from the same file;
   the unit never loses a bootable table, because the candidate pair stays on this machine and can be written back the same way.
5. Exit to ABL, reboot: HyperOS must come up, and a follow-up `map` must show the stock table (no `esp`/`linux_*` entries,
   `userdata` 3632128-124552186) and slot `_a`.

## 3 What happens to /data afterwards

The GPT entry grows to 461.27 GiB, but the f2fs superblock inside `userdata` still describes the shrunk size. Two endings:

- If `userdata` carries no user data yet (it was wiped on 2026-12-12 and the wizard is unfinished): the proven 12-12 procedure -
  write 64 MiB of zeros over the head, reboot, let Android rebuild `/data` - now rebuilds it at the full size. This is the default.
- If user data is back on the unit: `resize.f2fs` grows the filesystem in place after the GPT write; no wipe.

Nothing else about pad1 changes: Android partitions #1..#33 keep their LBAs and GUIDs (stock and candidate differ in 153 bytes),
the A-slot boot set stays as the teardown left it, and the 29 GB class of data on the second unit is not touched by this plan.

---

简述：pad1 的出厂 GPT 一直就在本机（`out/rollback-3.0.309-gpt/stock-gpt-*.bin`，哈希与 11-30 记录一致，是 11-21 在出厂表状态下从机上读的），
12-12 文档里"没有项目前 GPT"的说法是错的；出厂表里 `userdata` 是 461.27 GiB，装机时的那版表把它缩了 85 GiB 去放三个 macOS 分区。
与新平板昨天转的出厂表逐结构对过：34 个条目、起点、userdata 的 GUID 与起点全同，只有按盘大小不同的末 LBA 和小米随机化的四个条目 GUID 不同。
恢复方案就是写回这一对（先备后主、每步回读校验、失败可写回现在这张候选表），写完 `userdata` 条目恢复全尺寸；`/data` 若还没有用户数据就按
12-12 验证过的"写零打头 + 重启重建"拿回全部 85 GiB，有数据就 `resize.f2fs` 原地扩。这是 GPT 写入，等所有者一句确认再动。
