## 目标（external goal，勿降级）
piano（SM8750，序列 7ccdd855）原生 macOS 27.3（26C5035r）装到日用可接受，保留 HyperOS OS3.0.309.0.WPYCNXM。
验收=三次冷启动、两轮双向切换、Data 写盘重启读回、正常重启、写盘中硬复位、v2 日用检查全部实机通过。
机主已授权全部刷写、不用备份、不用他按任何键；手指/耳朵项目只在人在平板跟前时做，音频只在 09:00-22:00 出声。

## 装机集现状（ul81-hold，当前板上这一发）
链：ul69-raw → … → ul78-hold（display hold 首发）→ ul79/ul80 → **ul81-hold `ea359268…`**（插件 CDHash `c45e8eb0`，`boot_a` 仍 `df6d5a18`，seed `b2583ea517732505` / store `linux_data` LBA 117735999 未动）。
ESP 只能在 mac 组装：`mac-lan:~/Codex/upstream-tip`（1 GiB 镜像 + trustcache merge 都在那边），Windows 只跑 fastboot 与验收脚本。
ul81 三轮 `daily-checks` 全 exit=0，唯一 FAIL 是 `cadence: FAIL - 59.99 Hz with WindowServer at 1.9 % CPU`。

## 60 Hz 闸的新边界（13:5x）
面板被 powerd 空转熄屏后不再亮（CG 仍说 active/asleep=0，DPU `clean: shown` 冻结）；熄屏态下 `piano-frametime --fps 120`
量到 display_link_target 119.92 Hz、submitted 7194、gpu_completed 7194、玻璃 0 次 latch。
即「不需要真 latch」时合成器就是 120 fps。详见 docs/results-2026-12-03-the-panel-is-dark-and-the-compositor-still-renders-120-frames-a-second.md。
已 `pmset -a displaysleep 0`、`pmset -a sleep 0`，别再让板子熄屏；熄屏只能重启恢复（无唤醒源）。
Mac 上 Xcode 现在只有 macOS 27.2 SDK：构建立件一律 `make MACOS_SDK=$(xcrun --sdk macosx --show-sdk-path)`。

## 正在跑（12:21 起）
ul82-hold.img `111e4d82…`（插件 `7fdff98d…`，CDHash `134946df…`）＝ 0017 v5：hold 自己的判定写 `/private/tmp/hold-<prog>.txt`，open 失败最多重试 60 次并把样本投到 `/Users/Shared/hold-open-fail-<prog>.txt`。
目的：区分「WindowServer 根本没走到 commit」与「它走到了但打不开文件」。读回用 `tooling/native/hold-notes.ps1`。
日志 `logs/ul82-resume.log`、`logs/ul82hold-flash.log`。

## 构建树核对（2026-12-03 12:2x，别重复查）
Mac 的 `~/Codex/upstream-tip` 是 detached 在 `aae94663`（落后 fork tip 60 个提交）且带脏：
`frontend/0001..0016.patch` 与 HEAD 逐 blob 相同，所以插件输入没漂；`piano-frametime.m`/`Makefile` 的「脏」只是 CRLF/LF，内容等于 HEAD；
`package/NativeGopDisplay/*`、`package/PianoA830/board/PianoA830.cpp` 的脏副本＝提交 `6bc5699e` 引入的旧 blob，不是新工作。
结论：Mac 树上没有唯一副本，也别整树同步——`NativeAdrenoABI.h` 相对 pinned Adreno830 的漂移是当前装机镜像配套的一部分，同步会改插件 ABI。

## 触摸
机主手测当前装机集「光标跟、方向对」（上下不反、左右不反）。`piano-touch-flip=2 piano-dpu-flip=4` 是 measured-good，
`esp-write-round.ps1` 的 FAIL-0c 会挡住任何把它挪开的 ESP；`daily-checks` 同时检查 PianoTouch stage 7 与 frames。

## 剩余验收
1. cadence（唯一硬 FAIL）。方向已定：双客户端对照仍然 57.7 Hz、驱动 `arrive p50 8750 / latch p50 8000` 说明每帧都错过下一个 latch、
   全在等一次串行往返；缺的是正向 presented time（`DpuFrameInfo.h` 的 `SameFrame` 把 99.97% 的样本判废）。
   本线里根本没有 frame-info 实现（`GopFrameInfo.h`/`DpuFrameInfo.h` 不在仓库也不在 Mac 树，`package/**` 里搜不到 FrameInfo），
   所以先补最小的一步：`program_hardware_gated` 把 latch 时刻写进族对象的 swap-info 时间槽（`kSwapInfoTime`，此前没人写过→恒 0），
   开关 `native-gop-display-swap-time=0|1`（默认 1）。已提交但**未过 kext 工具链**：`tooling/k27/build-native-gop-display.sh`
   需要 `$PIANO_K27_TREE/out/kc/kc27.bin` 做 ABI 参考，这份 checkout 里没有（只有 host sim 跑到 2501 checks 0 failures）。
   下一步：先定位参考 kc（`out/k273/k27-tree` 或 `IOMFB_ABI_REFERENCE_KC`/`KC_BASE` 指过去），编译过后再走
   `tooling/k273/build-k273-image.sh` -> `tooling/k273/build-k273-esp.py` -> `esp-write-round.ps1`；
   验收就看 `piano-frametime` 的 `zero_presented_time` 是否归零、glass/link 是否上到 ~110 Hz。
   Mac 树 `package/NativeGopDisplay/NativeGopDisplay.cpp` 已是 HEAD+这一改动，原件备份在同目录 `.pre-swaptime-1203`。见 docs/results-2026-12-03-two-clients-still-latch-58-a-second-and-each-frame-arrives-just-after-the-midpoint.md。
2. 定稿要去掉 census（0012），去完整套验收重跑：`overnight-suite.ps1 -Prefix ul82acc` → `acceptance-summary.ps1` → 链尾 `slot-rearm.ps1`。
3. 设备内菜单：被实体键门挡住，见 `docs/write-plan-2026-11-29-selector-boot-a-and-switcher-esp.md` 第四节 R1。
4. 白天补 `daily-checks.ps1 -Tag X -Audio`。
5. 板上临时诊断件用完删：`/Library/LaunchDaemons/com.unixnu.piano-holdcapture.plist`、`/Users/Shared/hold-capture.sh`、`/private/tmp/hold-*.txt`、`/Users/Shared/WindowServer`、`holdtest-WindowServer`。
6. 一次性脚本与上游 tarball 在 `E:\project\piano-scratch\2026-12-03\`（含 5.6 GB `.tmp-bridge`），确认无用后删。
