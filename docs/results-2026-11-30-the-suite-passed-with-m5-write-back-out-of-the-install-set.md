# 2026-11-30 凌晨：把 `data-store-write-back` 退回 opt-in 之后，整套无人值守验收在 ul34c 上零失败

## 一、装机集与开机读数（唯一变量就是这一条参数）

装机集 `ul34c-nowb.img` 1073741824 B SHA-256 `f9dcf04e2b4f446d53340fc2825420f0753335277dec8c54b4e8684d7b36c731`，
在 mac `~/Codex/piano-esp` 从 `ul34-wb.json` 出图，只 `--drop-arg data-store-write-back`，四个 payload 与 ul34-wb 逐字节相同，
种子 `b2583ea517732505`、store `linux_data` LBA 117735999 不变，`boot_a` 仍是 `df6d5a18...`。
写入 `maint-session --new-backup maint-boot map backup esp-final check maint-exit` **exit=0**（02:36:49 起，02:44:50 结束），
第一次启动 02:45:17，标记 `ul34c-pre.txt` `a5664d73cc4270e2adc0df8ee40e3f2d` 原样读回。

板上读数：`machdep.piano_data_io` = `mode=single-gate depth=1 inflight_max=1 waits=0 bitmap_publications=4 write_back=0 dirty=0 fua=0
store_rd=28619/4477358us store_wr=14234/1869391us store_sync=0/0us store_max=9795us state=2 lba=117735999 seed=b2583ea5 generation=4 errors=0`。
写回关掉了，但普通写仍然走同步 FUA（`store_wr` 14234 次 / 1.87 s），Data 仍是 `state=2 (resumed)`。

## 二、六次复位全部健康回来（对照上一晚带写回的那一发）

| # | 触发方式 | 发出 | 内核历元 | 复位到启动 | 健康行 |
| --- | --- | --- | --- | --- | --- |
| cold1 | `shutdown -r +1` | 02:53:09 | 1795978389 → 1795978479 | 90 s | `healthy after 180 s, restart reason normal` |
| cold2 | 控制台 `reset` | 02:57:50 | 1795978668 → 1795978695 | 27 s | 同上 |
| cold3 | 经 ABL fastboot | 03:01:2x | 1795978886 → 1795978919 | 33 s | 同上 |

对照：上一晚 `ul34-wb`（带 `data-store-write-back=1`）4 次复位里 2 次把板子关掉好几分钟，串口端口整段消失、ping/ssh/fastboot 全空
（见 [results-2026-11-30-two-reboots-left-the-board-dark-for-minutes.md](results-2026-11-30-two-reboots-left-the-board-dark-for-minutes.md)）。
这一发 6 次复位（三次冷启动 + 两次切换重启 + 一次硬复位）0 次暗板，0 次需要 guard 或 ABL 救援。
两组之间唯一变化的就是 `data-store-write-back`。

## 三、切换与跨写盘硬复位

- sw1 macOS→HyperOS：`boot_a` 换回出厂镜像 `7c444a2d...`，`boot_completed=1`、`ro.build.version.incremental=OS3.0.309.0.WPYCNXM`、
  `ro.boot.slot_suffix=_a`、`/data` 挂载 376 G（用 13 G），标记 `ul34c-sw1-android.txt` 写入并校验 `7e8b9d3150fe0cee552eca5e7930578e`。
- sw1 HyperOS→macOS：`boot_a` 换回 `df6d5a18...`，A/B `successful=yes retry=6`，root shell 起来，`ul34c-sw1-macos.txt` `d9f3ed6e...`。
- sw2 两向同上，`ul34c-sw2-macos.txt` `97b5e15b9edc48acf493917a32e2c1d2`。
- 硬复位（PMIC，写手正在写盘）：03:17:21 发出时写手已写 1979 行，5 s 后确认掉线，**62 s 后 macOS 回来**（启动 03:17:50），
  `restart reason: 0`，复位前写的 `ul34c-hard1.txt` `cabb545d7c73ae7249de8580eca9d7df` 原样读回，写手复位后继续到第 2092 行。
  桌面目录里 90+ 个历史标记全部按记录的 MD5 读回，没有一个丢失或改变。

日志：`logs/ul34c-suite.log`（`suite done, failures=0`）、`logs/ul34c-flash.log`、`logs/ul34c-hard1-hard.log`、
`logs/switch-rounds/1130-03*`、`logs/android-rounds/ul34c-sw1-android.md`。

## 四、判定与仍欠的

判定：**M5 写回不进装机集**，保持 `main` 的默认 `data-store-write-back=0`。`OWNER-0748` 里"下一步把 `=1` 放进装机集"这一步作废，
理由不是性能（写回确实把 `store_sync` 降到 0），而是装上之后重启会把板子关掉好几分钟，机制还没查到，不该带着它做日用验收。
仍欠：22:28:42 那次无因重启还没归因（那一发也在带写回的装机集上）；写回延长关屏的具体机制；
以及新触摸诊断上板要先把内核集合重打（构建环境的坑见 `docs/kc-space.md` 的 2026-11-30 一节）。
