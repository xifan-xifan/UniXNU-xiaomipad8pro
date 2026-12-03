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