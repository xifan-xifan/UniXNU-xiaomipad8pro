# 2026-12-12 - the second unit measured: 24 GiB, 1 TB, a stock table of its own

Read-only only. Nothing on `9bcdfed5` was written: no GPT change, no partition write, no persistent image. The unit went
through ABL fastboot (`adb reboot bootloader`), a RAM boot of the per-unit maintenance image (`fastboot boot`), and a
`reboot` back out. Captures live in `out/unit-probe/9bcdfed5/` (gitignored; their hashes are below), profiles in
`out/profiles/9bcdfed5*.json`.

## 1 What the unit is

| fact | reading | where |
| --- | --- | --- |
| serial / product / model | `9bcdfed5` / `piano` / `25091RP04C`, `hw-revision:20000`, `variant:SM UFS` | `getvar-all.txt` |
| unlocked, slot state | `unlocked:yes`, current slot a, `slot-successful:a=yes` / `slot-retry-count:a=6`, slot b successful:no / retry 0 | `getvar-all.txt` |
| build | `Xiaomi/piano/piano:16/BP2A.250605.031.A3/OS3.0.309.0.WPYCNXM` - the build the goal keeps, and the build pad1 ran (`docs/results-2026-11-20-live-userdata.md`) | `getprop.txt` |
| RAM | `MemTotal 23639304 kB` in the maintenance image (`23852152 kB` in Android) -> the 24 GiB class; System RAM tops out at `0xdffffffff` | `system-ram.txt` |
| LUN 0 | `sda`, 4096-byte LBAs, 257,780,736 LBAs = 1,055,869,894,656 B | `map.txt` |
| capacity class | 1TB band. Not a *measured* count: the measured 1TB unit is 257,933,312 LBAs, 152,576 (596 MiB) more | `out/profiles/9bcdfed5.json` |
| Android placement | `userdata` = `sda34` at 512-byte 29057024, size 2033188824 -> LBA 3632128, the stock rule; `df` shows 969 G with 29 G used (f2fs over `dm-56`) | `map.txt`, Android |
| installed partitions | `esp`, `linux_data`, `linux_rootfs`, `macos_root_a/b`, `macos_store`, `shared_data` all `none` - a stock table, so this unit is also the untouched-SKU reference pad1 never had | `map.txt` |
| GPT, both copies | head LBAs 0-33 sha256 `936956bedfacbf3d...` (139,264 B), tail LBAs 257780731-257780735 sha256 `15c06de5a7d53cbc...` (20,480 B); each byte block hashed on the device and re-read, then compared | `gpt-head.bin`, `gpt-tail.bin` |

Boot set, hashed on the device (`tablet.sh hash`, page cache dropped first):

| partition | node | sha256 (16) | what that value is |
| --- | --- | --- | --- |
| `boot_a` | `sde13` | `7c444a2d6aa930cd` | pad1's stock Android boot, recorded on 2026-11-19/20/28 - the two units carry the same Android boot |
| `vendor_boot_a` | `sde23` | `7f766f1d728c39d7` | pad1's, and the stock package's |
| `init_boot_a` | `sde28` | `156400bb09dc9a9a` | the stock OS3.0.309 package's `init_boot.img` (`docs/results-2026-11-20-storage-layout-recovery.md`). pad1's captured `init_boot_a` is `56197797f2ec9987`, which is *not* that file: the two units' A-slot init_boot differ, so no cross-unit restore |
| `boot_b` | `sde47` | `394a7d38f5ecfe3e` | slot B, different from slot A |

Only hashes were taken; the bytes of `boot_a` and `init_boot_a` were not copied off (section 4). Its `boot_b` (`394a7d38`) matches no retained digest either, which settles the third set in the record:
`retained/backups/android-set` (`ec345e82` / `26d3269b` / `15b8ea5d`) is pad1's slot-B pair from the 2026-11-16 dump
(`retained/backups/android-set/stock-unit.json`), the bytes pad1 now runs. No triplet crosses units. Its own bytes are the
rollback for this unit: for `boot_a` and `vendor_boot_a` verified local copies of the same digests exist
(`out/backup-20261125/`), for `init_boot_a` `156400bb...` no local bytes were found.

Profiles: `unit_probe.py --from-json out/unit-probe/9bcdfed5/probe.json --serial 9bcdfed5` reports `stock`, LUN 0
257,780,736 blocks (1TB), RAM 24 GiB, panel `?` (sha `55e74e96e79963f9`). `detect-unit.py` on the same saved facts now
returns `verdict: OK` (sha `6987962835984fae`) with the 1TB default policy `triple-os`: `userdata` 128.00 GiB, `esp`
2.00 GiB, `macos_data` 513.02 GiB, `linux_rootfs` 128.00 GiB, `shared_data` 196.47 GiB, Data seed 512 GiB,
`data-store-lba` 37713919, ESP `-H` 37187584, store bounds 37713919..172197887. Those sizes are the class default, not a
decision: the owner picks them, and the 29 GB of real Android data on this unit cannot survive the `userdata` resize
(f2fs does not shrink), so the layout step is his call, not ours.

