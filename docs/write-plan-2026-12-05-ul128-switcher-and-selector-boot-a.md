# 写计划：设备内菜单那一发（`ul128-switcher` + selector `boot_a`，2026-12-05）

范围只有两个分区，两枚内容都已在本机、哈希逐字对过：

| 写什么 | 目标 | 新内容 | 回滚件（在本机，写完还要从介质读回再算一次） |
| --- | --- | --- | --- |
| `boot_a`（LUN4 第 12 分区） | 带选择器的启动图 | `out/persistent/boot-a-combined-ul18-sealed.img` 100,663,296 B `624535ffcbb689403b296dffe7866f5834d41364040feb0a069bc329ae6e9cd2` | Android `retained/backups/persistent-boot-20261128-092655-v3k3hmv5/boot_a.img` `7c444a2d6aa930cd...`；macOS `out/persistent/boot-piano-macos-persistent-v6-sealed.img` `df6d5a18f27054e6...` |
| ESP（LUN0 第 37 分区，first_lba 124289792，1 GiB） | 菜单与启动参数 | `out/persistent/ul128-switcher.img` 1,073,741,824 B `d68df6a71da5d0bdcba29fe47310eb72867c6d1f9e209203818bdd03aa88c496` | `esp-write-round.ps1` 写前从介质读回的那整块 ESP（当前装机 `ul127-noinject.img` `bee2a5f2...`） |

别的都不动：`xbl`/`abl`/`tz`/`hyp`/`vbmeta`/`dtbo`/`persist`/`super`/`metadata`/`userdata`、所有 `_b` 分区，
以及 `init_boot_a`/`vendor_boot_a`（只读只备份，`tooling/persist/maint-session.py:42`）。不 `erase`、不 `--set-active`、不 `oem`。

## 一、写之前必须成立的前提（任何一条不成立就停手，不写）

1. **FD 对账**：`out/persistent/boot-v6-sealed.json` 点名的装机 FD `cd43d32783abd8656a71ca32c93222af1bd1aff86f3587127c6a97f4db2941f9`
   用 `python tooling/switch/check-fd-patch.py --fd <那颗>` 跑，五项全 PASS（含 `menu dispatch for android / android-default / macos-default`）。
   本机 `out/fd` 与 `out/persistent` 里那三枚 11-25 副本按派发项 FAIL，它们不是装机那颗，别拿它们下结论
   （`docs/results-2026-12-05-the-switcher-menu-rebuilt-on-the-installed-line-ul128-switcher-and-the-fd-question-closed-by-hash.md`）。
   selector 图里那颗 FD 必须还是这一颗；`maint-session` 的 `boot-a` 自己会拒带旧 FD 的图，这条不用手工兜。
2. **ABL getvar**：`product=piano`、`current-slot=a`、`is-userspace=no`、`slot-successful:a=yes`、`slot-unbootable:a=no`，
   `slot-retry-count:a` 记原值。任何一项与上表回滚件不配套就停。
3. **回滚件在位**：上表两个 `boot_a` 与写前 ESP 读回都在本机，SHA-256 与表里逐字相符。
4. **ESP 预判**：`check-daily-args.py out/persistent/ul128-switcher.json` PASS、`check-image-carriers.py out/persistent/ul128-switcher.img` 七枚全 CARRIED
   （12-05 已跑，结果记在 ARTIFACTS 顶部），`esp-write-round.ps1` 写前还会自己再判一遍并拒绝 FAIL-0b/FAIL-0d。
5. **selector R1 先跑一遍不写盘的**：`python tooling/persist/maint-session.py s maint-boot map backup boot-a check maint-exit --dry-run --boot-image out/persistent/boot-a-combined-ul18-sealed.img`
   看它是否把这枚图认成 selector、把 FD 与槽位要求一条条对上；然后把**签名后镜像哈希**与**从介质读回的 ESP 哈希**原样交给
   `--selector-r1 BOOT_SHA256 ESP_SHA256`（缺这一条它在第 3 阶段直接 `FAIL operator R1 pass ...`，12-02 23:47 就是这么拦住的）。

## 二、顺序（一次会话里做完，中间不掺别的改动）

1. 进 ABL fastboot：本机用软件门，不带 `reset fastboot` 到串口（0081 的 mark 会把 bootloader 意图一起吃掉）。装机集带
   `piano-reset-after=1200 piano-reset-to=bootloader`，到点自己落 ABL；`switch-round.ps1 -DoorWait` 就是等这一咬。
2. 备份：从 ABL 读 `boot_a` 与整块 ESP（`skip=485507 bs=1M count=1024`），逐字节比哈希。
3. 写 `boot_a`：`maint-session ... s maint-boot map backup boot-a check maint-exit --boot-image out/persistent/boot-a-combined-ul18-sealed.img --selector-r1 <boot> <esp>`。
   写完直接重启，看默认条目是否仍把启动交给 macOS（菜单默认 `macos`，`timeout 3`）。
4. 起 macOS 后：`sysctl machdep.piano_bootflag` 读一次，桌面标记读回一次，`machdep.piano_data_io` 的 seed/store 仍是 `b2583ea5` / `117735999`。
5. 写 ESP：`tooling/native/esp-write-round.ps1 -ESP ul128-switcher.img -Expect d68df6a71da5d0bdcba29fe47310eb72867c6d1f9e209203818bdd03aa88c496 -Tag ul128`，
   读回比对，`ioreg -p IODeviceTree -n /` 的 `/chosen` 尾巴与 `ul127-noinject` **逐词 diff**，只允许多出这一轮点名的那几条。
6. 验收（新集自己一轮，别和 `ul127acc` 混在一张表）：`-Prefix ul128acc` 的 `overnight-suite`（三次冷启动 + 两轮电脑端往返 + 一次写盘途中硬复位）
   加上 `device-switch-round.ps1 -Direction android` / `-Direction macos` 两腿，就是"设备内菜单"那两行。
   触摸轴向与音频按白天 09:00-22:00 窗口和机主手指。

## 三、为什么这一发不会把回滚的门焊死

`boot_a` 里那颗 FD 在这三枚图（装机 macOS、Android、selector）里是同一颗 `cd43d327`，也就是说 ABL 与 fastboot 通道本身不换；
`boot_a` 与 ESP 都是这台机器天天在换的分区，两半各自有逐字节回滚件。真出事的路径是 `boot_a` 写坏导致 ABL 起不来，
而它有明确的回程：`maint-session ... rollback boot-a` 会把第 2 步那份已校验备份整段灌回去（`maint-session.py:2440`），
ESP 的回程是 `rollback esp-final`，顺序固定为先 ESP 后 `boot_a`（`maint-session.py:412`）。两条都不需要 EDL。
