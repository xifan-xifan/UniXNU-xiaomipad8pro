# 2026-12-03 21:1x hold 的往返离开渲染服务器线程，玻璃到了 115 Hz

## 判据

装机集 `out/persistent/ul93-holdasync.img`（`42a3c488d7ddf9ef…`）+ 插件 CDHash `9ee79781e07159f8…`
（frontend `0019-frontend-the-hold-ask-leaves-the-render-server-s-main-thread.patch`），kc/adt/seed 与 ul92 逐字节相同，
种子 `b2583ea517732505`、Data store `linux_data` LBA 117735999 未动。20:50:25-21:01:54 由
`esp-write-round -Tag ul93holdasync` 与 `metal-bundle-swap -Tag ul93metal` 无人值守跑完，两轮都 PASS，
marker 写读一致，面板 `mode: live 120 Hz`。

| 这条量了什么 | ul91（hold 在 ws_main_thread） | ul93（hold 在 encode 队列） |
|---|---|---|
| display-link target cadence | 76.43 Hz，p50 14.12 ms，missed vsync 2613/4584 | **119.97 Hz**，p50/p99 8.33/8.33 ms，0 个离格，missed 2，重复 0 |
| DPU 真的锁存了多少（`clean: shown`） | 与 target 同步 | **7590 帧 / 65.8 s = 115.31 Hz 在玻璃上** |
| WindowServer CPU | 探针前 1.3 %、后 3.1 % | 前 0.6 %、后 2.8 % |
| 内核 hold 处理 | held n=10876 avg=1us max=25us | held n=1840 avg=0us max=8us（`machdep.piano_gpu_hold`） |

`daily-checks -Tag ul93`：0 条 FAIL（`logs/ul93-daily.log`）；音频这条今天按机主的话留到白天（09:00-22:00）再跑。
`drawable presentedTime` 7198/7198 全零，脚本早就把它记成 HOLD 而不是回归，玻璃上的数由 DPU 的 shown 计数给出。

## 为什么是这一刀

ul92 上数到的事实：内核里每帧那一次 `0x720a` 只花 0-1 µs，而 `sample 158` 里 ws_main_thread 89 次采样有 75 次停在
`commit → displayhold::take() → IOConnectCallStructMethod → mach_msg2_trap`。也就是说耗时不在我们的 handler，
而在等回执的那 11 ms —— 而等的正是那条还要顺手把下一帧搭出来的线程。第三方进程在同一 selector 上量到 4.2 µs，
但它的调用被 `kIOReturnUnsupported` 提前挡回（`machdep.piano_gpu_tunnels` 的 asks 环里 WindowServer/720a 才是真跑通的那条），
所以消息路径本身从来没有被排除过，排除它的是个跑不到同一段代码的探针。

0019 的做法：`commit` 只置 `holdWanted`，真正 `call(0)` 挪到 `submit` 的开头（本来就要在那条队列上提交这一帧），
`gDeferred`/`waitUntilScheduled` 改按「这一帧问没问过」分支，不再按票号是否已经到手分支。
每帧一次问、一次结束的顺序没变，内核看到的还是每帧一张票，只是没有人在主线程上等回执。
`machdep.piano_gpu_tunnels` 里 `WindowServer/720a` 还在，`tickets` 与 `ends` 相等（12085/12085），
所以 hold 没有变成只问不收。

## 还欠的

- 装机集又换了一次（ul92 → ul93），手指判决按规矩要在 ul93 上重取一次；触摸旋钮逐字节未动，
  现挂的仍是 ul92 那份（`logs/touch-axis-ul92-{ud,lr}.json`）。
- 整链验收要在 ul93 上重跑（`overnight-suite.ps1 -Prefix ul93acc -Legs all`，21:10:30 起）；
  白天补 `daily-checks -Tag ul93acc -Audio`。
- 设备内菜单那条腿还等机主按一次电源+音量下。