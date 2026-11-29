# 2026-11-29 晚上(9)：ul29-smp 的验收轮：三次冷启动、两轮往返、硬复位、单帧硬解与连续播放，全部在新装机集上重跑

跑的是 ul29-smp（ESP `8d2bba25…`，`boot_a` `df6d5a18…`，种子 `b2583ea5`）。之前几项验收只在 ul28 上有效，换装之后全部重跑。

## 一、结果

| 项目 | 证据 |
| --- | --- |
| 三次冷启动 | `ul29-cold1/2/3` 分别 21:20:06、21:25:00、21:29:33 `exit=0`，每轮标记写完重启再逐字节读回（`logs\ul29-rounds.log`） |
| 两轮 macOS↔HyperOS | sw1 去程 21:30:29 PASS、回程 21:35:44 PASS；sw2 去程 21:36:35 并且把上一轮的 `ul29-sw1-android.txt` 按 md5 读回 `intact`，回程 21:41:51 `markers-checked=3 mismatches=0` |
| Data 重启读回 | 桌面上 70+ 个历次标记在五次重启（含两次硬复位）之后全部原样，`ul29-pre/cold1/cold2/cold3/hard1/sw1-macos/sw2-macos` 逐条对上 |
| 硬复位恢复 | `ul29-hard1` 复位那一刻正在写盘（`/private/var/tmp/dirty.txt` 1950 行，最后一行就是复位那一秒）：串口 `reset` 后 5 s 掉线、62 s 回到 macOS（boot 21:53:51），文件与三条期望标记全 intact |
| 单帧硬解 | 板上跑 `piano-play-probe`（`tooling/native/piano-play-probe.m`，Mac 上 `xcrun clang` 造，56,832 B）：`track 1920x1080 codec=1635148593`（`avc1`）、`frame0 ... fourcc=BGRA iosurface=yes bytes=8294400 sha256=afc32c16…`，帧按内容而不是计数器认定 |
| 连续应用播放 | 同一次运行 Part B：`end played=30.00 s of 30.00 s wall=30.25 s stalls=0 rate=0.99`——整片放完、零停顿、实时 |
| 显示 | DPU `mode: live 120 Hz`；静止桌面的抓取 21:50:50 与 21:52:00 两张不同（菜单栏时钟在走），`shown` 计数随之 1175→1179 |
| Wi-Fi 真流量 | 网关 4/4（avg 3.21 ms）、`captive.apple.com` 200 用 0.055 s、`dig apple.com` 出 17.253.144.10、`1.1.1.1` 通 |
| 八个 CPU | 五次启动（含两次硬复位）之后 `hw.activecpu` 都是 8 |

## 二、这次新发现的两个问题

1. **第二次硬复位没有自己回到 macOS**。复位后串口停在 ABL fastboot（`fastboot devices` 看得见 `7ccdd855`），八分钟不自己启动条目，是主机 `fastboot reboot` 才下去的（22:04:06 回 macOS，标记无损）。
   怀疑与 A/B 重试次数有关：20:49 时 `slot-retry-count:a` 是 6，每有一次没走干净的启动就扣一次，扣光 ABL 就不再自动引导这个槽。
   本轮没在 ABL 里读 `getvar`，下次进 ABL 必须顺手记 `slot-retry-count:a` / `slot-successful:a`。顺带把控制台抓取接进硬复位轮子（这轮没抓，导致那次 ABL 的现场没留下日志）。
2. **播放时面板抓取几乎不变**：视频在放（Part B 实时、零停顿）但 20 s 里 `shown` 只 +1、抓取只变一次。
   可能是 AVPlayer 的窗口被别的窗口挡住所以没合成，也可能是 GPU 合成的一条 surface 没走 DPU 的 clean 计数——两种解释在主机侧分不开，要么把挡在前面的窗口退掉再测，要么用面板侧的读数。已把桌面上的遗留窗口列入交还前的清理。

## 三、工具

新增 [tooling/native/hard-reset-round.ps1](../tooling/native/hard-reset-round.ps1)：一条命令跑完一轮硬复位验收——写标记、可选 `-Dirty` 让写盘跨过复位、串口 `reset`、等回来、把 `*.txt` 全部列出来并按 `-Expect name=md5` 逐条判定。
`piano-play-probe` 是仓库里已有的探针（Part A 单帧解码 + Part B 真实在屏播放），这次以 `launchctl asuser 501 sudo -u piano` 跑通，二进制不落库、只记 SHA-256。