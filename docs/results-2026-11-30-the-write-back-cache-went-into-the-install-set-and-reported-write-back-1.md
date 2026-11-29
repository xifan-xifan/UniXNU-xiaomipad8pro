# 2026-11-30 凌晨：M5 写回缓存进装机集，板上读出 write_back=1

## 一、为什么是这一发

`data-store-write-back=1` 是机主 2026-11-27 批准的日用项（`OWNER-0748`，`docs/drivers/data-store-m4-m5.md` 第 3 行），
批准条件是"先在 `data-persist=2` 上把 Data 跨重启读回验过，再进下一个装机集"。这个条件今晚满足：
ul30-audio9 上 Data 跨重启读回通过（`docs/results-2026-11-29-...md`），ul31/ul32/ul33 每一发换 ESP 都原样读回标记。

## 二、构建与写入

- `out/persistent/ul34-wb.img` SHA-256 `38c38b91e3718f5a8f1ccd5a7f54d6607bf164f0a6e9463509cd4c9f16b22e55`，
  base `ul33-touch192.json` 的 macos 入口（载荷与入口行逐字节不变，可见行 700 B），只加一个词 `data-store-write-back=1`；
  种子 `b2583ea517732505`、store `linux_data` 首 LBA 117735999、`data-persist=2` 都没动。
- 阶段 0 的日用参数闸门 PASS（`tooling/k273/check-daily-args.py`），`data-store-write-back` 记为 opt_in ok。
- 写入 01:36:43 起，`maint-session ... --new-backup ... esp-final check maint-exit` **exit=0**（01:44:43 收），
  只换 ESP；`boot_a` 仍是 `df6d5a18...`；A/B 元数据写前写后都是 `retry 6` / `successful yes`。

## 三、板上读出（boot 01:45:09）

- `machdep.piano_data_io`：`write_back=1 dirty=1 fua=0 cached=13734 cached_ticks=11723781 flushes=506 barriers=0 forced=0`，
  `store_rd=28529/4226823us store_wr=13734/485747us store_sync=506/81702us store_max=10649us errors=0`，
  `seed=b2583ea5 lba=117735999 pages=6291456 bound=117735999 generation=4`。
  也就是说 13,734 次写走的是缓存路径（506 次同步栅栏），不是每笔都同步落盘；错误计数 0。
- `machdep.piano_data_concurrent: 0` —— M5-queue 仍然关（按计划它单独一轮）。
- 换盘前的标记 `ul34-pre.txt` `d12f95d29958948b508e54c53a94145c` 原样读回。
- 显示没退化：快照 `mode: live 120 Hz`、`clean: passes 3 init 3 skip 68 failed 0`；`shot` 5,329,187 B（01:26 那发只 90,540 B，是面板休眠时读到 boot framebuffer 的黑帧，不是画面坏了）。

## 四、这一发之后还欠什么

- 验收链正在跑（`logs/ul34x-suite.log`：三次冷启动走 shutdown / console / ABL 三条路、两轮 macOS<->HyperOS 往返、一次写盘途中的 PMIC 硬复位）。
  标记前缀是 `ul34x`（脚本用 `-File` 启动时 `-Note` 里的空格被拆开，第一发 ul34 立刻退出，重跑换了前缀），日志与标记请以 `ul34x` 为准。
- 夜览没生效：快照 `dspp0/1 pcc en 00000000`，而 `native-gop-display-night-shift=1` 在命令行里。判据要看
  `piano-dpu-night-shift-matrix-calls` / `piano-dpu-night-shift-correction-calls`（`docs/drivers/dpu.md` 694 行），下一轮补读数。
- 触摸 `checksum ok` 69~76 %，门限 99 %，仍是读时机问题；重编 kext 需要 macosx27.3 SDK（Mac 上只有 27.2）。
- 机主白天项：`touch-axis-probe.ps1` 两下点按、连续播放与单帧硬解、音量听感、`abl-menu-probe.ps1`（09:00-22:00 才出声）。
