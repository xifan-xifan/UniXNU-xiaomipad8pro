# 2026-11-29 凌晨三点前：完整曲线拿到了，"观察工具跑不完"是按负载打折的

装机集不变（`boot_a` macOS `df6d5a18…` / Android `7c444a2d…`，ESP `42eae0f9…`）。
本篇接 `results-2026-11-29-the-load-decays-after-all-and-a-sampler-replaces-the-spot-checks.md`，
用的就是它装的采样器。

## 一、一次启动的完整曲线（采样器原始输出）

启动 B 的 `kern.boottime` = 17:02:05Z，采样器每 45 s 一行，`down` 是连不上：

| boot+ | load1 | load5 | load15 | nproc |
| --- | --- | --- | --- | --- |
| 0..450 s | `down`（SSH 还没起来，11 行） | | | |
| 495 s | 213.51 | 300.38 | 165.20 | 467 |
| 540 s | 93.70 | 254.37 | 155.88 | 478 |
| 586 s | 44.37 | 218.84 | 147.86 | 475 |
| 631 s | 21.63 | 188.43 | 140.32 | 475 |
| 677 s | 10.20 | 162.07 | 133.09 | 474 |
| 723 s | 4.87 | 139.41 | 126.24 | 478 |
| 814 s | 5.60 | 105.10 | 114.35 | 485 |
| 997 s | 2.27 | 58.57 | 92.92 | 486 |
| 1225 s | 2.06 | 29.05 | 72.00 | 494 |

三件事一眼看出来：

1. **尖峰在 SSH 起来之前就结束了**。第一条读数 boot+495 s 时 `load1` 已经在往下掉，
   而 `load5=300` 说明真正的峰在 boot+300~450 s 那一段——正好是 root shell 还没起来的窗口。
   之前所有"boot+23 min load 663"的读数，量的都是这条尾巴的 `load1`／`load15`，
   上一篇说它"还在涨"其实是 `load5`/`load15` 的滞后，不是新的活动。
2. **`load1` 自己回落得很快**：213 → 5 用了不到 4 分钟；`load15` 到 boot+20 min 才降到 72。
   也就是说 660~700 那种数是峰还在的时候读的，退去是常态，上一篇的"不退去"是把滞后当成了持续。
3. SSH 可用点是 boot+ 约 8 分钟，和 `results-2026-11-28-the-boot-storm-measured.md` 量的
   "launchd 排到我们的开机作业要 400 s"是同一件事的两侧。

## 二、"ps/top/sample 跑不完"这堵墙要改成按负载打折

同一台机器、同一次启动，只是时刻不同：

| 时刻 | load1 | `ps -Arc` | `ps -Ace -M` | `top -l 2` |
| --- | --- | --- | --- | --- |
| boot+9 min | 213 → 79 | 未试 | 未试 | 未试 |
| boot+12 min | 25 | 秒回（4 个 U、3 个 R） | 1429 行，1419 S / 6 U / 3 R | 82.6 % idle |
| boot+16 min | 7 | 秒回 | 秒回 | 82.6 % idle，随后一次 75.9 % idle |

上一篇里 `ps -Ac -o state=` 5 min 不返回、`top -l 1 -n 0` 2.5 min 不返回，是在 `load1` 几百的时候试的。
负载降到个位数以后，同一批命令全部秒回。所以那堵墙不是"按 pid 深挖的内核路本身坏了"，
**是它在负载高的时候被排不到**——结论仍然是"峰内看不清"，但原因从"路不通"改成"排不到"，
下一跳该往"怎么在峰内取到样本"走，而不是先去做一套新的内核侧记账。

顺手做的是把普查脚本收了进来：`tooling/native/piano-storm-census/`（`com.unixnu.piano-storm-census`，
`RunAtLoad` + `LaunchOnlyOnce`，15 s 一轮共 80 轮，只在 `load1` 过 60 时才做重样本，
每次重样本都带 `timeout`，最多 6 份，落 `/var/tmp/piano-storm-census{.txt,}`）。
它不进 `configs/userland.toml`，只手工装，属于诊断件。启动 B 就是它录的，读数单独成篇。

## 三、这台机器现在到底能不能用

boot+12 min 以后的读数：`top` 稳态 82 % idle，`find /usr/lib -name '*.dylib'` 50 ms、
`find /System/Library/Frameworks -maxdepth 2` 126 ms，`swapouts=0`，`compressor=0 B`，
显示侧 `NativeGopDisplay` 每 10 s 约 390 个 VBL tick、`0 times the tick stopped`、
`0 copy wakeups over 20 ms`、`0 VBL ticks over 20 ms late`，GPU 温度上限被 skinband 压在 level 2（222 MHz），
电池 94 %。也就是说峰过之后的这台机器是空的、快的。
开机头十分钟重，但"连 `ps` 都跑不完的机器不算能用"这句现在要收窄成
"**开机头十分钟**连 `ps` 都跑不完"。这一条还是日用验收的开放项，只是范围小了。

## 四、下一步（按代价排）

1. 启动 B 的普查读数出来以后先对账：峰内的 R／U 计数、重样本能不能取到。
2. 如果重样本在峰内仍然取不到（启动 B 大概率赶不上峰，因为 launchd 400 s 才排到它），
   就把采样点提前：同一笔 ESP 写入里同时加 `piano-bootflag-write=1`（设备内切换要的）
   和 `piano-usb-shell=1`（USB 用户管道提前可用），这样 PC 侧在 boot+30 s 就能开始录。
3. cryptexd 的假设补全（`Preboot/Cryptexes/ExclaveOS`、`Rosetta`）——
   `results-2026-11-28-the-boot-storm-measured.md` 记的"下一个具体实验"，还没做。
