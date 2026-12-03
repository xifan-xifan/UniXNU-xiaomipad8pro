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

## ul85-kctime 轮（12-03 22:5x，ESP 只换 kc，fba90903 的 swap-time 第一次上板）
ESP 只换 kc 的绑定已解开：build-k273-esp.py 要带 `--entry macos --root-part linux_rootfs` 加
`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855.json`。本机 linux_data 的 last LBA 是 124289791，
所以 k273_store_first 正好给出装机那行的 117735999；common.py 默认的 124552186 是参考机的，不带 profile 就会算成 117998394。
不要带 `--seed`（它会把 data-store-lba 改写掉）。
产物 `out/persistent/ul85-kctime.img` sha256 `b6affdc7c2c16c9a0651b3b321c51d8d22315c96f00c377e314bff5fa8010c98`；
相对装机那发 ul84-nocontract.img `c5d688bd…` 只有 kernel.macho（70e4ea69→7990bc4b）与 unixnu.toml 的头注释不同，
ADT、seed、trust、启动行逐字节相同，store 仍是 linux_data LBA 117735999 bound、seed b2583ea517732505。
Mac 树核对：`NativeGopDisplay.cpp`=469734cb=fba90903 的 blob，`.pre-swaptime-1203`=7a6a348a=fba90903~1 的 blob，
`GopCompose.h`/`PianoA830.cpp`/`NativeAdrenoPublish.cpp` 也都是 fba90903 的 blob，所以这发 kc = ul84 的构建树 + 仅这一改动。
误产物 `out/persistent/ul85-swaptime.img`（data-store-lba=117998394）禁止刷写。
刷写 `tooling/native/esp-write-round.ps1 -ESP ul85-kctime.img -Expect b6affdc7… -Tag ul85kctime`，日志 `logs/ul85kctime-flash.log`（UTF-16，读它要 `-Encoding Unicode`）。
上板判据：`/Users/Shared/piano-frametime --fps 120 --seconds 60 --load 16` 的 `zero_presented_time` 归零、`display_link_target` 与玻璃 ≥110 Hz；
再看 `piano-dpu-cadence` 的 arrive/latch 是否从 8750/8000 降到一个 8.33 ms 周期。
n结果（23:09，daily-checks -Tag ul85）：这发 kc 什么都没改变。piano-frametime 在 --load 0 与 --load 16 下都是 3596 次 display-link 回调、zero_presented_time 3595/3596、target cadence 59.92 到 59.98 Hz；PianoDpu 的 latched 计数在同一窗口 4514 到 8334（约 58/s）；面板仍 119.97 Hz。daily-checks 除 cadence 这一条 FAIL 外全绿（触摸、Data store、单帧解码、Wi-Fi、boot guard、class A、GPU DVFS 222 到 525 MHz）。详见 docs/results-2026-12-03-a-positive-presentation-time-did-not-move-the-glass-and-never-reached-the-client.md。nn## ul86-swapblob（进行中，23:2x）nMac 树已同步驱动改动（工作树 blob 98f42b27）。build-native-gop-display.sh = ok: 2501 checks, 0 failures 加 NativeGopDisplay: 2 object(s)；K273_ROOT=k27 tooling/k273/build-k273-image.sh 在跑，日志是 Mac 上的 logs/build-ul86-swapblob.log。改动三件事：把家族传进来的 SwapInfoBlob 也填上（开关 native-gop-display-swap-blob=1，默认开）；notify 因 kSwapDropReasons 早退时计数并记下那些位；每秒把 piano-si-calls、dropped、drop-bits、notifies、mask、time 发布成 ioreg 属性，读 ioreg -l 里 grep piano-si。n判据：calls 大于 0 而 notifies 等于 0 说明客户端根本没登记 swap-info 请求；dropped 大于 0 说明 swap 带着 drop reason；mask 里没有 word0 说明时间永远不会送到客户端。n另记：Mac 构建树 detached 在 aae94663，落后本机 HEAD 67 个提交，只有 NativeGopDisplay.cpp、GopCompose.h、PianoA830.cpp、NativeAdrenoPublish.cpp 是 HEAD 版本；本机 HEAD 与 upstream/main、origin/main 都已持平（0/0），上游没有可抄的新东西。n
