# 2026-12-05 15:16 免按键的门在健康启动里也只走通一半：内核答了、板子重启了，重启原因字节没进去

实测窗口：装机集 `ul113-budget`（`out/persistent/installed.json` 那套）。板子当时是活的且健康 —— ssh 通、`uptime` 21 min、ADC `11 of 11 channels on; 0 failed`、GPU `lvl=7 mhz=607`（不是钉住的 160）。

| 通道 | 动作 | 结果 |
| --- | --- | --- |
| COM5 内核监视器 | 探针 `codexping<HHMMSS>` | `alive`：`unknown command: ` 回到我们自己发的那一行 |
| COM5 内核监视器 | `reset fastboot` | 进了内核：`SDAM restart reason 0x00 -> 0x00 (APID 586)`、`piano-restart-word: the restart begun at 1534462 ms`、`restarting` |
| 复位之后 | `fastboot devices` | 空；Windows 只枚举到 `USB\VID_1209&PID_0001\PIANODBG`（PianoDwc3 的 gadget），也就是 ABL 读到的重启原因仍是 normal，又启动了 macOS |

同一台机器在下一轮启动（约 25 min）读 `machdep.piano_sdam_survey`：

```
40: 00 00 00 00 04 00 00 00 00 a1 00 00 00 00 a0 4c
```

字节 0x48（重启原因，k27 0057 写的那一格）是 `00`；字节 0x49（安卓/macOS 切换的 boot flag）是 `a1`，`machdep.piano_bootflag` 报同一个 161，所以这一格的读是活的，不是整段 SDAM 看不见。字节 0x44 是 `04`，和 0x48 差四个字节：本轮不给它归因（`piano-restart-word` 是另一条链，当时带的是 normal），只把形状记下来。

和已有记录的对照：`docs/boot-guard.md` 第 111 行是同一个写法的成功样本（`SDAM restart reason 0x00 -> 0x04`，下一次复位进 ABL），`HANDOFF.md` 第 112、778 条是停车态的 `0x00 -> 0x00`。今天这次把范围从停车态扩到了一次健康启动，所以运行时的门不能算已经修好：能重启是真的，能选 ABL 是没证明的。

下一步的量法：`package/PianoDwc3/PianoDwc3.cpp` 的 `setRestartReason` 现在把三次 SPMI 事务各自的状态字（`kDone|kFailure|kDenied|kDropped`）和相邻的 0x49 一起打出来（提交 `29b323c0`）。这两种读法分开的是两件事：状态字带 denied 或 dropped，就是 PMIC 在 early boot 之后对我们关了这一格的写权限；状态干净而回读仍是 `00`，就是这条 owner 通道在 SDAM 这一格上不落地。判决要等带这一改动的图上机。

边界：本轮没有写盘、没有换启动集，只有一次由内核自己完成的重启；Data 与 store seed（`b2583ea517732505`）未动。
