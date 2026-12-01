# 2026-12-02 00:04 合成端本来就跑满 120 Hz：把网页关掉量到 119.42，整机跑日常检查量到 120.00；掉到 57.63 那一发是 WindowServer 自己占满一核

## 为什么做这个测量

v2 §12 的"桌面/GPU"行一直记"部分，缺口是节拍"：合成端 59.43-59.59 Hz，而面板两条 INTF 按 120.04 Hz 扫；
`docs/drivers/presented-time.md` 因此停在 HOLD，并注明"下一步该先定实验设计，不是先改驱动"。
那条 59.43 Hz 是"干净冷启动、开机后零干预"量的——但自动登录会把 Safari 连同上次的标签页一起恢复回来，
B 站那两个标签页一直在放，所以那一发并不是零干预。把"屏幕上有没有东西在连续出帧"单独摆出来量。

## 三发测量（同一台板子、同一发启动、同一套探针参数）

探针 `tooling/native/piano-frametime`（板上 `/Users/Shared/piano-frametime`），三发都是
`--fps 120 --seconds 60 --load 16`，读 JSON 里的 `display_link_target`（合成端目标时间戳，
和 `tooling/native/daily-checks.ps1` 用的同一条腿）：

| 条件 | 目标节拍 | 间隔数 | p50 | p99 | 不在网格 | missed vsync | WindowServer CPU |
| --- | --- | --- | --- | --- | --- | --- | --- |
| A：开机自动恢复的 Safari，两个 B 站标签页在放 | **57.63 Hz** | 3457 | 16.679 ms | 31.441 ms | 252 | 3729 | 99.9 % |
| B：`pkill` 掉 Safari 和 WebKit，静置 20 s | **119.42 Hz** | 7164 | 8.333 ms | 8.333 ms | 34 | 35 | 11.4 % |
| C：`open -g -a Safari` 把 Safari 放回去后跑整套 `daily-checks`（`-Tag ul64cad`） | **120.00 Hz** | 7198 | 8.33 ms | 8.33 ms | 0 | 0 | 未记 |

B、C 两发说明合成端能干净地按 120 Hz 出帧：C 那一发 7198 个间隔全在 8.333 ms 网格上，一个 missed vsync 都没有。
A 那一发 WindowServer 一个人占掉将近一整核（99.9 %），B 只有 11.4 %。

面板自己从不跟着降：A 期间读 `machdep.piano_dpu_snapshot`，`intf1`/`intf2` 的 frame 计数
92605 → 92859（两次采样约 2.1 s，≈120 Hz），`mode: live 120 Hz`。A 的形态是**面板按 120 Hz 扫、合成端只按 ~58 Hz 提交**，
每个 swap 占两个 vsync——机主说的"动画还是有点卡"就是这个错位。

## 由此更正的结论

- 12-01 验收表里"干净冷启动、开机后零干预也是 59.43 Hz（`logs/ul58-daily.log` 20:22:46）"不成立：那一发同样带着恢复回来的 Safari。
  合成端的真实基线是 120 Hz（C），不是 59.5 Hz。
- "有 WebContent 进程"不是判据：C 那发 WebContent 在跑，节拍仍是干净的 120 Hz。判据是**屏幕上有没有东西在连续出全屏新帧**。
  A 里那两个标签页在放视频，所以每帧都要合成整屏。
- 所以剩下的缺口不在面板时序、也不在 `piano-dpu-flip`/presented-time 那条链上，而是**连续全屏内容下每帧 swap 的开销**：
  合成端在满负荷下只能做到约每两个 vsync 一次 swap。这和机主报的"全屏和小屏来回切很卡"、
  以及 `docs/results-2026-11-30-fullscreen-video-loops-three-frames-because-the-gpu-pool-is-full.md` 是同一条线，
  下一步该看 GPU 池和 DPU flip/clean-skip 每帧的代价，而不是去改节拍发布。
- `presented-time.md` 的 HOLD 要的是这条线上的因果闭合。节拍这一半现在有闭合了（57.63 由满负荷合成解释，
  与 flip 模式、开机后是否被动过手脚无关）；呈现时间戳那一半没变：A、B 以及 C 三发都是
  `zero_presented_time` 等于全部提交帧（3457/3457、7165/7165、7200/7200）。

## 对检查工具的影响（已改）

`tooling/native/daily-checks.ps1` 原来那条"55 Hz 地板"引用的就是 59.5 Hz 这个被网页污染的基线。现在改成：
地板提到 110 Hz；读数低于 110 时先看探针前后各取一次的 WindowServer CPU——
CPU 已经 ≥50 % 就记成"合成端饱和"的已知性能项（指向本文），否则判 FAIL，
因为这时的 120 Hz 基线是 C 那种当场可复现的状态。

## 顺带记一个操作坑

A 那种状态下 `gop-shot` 会一直拒绝出帧（`scanout kept changing`），所以 `daily-checks` 的两发取帧
（`shot:` 和 `shot after 45 s idle:`）拿不到文件，1b 那条"用静止帧大小区分桌面和锁屏"的判据也就没有证据
（`logs/ul64cad-daily.log` 00:02:04 就是这个）。量显示帧之前要先让屏幕停下来。

## 还没解的

- 满负荷 swap 的每帧代价（GPU 池、clean-skip、DPU flip）没量过。
- 机主报的"全屏几切之后画面循环闪烁、声音掉"发生在 A 那种饱和状态里，先记在这儿，等每帧代价有数了再看是否同源。
- A、B 两发 JSON 在 `logs/ft-A.json`、`logs/ft-B.json`，C 在 `logs/ft-ul64cad.json`（都不入库）。
