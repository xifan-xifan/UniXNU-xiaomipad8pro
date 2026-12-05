# 2026-12-05 20:5x 作者那套电脑端交换工具核对到逐条，本机这条为什么只写 `boot_a` 也钉死；slot 成功位归位到上游的做法

## 作者的交换工具（v2 计划点名要核的东西）

`out/tmp-upstream-mainline/tools/piano-switch.py`，3,184 B，SHA-256 `a3d3cb88fbbf4ab37b107de50009b9cd89b43fb5b2488cf492ed3f14ae7319e6`，来自 Ubuntu 发行树（xiaomipad-8pro-mainline `tools/`）——`skills/install-piano-macos/SKILL.zh-CN.md` 第 78、286 行点名的就是它，配套的还有 Android 侧的 `piano-switch-ksu`（模块脚本 + `piano-switch-to-android.desktop`，见 `out/tmp-upstream-mainline/packaging/piano-device-support/`）。它的规矩（`docs/results-2026-11-25-switch-tool-audit.md` 已经逐条抄过，今晚复核一致）：两侧都必须给 `boot.img` + `init_boot.img` + `vendor_boot.img` + `SHA256SUMS`，每个摘要既比文件又比清单；不在 ABL、不是 slot A、未解锁、`is-userspace: no` 不成立、任何 `*_a` 的 `partition-size` 与镜像不符就拒绝；写序是 `init_boot_a` → `vendor_boot_a` → `boot_a`（内核最后），中途失败就把校验过的回退三元组写回去。

## 本机这条为什么只写 `boot_a`，而且这是可证的

`tooling/native/switch-round.ps1` 是它的本机等价物，但只写 `boot_a`，理由不是省事：这条流水线**从来不碰**两枚伴生分区。`tooling/persist/maint-session.py:42` 写死了「`vendor_boot_a` 和 `init_boot_a` 只读取和备份」，同文件的 `map` 阶段还要拿两枚的已知摘要配对（`:1701-1707`，`common.VENDOR_BOOT_A_SHA256` / `common.INIT_BOOT_A_SHA256` / Magisk 那枚 `ANDROID_INIT_BOOT_MAGISK_SHA256`），`tooling/persist/test-partition-safety.py:222-241` 把这三枚当作宿主测试里的固定项。**动态证据**在今天的两轮里：写 Android `boot_a`（逐字核对 `7c444a2d…`）之后 26 s 起 adb，`sys.boot_completed=1`、`ro.build.version.incremental = OS3.0.309.0.WPYCNXM`、`ro.product.model = 25091RP04C`、`ro.boot.slot_suffix = _a`、`/data` 376 G 用 13 G，且上一轮写的 `/data/local/tmp/ul127rt1-a1.txt` 逐字读回 `07d9badde5426c8d01c8bd7c5409d340`。也就是说安卓侧整条启动栈原厂未动、数据未动，作者三元组里那两枚本来就没被改过，重写它们只会多两次写。

## slot 成功位：上游把它当维护步骤，不当 macOS 的活

今天两次到站读到的仍是 `slot a: successful=no unbootable=no retry=6`（20:20:43），腿里那句 `--set-active=a` 刷新把它救回 `successful=yes`（20:21:22）。上游的态度写在 `skills/install-piano-macos/SKILL.zh-CN.md:275`：`abl-check` 报 `slot-successful:a: no` 时，走参考流程的 `slot-success-crc` 步骤——先备份 LUN 4 的两份 GPT，再改两份里 `boot_a` 条目的第 54 位和两个 CRC。换句话说**没有 macOS 自己补位这一步**，`package/NativeUfs/SlotGptMath.h` 那份宿主测过的算术（读两份头、找 `boot_a` 并要求 `boot_b` 成对、置位、重封两个 CRC、差异只许落在指定字节区间）目前没有调用者，`HANDOFF.md` 2026-12-03 把它列为「日用缺口」正是这件事。

本机含义与边界：机主自己连开若干次 macOS 会把重试数烧光，之后 ABL 什么都不启动（12-03 就吃过一次），只有接上 PC 走 `--set-active=a` 或维护会话才能补位。要在 macOS 里自己补，等于在 kext 里往 LUN 4 写两份 GPT——算术齐了，但写路径（描述符队列、写保护、掉电原子性、两份拷贝不一致时以哪份为准）一件都没验，属独立一刀，不进今晚这条线。今晚能落的是**别让链死在它上面**：`switch-round` 在写之前读 `slot-successful/unbootable/retry-count` 并按需刷新，门自己咬的那次也走同一段。
