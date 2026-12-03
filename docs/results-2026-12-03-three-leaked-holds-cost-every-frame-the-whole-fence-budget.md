# 2026-12-03 22:3x 三张没结束的 hold 让每一帧都赔掉整个 fence 预算

## 一夜四个数

同一块板、同一份 probe（`piano-frametime --fps 120 --seconds 60`，量的是 display-link 的 target 回调）：

| 装机集 | 插件 | target cadence | 玻璃上（DPU `clean: shown`） | 内核 hold |
|---|---|---|---|---|
| ul91（hold 在 ws_main_thread） | b08007ff | 76.43 Hz，p50 14.12 ms | 与 target 同步 | tickets==ends |
| ul93-holdasync（0019，挪到 encode 队列） | 9ee79781 | 21:08 **119.97 Hz**，p50/p99 8.33/8.33，0 离格 | **115.31 Hz** | tickets==ends 12085/12085 |
| ul93 同一套，21:44 那次开机之后 | 9ee79781 | 95.0 Hz，p50 8.33 / p99 19.3，1489/5704 是双倍间隔 | 86.93 Hz | tickets==ends |
| ul94-holdask（0020，挪到插件自己的线程） | 07cf1c5f | **3.17 Hz**，p50 316.6 ms | 不量了 | **tickets 812 / ends 809，outstanding 3** |

316.6 ms ≈ 38 个 vsync，而 `NativeGopDisplay::holdCoverFence` 的预算上限正好是 250 ms —— 也就是说每一帧的拷贝线程都把预算睡满。
机制写在 `package/NativeGopDisplay/NativeGopDisplay.cpp:2370` `holdWantAtSwap`：swap 到达那一刻取 `want = ends + outstanding`，
然后 `holdCoverFence`（`:2385`）以 1 ms 为步长等 `ends >= want`。outstanding 被永久卡住 3，want 就永远比 ends 超前 3，
每帧都要等未来三帧的 ends 才罢手。0020 之前 outstanding 从没离开过 0，所以这条腿从来没被这样惩罚过。

## 为什么 0020 会漏票

`askSoon()` 把票号写进一个 64 槽的环（`gAskRing`），先置 `PENDING`；`endSlot()` 在 didSchedule/finish 里最多等 5 ms，
等不到就 `return` —— 于是那三帧的票后来才被 `askRun` 写进环里，再也没人 `call(ticket)`。漏的三张是在登录风暴那阵问的，
之后 `812/809` 一直稳着，说明是这一次性饥饿，不是每帧都漏；但一次性漏三张就够把玻璃打回 3 Hz。
这条同时说明另一件事：**这条腿对「漏票」的容错是零**，任何将来在 commit 阶段问 hold 的做法都必须保证票一定被结束。

## 退路已验证

`metal-bundle-swap` 把上一版插件（CDHash `9ee79781`，0019）推回 ul94 的 ESP：信任缓存是叠加生成的
（`a5c3e5d2` 同时装 ul93 与 ul94 的 CDHash），所以 `*.prev` 是真退路。22:30:53 推完、22:32:10 `PASS swap`，
板子回到 0019 的行为。**换插件不需要重写 ESP**，这一条以后每次都能在两分钟内回滚。

## 为什么还是要挪

ul93 在同一份镜像上出现 95 / 120 两态，与 probe 负载无关（0/16/32 → 94.9/95.0/95.2），p50 一直是精确的 8.33 ms，
只是每四帧多插一个双倍间隔（18.89 / 14.44 成对出现），GPU 只忙 0.93 ms。慢的证据指向 swap 与 hold 的先后：
`submit` 侧才问 hold，swap 可能先于自己的 hold 到达，于是拷贝线程替它补整帧。0021（装机集 `ul95-holdend`，
`ecf61390452576a0…` + CDHash `acbc2022a955cc1b…`）不改变「在 commit 里问」这一点，只把「end 先到」改成交接：
环槽多一个 `ENDPENDING` 标记，`askRun` 拿到票后如果发现票已被要求结束就立刻 `call(t)` 结束它。
数还没量（22:35:18 起在写 ul95），量完补在这份文档末尾。
## 22:5x ul95-holdend（0021）补上：票不漏了，但 14 ms 的帧周期回来了

装机集 `out/persistent/ul95-holdend.img`（`ecf61390452576a0…`）+ 插件 CDHash `acbc2022a955cc1b…`，
22:35:19-22:47:11 两轮无人值守 PASS（`esp-write-round -Tag ul95holdend`、`metal-bundle-swap -Tag ul95metal`）。

| 探针负载 | target cadence | p50 | p99 | missed vsync | 回调数 |
|---|---|---|---|---|---|
| 0 | 77.74 Hz | 13.86 ms | 19.73 ms | 2535 | 4666 |
| 16 | 78.60 Hz | 13.80 ms | 19.70 ms | 2483 | 4716 |
| 32 | 77.80 Hz | 13.87 ms | 23.22 ms | 2531 | 4668 |

