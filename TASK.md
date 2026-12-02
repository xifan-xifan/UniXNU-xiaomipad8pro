# TASK.md — 当前目标与状态（2026-12-03 00:30，供压缩后第一轮读回）

## 目标（external goal，勿降级）
piano（SM8750，序列 7ccdd855）原生 macOS 27.3（26C5035r）装到日用可接受，保留 HyperOS OS3.0.309.0.WPYCNXM。
验收=三次冷启动、两轮双向切换、Data 写盘重启读回、正常重启、写盘中硬复位、v2 日用检查全部实机通过。
机主已授权全部刷写、不用备份、不用他按任何键；需要手指/耳朵的项目只能在人在平板跟前时做，音频只在 09:00-22:00 出声。

## 装机集现状（ul69-raw，就是当前板上这一发）
链：ul47-backlight → ul54h/ul57b → ul64-touchfw → ul65net → ul66-mode1 → ul68-cadence → **ul69-raw `95763381…`**（kc `out/k27/kc-k27-native.bin` `d7f7295c…` + 同轮 ADT，`piano-touch-mode=1 piano-touch-raw=2 piano-touch-flip=2 piano-dpu-flip=4 piano-dpu-cadence=5`，inject 已摘）。
seed `b2583ea517732505` / store `linux_data` LBA 117735999 / `boot_a` `df6d5a18…` 全程未动；密码 123456，autoLogin=piano。
ESP 只能在 mac 组装：`mac-lan:~/Codex/upstream-tip` 是拥有 `out/` 的构建树（`native-main` 的软链 `out` 不能当构建来源）。

## 触摸：已判好，别再回头查
手指进矩阵，`peak 984`、拖拽 1500 px、562 条 HID 报告 0 失败；机主手测"光标跟、方向对"（`logs/touch-axis-ul69raw-finger.json`，method owner-hand）。
`piano-touch-flip=2` 是 measured-good，`esp-write-round.ps1` 会挡住任何把它挪开的 ESP（除非 `-AllowTouchFlip`）。
唯一没归因的：ul68→ul69 同时换了两件事（kc 从 fork/main 重编、摘掉 inject），下次动启动词一次只动一个。

## 正在跑
`overnight-suite.ps1 -Prefix ul69acc`（pid 99464，`logs/ul69acc-suite.log`）：三次冷启动 + 两轮往返 + 一次写盘中硬复位。
跑完立刻 `acceptance-summary.ps1 -Prefix ul69acc` 盖章；装机集没变（00:00 `ul70r2` daily-checks 全绿，ESP 仍是 ul69-raw），所以结论直接算在当前装机集上。

## 下一条工程线：卡顿（机主说"太卡"）
四跳数据：静置单发 swap 的 GPU fence 跳 16.9 ms，其余 4 us / 1-8 ms / 6 us；忙时 `GPU fence poll legacy: 241 waits, 738 sleeps, 842,053 us`＝每次 3.5 ms。
轮询不背锅（`0 sleeps over 2 ms`，kPollNs=1 ms）。候选：抬 `piano-gpu-dcvs-min`（现 222 MHz）；`machdep.native_gop_fence_deadline=1` 可以先活体试，不用重刷。
机主看到的两个具体现象还没归因：全屏/小屏切换动画卡、Safari 全屏几次后画面循环 + 声音丢。

## 其他待办
1. selector / 设备内菜单：23:47 那发被 `--selector-r1` 硬门挡住（`logs/ul70-flash.log`），盘没写。实体流程见 `docs/write-plan-2026-11-29-selector-boot-a-and-switcher-esp.md` 第四节，且需要带 patch 0003 的 FD。
2. 夜览：快照 `dspp0/1 pcc en 00000000` 要在 macOS 打开夜览后再读一次。
3. 触摸 checksum 69~76 %（门限 99 %）；重编 kext 要 macosx27.3 SDK。
4. 11-29 22:28:42 那次无因重启仍未归因。
5. 一次性脚本与上游 tarball 已搬出仓库到 `E:\project\piano-scratch\2026-12-03\`（含 5.6 GB `.tmp-bridge`），确认无用后再删。
