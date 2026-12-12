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


## 新平板 `9bcdfed5` 的只读快照（2026-12-12 深夜，全部未写盘）

`ro.product.model=25091RP04C`、`ro.product.marketname=Xiaomi Pad 8 Pro`、`ro.soc.model=SM8750P`、`ro.boot.hardware=qcom`。
HyperOS `OS3.0.309.0.WPYCNXM` / `BP2A.250605.031.A3`，与 pad1 同一份构建；`slot=_a`；
`verifiedbootstate=orange`、`vbmeta.device_state=unlocked`、`flash.locked=0` → **已经解 BL，不用等等待期**。
`MemTotal 23852152 kB`（22.7 GiB 可见，24 GB 档）；`df /data` 显示 **969 G**、已用 27 G。

**关键读数：这台的分区名里没有 `esp` / `linux_rootfs` / `linux_data`**（by-name 只有 metadata/super/userdata 落在 sda），
而 userdata 是整盘的 969 GiB。对照 pad1 的 376.27 GiB + 那三块（1 + 20 + 64 GiB），可以定论：那三个分区是本项目的安装器切的，
不是小米出厂就有。于是 pad1 那个"85 GiB 能不能还给安卓"现在有参照了——这台就是出厂态。

**风险先说**：这台 `/data` 里已经有真实数据（`dumpsys diskstats`：App 16.5 GB、App Data 2.1 GB、共 27 GB）。
装 macOS 要重写 GPT 切出 rootfs/pool/esp，userdata 只能重格式化成更小的尺寸，f2fs 不能缩——
所以那 27 GB 在装机时保不住，必须先出机备份或接受丢失。这一条要所有者明确表态后才谈装机。

下一步只读三件（需要它进一次维护 RAM 镜像，不写盘）：转完整 GPT、`tablet.sh map` 出内存图、dd 它的 `boot_b` 三元组算哈希
（用来确认它出厂 boot 与 pad1 的 `android-set` 是不是同一份镜像，因为构建号相同、机型相同）。