`machdep.piano_gpu_hold` 从开机到三轮探针结束都是 `tickets == ends`（1147/1147 → 15986/15986）、`0 outstanding`、
`0 with nothing held`：交接那一招把 0020 的漏票修好了，3 Hz 那种惩罚没有再出现。
代价是 p50 从 ul93 的精确 8.33 ms 回到 13.8 ms —— 换句话说，只要 hold 是在 commit 那一刻问的（哪怕主线程不等它），
帧周期就回到 ~14 ms；把问挪到 encode 队列（0019）才让 p50 落到 8.33 ms 的格子上，代价是每四帧插一个双倍间隔。
两种形态都不稳定地满足 ≥110 Hz，而 ul93 那份镜像自己就在 95 与 120 之间跳过两次（同一镜像、同一 probe、与负载无关）。

所以今晚不再动这块代码：把插件退回 0019（CDHash `9ee79781`，ul95 的信任缓存本来就含它，`metal-bundle-swap` 两分钟回滚，
22:52:37 起在推），验收链跑在这套「ul95 ESP + 0019 插件」上。下一个要回答的问题不是第四版补丁，而是
**同一份镜像为什么会落在两种帧周期上**：在同一次开机里每隔几分钟重复一次 60 s 探针，同时记
`machdep.piano_gpu_state`（skinband 的 lvl/mhz）与 `machdep.piano_dpu_snapshot` 的 late/fallback 计数，
看它是随时间退化、随温度退化，还是随开机后桌面上的窗口数退化；这决定下一步该往内核 fence、DPU 时序还是前端流水线里找。

## 23:0x 两次开机的差别量到了：不是 GPU，是提交落在 vsync 之后第几毫秒

把两份 probe 的逐帧记录（`frames` 列 `display_link_timestamp_s` / `cpu_submit_s` / `gpu_start` / `gpu_end`）按
「提交比这一帧的 link 时间戳晚多少」分桶：

| 那次开机 | 帧数 | 平均晚多少 | 分桶（晚 X ms : 帧数） | 平均 GPU |
|---|---|---|---|---|
| 119.97 Hz（`logs/ft-ul93.json`） | 7198 | 9.70 ms | 9 ms：7140 / 10 ms：54 | 2.30 ms |
| 95.00 Hz（`logs/ft-r1.json`） | 5703 | 10.39 ms | 2 ms：700，6 ms：658，8 ms：669，10 ms：2103，14 ms：667 | 0.94 ms |

快的这一次是锁死的：每一帧都在 link 之后 9.7 ms 提交，一格不差，慢的那一次同一段延迟摊在 2/6/8/10/14 ms 上。
也就是说这两态的差别不在 GPU（快的那次 GPU 反而更忙，2.30 ms vs 0.94 ms），也不在 hold（两态都是
tickets==ends、内核 handler 0-1 µs），而在 vsync 之后渲染服务器线程多久能把这一帧提交出去 —— 9.7 ms 只剩 3 ms 富余，
抖 ±4 ms 就整帧滑一格，这正是慢态里每四帧一个双倍间隔的来源。
下一步该量的是 link 回调 → commit 这一段花在哪（`waitUntilScheduled` 等的是上一帧的 scheduling handler，
在 hold 开着的时候它就是节拍的来源），而不是再换地方问 hold。

## 23:3x 同一次开机连着量五次：0021 就是 120 Hz，之前的 78 是上一次开机的事

插件换成 0021（CDHash `acbc2022…`）之后那一次开机（22:47 那次，走的是完整 ESP 写入 + 首次登录）量到 77.7-78.6 Hz；
23:14 只推插件重启的这一次开机，连着五次 60 s 探针：

| 次序 | target cadence | p50 / p99 | missed vsync | link 回调 |
|---|---|---|---|---|
| 1-4 | 120.00 Hz | 8.33 / 8.33 ms | 0 | 7201 / 7200 / 7200 / 7200 |
| 5 | 119.98 Hz | 8.33 / 8.33 ms | 1 | 7199 |

`machdep.piano_gpu_hold` 在这一万多次提交之后仍是 `tickets == ends`（38972/38972、`0 with nothing held`）；
中途读到过一次 `1 outstanding` 不是漏票 —— 0021 在 commit 与 didSchedule 之间本来就会有一张活着的票，
`outstanding` 在这版里不能当漏票探针（0020 那种"永远 3 张"才是漏）。

于是 78 / 95 / 120 三个数不是三个版本的差别，而是**同版本在不同开机下的两态**：目前两次好态都出现在
「只推插件、重启后安静几分钟」之后，两次坏态（78、95）都出现在「ESP 整盘写入 + 首次登录 + 桌面里还留着
TextEdit / VTDecoderXPCService / openAndSavePanelService 这些进程」之后（那几次的 `machdep.piano_gpu_tunnels`
名册里都有它们，好态那次没有）。所以下一个要做的不是再改 hold，而是在同一块好态的板上开一个窗口再量一次，
看每帧的合成面数是不是那把锁；这条要在机主不在跟前沿着做，改一版少一版不如先把这个开关找出来。