## 2 What the answer to "24 GB + 1 TB, also OK?" is

Yes, and it is the class the tooling already names (`docs/persistent-boot.md:138` lists "a 24 GB/1 TB CSOT unit"). Three
things follow from the reading rather than from the class name: the XNU window is capped at 13 GiB
(`docs/bringup-debugging.md:37`), so 24 GiB of DDR is no new constraint; every offset comes from this unit's own probe,
never from pad1's `out/unit-profile/piano-7ccdd855-shim.json`; and the panel is the open item - the CSOT `42-02-0a`
on-command and PPS are *not* carried in-tree (`data/panel/README.md:30`), while the vendor could not be read on this
unit through any path available in the maintenance image (`/sys/kernel/debug` is not mounted, `/sys/class/gpio` absent,
ABL has no panel key). The panel bytes are the first real prerequisite before a display claim on this unit.

## 3 The Windows end of the maintenance session

The per-unit image was prepared from the pinned stock image for this serial: `out/persistent/maint/prepared.img`, sha256
`d1345b79fa53cf39...`, cmdline with `androidboot.serialno=9bcdfed5`, identity `10.80.254.214` / host `10.80.254.213`
(`02:00:00:00:fe:d4` / `fe:d5`). pad1's pair is kept in `out/persistent/maint/pad1-7ccdd855/`. The host side needed no
address work: the NCM adapter (`以太网 5`, `02-00-00-00-FE-D5`) already carried `10.80.254.213/30` with
`PrefixOrigin=Dhcp`, so `maint-link-ip.ps1` had nothing to add.

Inbound to the host is a different story. The tablet's `wget` of `tablet.sh` never reached `http.server` bound to
`10.80.254.213:8000` - the server logged only the host's own request - while host-to-device ping and TCP/2323 both
worked, which is the shape of a Windows inbound block on that adapter rather than a broken link. So the bootstrap went a
different way: 30 `printf` chunks of base64 through the telnet shell (a 1500-character chunk stalls the line and the
shell never sees a complete command; 600 characters is the size that works), decoded with BusyBox `base64 -d`, and the
tablet's own `sha256sum` returned `ed6a8160a5f4d220...`, the host's digest for `tooling/persist/tablet.sh`. Every capture
in section 1 came through that channel with no port other than 2323.

What that channel cannot do is bulk transfer: `tablet.sh send` (and the 9000 receiver) is inbound to the host as well,
which is why the boot images were hashed but not copied. A one-time inbound allow rule for the maintenance /30 is on the
critical path before any install session, and adding it needs elevation.

## 4 The exit from the RAM image

`reboot` over the maintenance shell at 22:4x left the unit silent: four minutes later no adb, no fastboot, and no PnP
entry for any of the usual vendor IDs. Nothing was written, so the state cannot be a bad image on disk; it needs eyes on
the screen and, if it is stuck, a long power hold (or power + volume-down to ABL). This is the same exit pad1 took
routinely, so it is worth repeating on this unit once the screen is known.

## 5 Next

1. Read the unit's state, then re-take the boot-set bytes off it (`send` after the inbound rule) so the rollback is bytes
   and not just digests.
2. Owner's sizes for the 1TB triple-os table, and his decision on the 29 GB of Android data.
3. The CSOT panel bytes from the pinned Linux driver, then a panel claim on this unit.
4. Full `/proc/iomem` next time in the image: only the `System RAM` lines were kept, so the profile has no carve-outs.

---

简述：新平板 `9bcdfed5` 只做只读核查。24 GiB / 1 TB，1TB 档但块数不是已测值（比已知 1TB 少 596 MiB）；分区表是出厂原样，
`userdata` 起始与出厂规则一致，`esp`/`linux_*`/`macos_*` 全不存在，所以这台就是"未动过的同型号参照"。GPT 主备两份都已转储并在设备上校验
（`936956be...` / `15c06de5...`）。A 槽 boot/vendor_boot 与 pad1 相同，init_boot 是出厂包的那份 `156400bb`，pad1 那份 `56197797` 不是它，
两台不能互刷。Windows 侧的维护会话这次不通 HTTP 入站（平板的 wget 到不了主机 8000，但 ping 与 2323 正常），改成 600 字符分块的 base64
经 telnet 送 `tablet.sh`，平板上 sha 对上 `ed6a8160`；代价是 `send`（9000 端口）也用不了，所以 boot 三元组只有哈希没有字节，补一条入站放行
规则（需要管理员权限）是装机前的必做项。面板厂商读不到（维护镜像里没有 debugfs/gpio，ABL 也没有相应 getvar），而 CSOT 的初始化字节仓库里没有
带，这是这台机器显示部分的第一个真前置。最后，从维护镜像 `reboot` 之后平板在 USB 上消失了四分钟，需要看一眼屏幕。
