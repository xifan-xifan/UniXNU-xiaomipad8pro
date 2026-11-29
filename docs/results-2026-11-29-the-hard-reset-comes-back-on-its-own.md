# 2026-11-29 ul21-reset：到点的硬复位自己回到了 macOS

## 写了什么

`esp-7ccdd855-k273-ul21-reset.img` `3bf80f9c9d261656ed798636039ea6432aaf1f7a94547ca53df2e65d95a21577`（1 GiB），
就是装机那块 ul20-flip `4388d97a...` 加一条 `piano-reset-after=900`，其余载荷、ADT、trust cache、seed 一字不动
（`arg_edits.add` 只有 `piano-bootflag-write=1 piano-dpu=2 piano-dpu-flip=4 native-gop-display-flip-lossless=1 piano-reset-after=900
native-ufs-root-part=linux_rootfs data-store-part=linux_data`）。
镜像从 mac `~/Codex/piano-esp/out/persistent/` scp 过来，两边 SHA-256 相同。

写全程没有按键：macOS 侧 `sysctl -w machdep.piano_bootflag=1`（读回 `0 -> 161`）→ HyperOS `BP2A.250605.031.A3` →
`adb -s 7ccdd855 reboot bootloader` → ABL → `maint-session.py --new-backup maint-boot map backup esp-final check maint-exit`。
日志 `logs\session-flash-ul21-20261129-085706.log`，`done` / `EXIT=0`；备份集 `retained\backups\persistent-boot-20261129-085841-kpbug3rg\`
（LUN 0 两份 GPT、`boot_a 624535ff`、`boot_b`、`vendor_boot_a`、`init_boot_a`、1 GiB `linux_rootfs-tail-esp`，每张都读回校验）；
写完 `ok ESP = esp-7ccdd855-k273-ul21-reset.img`，`out/persistent/installed.json` 记为 09:03:39。
写前 `slot-retry-count:a: 2`，Data 存储口仍是 `linux_data` LBA 117735999、seed `b2583ea517732505`、generation 4。

## 到点的那一次复位

装机集自己数的 900 s 到点，没人碰它：

| 时刻（主机钟） | 事件 |
| --- | --- |
| 09:06:52 | 维护会话退出后 `fastboot reboot`，选择器 3 s 超时后自动装 macOS |
| boottime `1795914437` = 09:07:17 | 内核起来，`kern.bootargs` 里 `piano-reset-after=900` 在位 |
| 09:13:51（boot+394 s） | 写 `/Users/piano/Desktop/ul21-hard-pre.txt`，md5 `fbbc07531f530e73d16cd1225e7eeac0`，`sync` |
| 09:21:24 | 还在跑（探针每 ~14 s 一次 TCP+`ssh echo`） |
| 09:22:26 | 掉线；按 boottime 算的到点时刻是 09:22:17，落在两个探针之间 |
| boottime `1795915360` = 09:22:40 | 新的一次启动，比复位时刻只晚 23 s：固件复位后 ABL 自己选了默认的 macOS |
| 09:26:04 | shell 回来，从掉线算 218 s，全程没有人按过键 |

复位后读回（同一次启动内）：`ul20-reboot.txt 8c08bc73...`、`ul20-switch.txt c659733f...`、`ul20-switch2.txt 25f555fc...`、
`ul21-pre.txt 2dae2df9...`、`ul21-hard-pre.txt fbbc0753...` 五个标记全部一致；
`machdep.piano_dpu_clean_threads=1`、`machdep.native_gop_flip_lossless=1`、`machdep.piano_bootflag=0`。

所以"硬复位之后自己回 macOS、Data 一个字节没丢"这一条在当前装机集上成立；
顺带把"ABL 那一屏 *Press any key to start up macOS* 会不会把人卡住"也答了：ESP 里 `timeout = 3`，
它数完自己走默认项，那张照片是启动中间态，不是卡住。

## 下一块

`ul22-ps.img` `558fecebf3303a16eb4c6be93a479340751f2389df4eb04684148aca6d2616fb` = ul20-flip 的全部参数 + `piano-power-ps=1`，
不带 `piano-reset-after`（`docs/power.md:135` 写的就是"没这个开关就没有 `AppleSmartBattery`"，板上 `pmset -g batt` 只有电源行、没有电量）。
装载行仍 694 B（长参数走 split，塞进 ADT 尾巴），RAM 窗口仍 13310 MiB。
