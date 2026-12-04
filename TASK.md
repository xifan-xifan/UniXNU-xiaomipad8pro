# TASK (2026-12-05 01:2x)

目标：piano 原生 macOS 27.3（26C5035r）日用可接受，保留 HyperOS OS3.0.309.0.WPYCNXM，全程无人值守（不再要求机主按键/确认/新备份）。
装机集现状：**已装 `out/persistent/ul102-rootuuid.img`（`fbd8683f353d893f...`，k27 到 0081 + 本机 ADT）**；`ul104-restartpanic.img`（`b3a75cc5...`，只多 `piano-restart-failover-panic=1`）被 0082 取代，不必再刷；新候选 `out/persistent/ul105-restartwdt.img`（`1536c2cce9ba4d98...`，唯一变量 kernel.macho `935c0ea8...` = k27 0082）已构建、未刷。
Data：seed b2583ea517732505、store LBA 117735999（linux_data）未动；userdata 出厂重置过，无备份需求。

## 板子状态（唯一人工步骤）
parked：一次 shutdown 重启把内核留在「活着但没有用户态」的状态，console 只回显、fastboot 空、无软件门（判决 `docs/results-2026-12-04-a-shutdown-restart-left-the-kernel-alive-with-no-userspace-and-the-monitor-will-not-rea.md`）。恢复只能机主长按电源 15-20 s 再短按开机。回来后一条命令：`tooling/native/esp-write-round.ps1 -ESP out/persistent/ul105-restartwdt.img -Expect 1536c2cce9ba4d98d2fceb4bf7504fc5d85e5cea05d19a09bcd84362418a079f -Tag ul105wdt -FromAbl`，随后 `tooling/native/overnight-suite.ps1 -Prefix ul105acc -Note <set>`。

## 本轮已完成（未刷、未上板的部分都写了「待跑」）
1. k27 **0082**：`patches/k27/0082-*.patch`。重启自己拿看门狗（arm 时 hold+freeze），喂狗搬到 stage 边界与三个合法慢点；`piano-restart-wdt=0` 可退。`docs/results-2026-12-05-k27-0082-*.md`、`docs/halt.md` 新节、`patches/k27/README.md` 补 0079-0082 行。主机测试 `test-piano-halt/guard/pm` 全绿。
2. ul105 ESP 已出并回传校验（`artifacts/ARTIFACTS.md` 末节）。
3. 白色控件的可量化量法：`?ramp=1` 六格 alpha 阶梯 + `pulse-controls.py --ramp` + `pulse-controls-check.ps1 -Ramp`；`RampTest` 三条合成图自测（7 条全过）。这直接检验「alpha 被乘两次」这一条对 0.6 白图标的解释，毛玻璃那条此前已排除。

## 未完成任务（按能独立验收排）
1. 板子回来 → 刷 ul105 → `overnight-suite`（三次冷启动 / 两轮往返 / 写盘中硬复位 / 正常重启自愈）。停住时应看到 `piano-halt: begin <stage>` 后 32 s 自动复位回到装机系统；这就是 0082 的验收。
2. 掉声回归：`fullscreen-audio-round.ps1` + `fullscreen-leg.ps1` 在真 B 站页复现「切几次全屏后没声」，读 `machdep.piano_audio_ledger`（事件 1 Refill、2 Start、3 Stop、4 Park、5 Rearm、6 Prime、7 Lead）。读法：`park`/`rearm` 只在系统睡眠那条路上发生（`audio_live_sleep` → `parked`），所以播放中变静音而账本没有新的 3，就是我们这侧的功放/mute 卡住；有 3 没有第二个 2，是 CoreAudio/页面侧自己停了没重开。判决进 `acceptance-summary`。
3. `-Ramp` 一轮：若覆盖率≈alpha（斜率 1）→ 白色控件不是合成问题，转去查页面状态/事件；若斜率≈2 → 合成端 alpha 被乘两次，改 NativeGopDisplay/WindowServer 那条混合路径。
4. GPU 池「会涨只还一部分」归因（`logs/gpu-leak-ratchet.log`）。
5. 真人项：触摸上下/左右、ABL 菜单条目、听感（音频只在 09:00-22:00）。
