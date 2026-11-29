# 2026-11-30 凌晨：装机集把 120 Hz 和 clean-skip 丢了整整十发；补回来之后合成节奏 59.96 → 119.90 Hz

## 一、发现：批准过的日常量在重建链里静默消失

装机 ESP 的构建方式是"以上一发为 base，只替换 `--arg` 点名的词"，所以一个词只要在某一次重建里没带上，之后每一发都不会再自己长回来。
把 `out/persistent/ul22..ul31` 十发的尾巴逐个读出来对，`piano-dpu-modes` 与 `piano-dpu-clean-skip` **一个都没有**：

- `piano-dpu-modes=120` —— 120 Hz 是机主批准的日用刷新率（`OWNER-0748`，装在 v13.1y12u，`docs/BACKLOG-hardware.md` B1/M3；上游最后一批技术文档 751a0a12 记的就是这条日用线）；
- `piano-dpu-clean-skip=1` —— DPU M2 的 WC clean skip（`OWNER-0749`，同上装在 v13.1y12u）。

没有 `piano-dpu-modes` 的后果是可量化的那一半：DPU 的时序字本来就是 120 Hz（`ul31` 的快照 `mode: live 120 Hz`、120 plan `words changed from live 000`），
但 CoreGraphics 只发布 60 Hz 模式（探针读到 `mode_id 12 reported_hz 60`），于是 WindowServer 按 60 Hz 合成，每一帧被扫两遍。
防这个坑的闸门：`tooling/k273/check-daily-args.py` + `configs/daily-boot-args.json`，`esp-write-round.ps1` 阶段 0 现在自动跑它并记一行。

## 二、ul31 → ul32：同一发探针，只改这两个词

`piano-frametime --fps 120 --seconds 90`（Metal 场景跑在 `Adreno (TM) 830` 上，drawable 2400x1430），ul31 00:52、ul32 01:08 各一发：

| 读数 | ul31（60 Hz 发布） | ul32（补 modes=120 + clean-skip=1） |
| --- | --- | --- |
| 显示链路节奏 | 59.956 Hz | **119.900 Hz** |
| p50 / p95 / p99 | 16.667 / 16.667 / 16.667 ms | **8.333 / 8.333 / 8.333 ms** |
| 最长间隔 | 36.14 ms | **18.41 ms** |
| 离网格间隔 / 唯一值 | 8 / 5396 | **2 / 10791** |
| 提交 = GPU 完成，`gpu_errors` | 5396，0 | 10791，0 |
| CoreGraphics 发布模式 | `mode_id 12 reported_hz 60` | `mode_id 12 reported_hz 120` |
| WindowServer 这一发的 CPU | 107.8 % | **73.7 %** |
| GPU 频率（跑动中采样） | 967 MHz（lvl 12，cap 1050，`skin_ok=1`） | 342 MHz 起（lvl 3 起步，同一档位上限） |
| DPU clean | 快照里 `passes 64 init 0 skip 0` | **`passes 3 init 3 skip 83`、`m2 policy 1 writes 0 full 0 underruns 0 serving 1`** |

串口那两行落地的凭据：`PianoDpu: piano-dpu-clean-skip=1: strict WC policy` 和 `PianoDpu: mode: piano-dpu-modes=120, p81 35-02-0b, B2 then B3`。
`zero_presented_time` 两发都是全部帧（`10791/10791`），也就是说**应用侧仍然拿不到 presentedTime**——那是 `m120d` 那条 HOLD  lanes，不在今晚这两发里。

## 三、触摸方向：这台本机取 `piano-touch-flip=0`

`ul31` 起串口打 `flip 0 (none)` + `orientation: flip X 0, Y 0 (piano-touch-flip; panel BOE by gpio100)`。
选 0 的理由不是又一次手感猜测：报"上下反、左右对"的三次读数（11-27 构建常量 `PIANO_TOUCH_INVERT_Y=1` 时、11-29 早上装机集、11-30 在 ul30 上）全都落在 Y 翻的那一档；
`flip=0` 从来没被手感实测否掉过，11-29 那次从 0 改回 2 是照构建常量推的，改动记录里当时就写着"机主手感确认仍欠"。
闭环还是要人：白天 `tooling/native/touch-axis-probe.ps1` 点顶边、点底边各一次，把窗口标题里的 y% 记下来，之后不再靠猜。

## 四、触摸采样率是个真异常，下一发验

`ul31` 开机串口：`frames at 86 s: ... reads 925 (data 925: checksum ok 472, bad 452)`，也就是**近一半帧校验坏**，
而 `docs/drivers/touch.md` 的通过门限是 `checksum ok >= 99 %`；同一段还打 `0 reads on an interrupt's edge`（读没跟到中断边沿）。
文档给的对策就是这一条：`many checksum BAD` → 读得比一帧慢，`piano-touch-khz=19200`（现在 9600，一帧 5449 B 要 5.3 ms）。
`ul33-touch192` 就是验这个：看串口 `19200 kHz` 和 ok 比例，顺带把 v13.1y12u 日用里那个 `native-gop-display-night-shift=1` 一起带上（快照里看 dspp PCC 的 `pcc en`）。

## 五、这一晚补上的环境与工具事实

- 在 mac 上编 `tooling/native/piano-frametime`：`make MACOS_SDK=$(xcrun --sdk macosx --show-sdk-path)`（Makefile 钉 `macosx27.3`，这台 Xcode 27.2 只有 27.2 SDK）。
- 平板上跑它必须 `cd /System/Library/PrivateFrameworks/GPUCompiler.framework/Versions/32023/Libraries/lib/clang/32023/include/metal` 再跑：
  Metal 源编译把包含基目录当成 `./`，不在那儿就 `fatal error: cannot open file './metal_types'`；进 GUI 会话用 `launchctl asuser 501 sudo -u piano <bin>`（`nohup` 那个组合会 `can't detach from console`）。
- `esp-write-round.ps1 -FromAbl`：板子自己复位到 ABL 之后不用再绕回 macOS 才能写 ESP（`ul31` 就是这么写的）。
- `capture-com.ps1 -Resident`：常驻抓串口，轮转文件；前台抓取一开工它一秒内让出端口（`.busy` 标记），本轮实测过。22:28:42 那次无因重启就是"只有轮次自己会抓串口"抓不到的那种。

## 六、装机集与未盖章的

- ESP：`ul31-touch0.img` `a1cc246a…` → `ul32-120.img` `785c2634…` → `ul33-touch192.img` `0d33d296…`；`boot_a` 一直不动（`df6d5a18…`）；Data 种子 `b2583ea517732505`、store `linux_data` LBA 117735999。
- 今晚顺手拿到的验收证据：`ul32` 那发写前在 macOS 写 `ul32-pre.txt`（`8968275920c4edb50b1bba678261e8dc`），换 ESP + 重启之后原样读回；A/B 元数据写前写后都是 `retry 6` / `successful yes`。
- 还欠：机主白天的方向两下点按、连续播放与单帧硬解、音量听感、设备内菜单；`data-store-write-back=1` 单独一轮（改的是写盘耐久性，要配一发硬复位）；
  三次冷启动、两轮双向切换、正常重启、硬复位这些验收要在**最终装机集**上整批重跑，不然每换一发就作废一次。
