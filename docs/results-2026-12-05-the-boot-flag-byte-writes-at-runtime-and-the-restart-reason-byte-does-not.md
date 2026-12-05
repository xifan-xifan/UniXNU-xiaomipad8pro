# 2026-12-05 16:0x 同一条 owner 通道：boot flag 那一格运行时写得进去，重启原因那一格写不进

`setRestartReason` 的 `0x00 -> 0x00` 有两种解释：这条通道在 early boot 之后根本写不动 SDAM，或者只有重启原因那一格被关了。这一轮把两者分开了 —— 用的是同一台机器、同一次启动、同一套 SPMI 通道（PPID 0x071、EE 0 的 observer 读 + owner 写），只不过换了字节。

| 步 | 命令 | 结果 |
| --- | --- | --- |
| 1 | `sysctl -n machdep.piano_bootflag` | `before=161`（`0xa1`：magic + ONCE_ANDROID，一次待处理的切安卓） |
| 2 | `sysctl -w machdep.piano_bootflag=3` | `machdep.piano_bootflag: 161 -> 0`（请求 3 = 清一次性位，`piano_bootflag_encode(0)` 就是 0） |
| 3 | `sysctl -n machdep.piano_bootflag` | `after=0` |
| 4 | `sysctl -n machdep.piano_sdam_survey` | `40: 00 00 00 00 04 00 00 00 00 00 ...` —— 0x49 已经是 `00`，0x48 仍是 `00` |
| 5 | 同一启动里更早的 `reset fastboot` | `SDAM restart reason 0x00 -> 0x00 (APID 586)`：写 0x48 不落地 |

判据：第 4 步是从 observer 通道独立读回来的，不是 sysctl 自己报的那个数，所以运行时写 SDAM 是**真的写进去了**。同一时刻 0x48 写不进去，因此这不是总线、不是锁、不是 APID 归属，而是那一格自己的权限：early boot（k27 0057）能写，起来以后不能写。

三件事跟着定下来。

1. 无人值守的门只能装在启动集里，由内核在 early boot 写：`piano-reset-to=bootloader`（`ul125`/`ul126` 带的就是它）。运行时的 `reset fastboot` 不再当作候选，`setRestartReason` 新加的状态字（`29b323c0`）留着，是为了看 PMIC 到底回的是 denied 还是干净但无效 —— 这一条要等上机才有答案，但不影响上面的结论。
2. macOS→安卓这一腿不需要按键：`sysctl -w machdep.piano_bootflag=1` 写好一次性位，再走一次普通重启，选择器就会起 HyperOS。双向切换的验收可以用它，机主只需要在真要做冷启动轮时在场。
3. 顺带清掉了一个隐患：板上原来挂着 ONCE_ANDROID（161），也就是说任何一次冷启动都会先进安卓。现在这一格是 0，冷启动回到 `installed.json` 的 macOS 线。这一改动只在 RAM 里的 PMIC SDAM 上，不落盘，跨彻底断电会回到当时的持久状态。

边界：没有写盘、没有换启动集；boot flag 是一次 PMIC SDAM 写，写的是切换位本身，语义上就是把"下一次进安卓"这个待处理请求取消掉。