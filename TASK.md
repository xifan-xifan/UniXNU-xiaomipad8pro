# TASK.md - 2026-12-12 深夜（压缩后先读这个）

## 结论先说

pad1 `7ccdd855` 已经按所有者要求**只剩安卓**：A 槽三元组换回未改动的原生集（`retained/backups/android-set`，与 11-16 转储的 B 槽逐字节相同），
启动 `OS3.0.309.0.WPYCNXM` / slot `_a`；`esp`、`linux_data`、`linux_rootfs` 已擦（macOS 内容与 24.0 GiB Data 存储都不在盘上了）；
`/data` 用"写零打头 + 重启重建"真正清空（`fastboot erase userdata` 在这块板上是假 OKAY，详见结果文档第 2 节）。
剩下的只有所有者自己走一遍引导页。全过程与读数：
`docs/results-2026-12-12-erase-userdata-answers-okay-and-leaves-the-data-intact-so-the-head-has-to-be-written.md`。

想再回 macOS：`out/persistent/teardown-rollback-macoset`（boot `a3dd49b0` / init_boot `56197797` / vendor_boot `7f766f1d`，哈希已核）
+ 重新写一份 ESP（`ul257-blendalpha.img`、`ul258-pixelalpha.img` `04cced30...` 都在本机）。

## 现在的主线：新平板（A 目标）

1. 所有者解锁新平板 BL（小米账号绑定 + 等待期，只有他能做）。插上来后我第一件事是只读：`fastboot devices` 取序列号、
   转它自己的 GPT（顺带回答"85 GiB 能不能还给 userdata"）、备份它自己的 boot/init_boot/vendor_boot 三元组。
2. `out/persistent/maint/prepared.img` RAM 启动跑 `tablet.sh map` → `tooling/persist/unit_probe.py --from-map-file ... --serial <新序列号>`
   生成单元档案；`PIANO_UNIT_PROFILE`、`--expect-seed`、`--expect-store-part`、`--expect-store-lba` 全用新值，pad1 的一个都不许照抄。
3. 装机按 `docs/INSTALL.md` 与 `skills/install-piano-macos/SKILL.zh-CN.md`。

## Mac 上的编译

`ul259-pixelalpha2` 正在重跑（HEAD `16831597`：光标像素 alpha 默认 `ededcf9b` + 分片 BO 视图计数 `04e6382f`/`16831597`）。
上一轮 red 是我把 `multi_->getRetainCount()` 写进了主机编译，`16831597` 按 `descriptor_` 那边的老规矩加了 `#ifndef ADRENO830_HOST_TEST`。
`macos.log`/`upstream.log` 里 `test_a830gmu`、`test_a830gmufw` 报 build，另有 `adreno-firmware.log` 的 git RPC 超时——本轮重跑要看清是不是网络。
脚本：`mac-lan:~/Codex/ul259-pixelalpha2-all.sh`（在 ul257 基础上加了 PianoA830 重建与 .o 新旧闸门）。

## pad1 上未完成的 macOS 事项（若回做）

- 光标默认值改了但没人看屏判决；`sysctl -w machdep.native_gop_cursor_probe=1024` 实时退回常量混合。
- WindowServer 野地址族 A：`sysctl machdep.piano_gpu_paged` 第 0 行 `views=N late=N` 才是读数口；ul257 不带计数。
- 触摸轴同 boot 复验、widget/玻璃控件、硬复位与板内启动菜单、door-loop 的真实 round。
