# TASK (2026-12-04 07:1x)

目标：piano 原生 macOS 27.3（26C5035r）日用可接受，保留 HyperOS OS3.0.309.0.WPYCNXM，全程无人值守（不再要求机主按键/确认/新备份）。
装机集现状：**已装 `out/persistent/ul96-restartword.img`（9b3b55b7…，k27 到 0078，启动词里没有 piano-restart-failover）**；待验收 `ul97-failover.img`（8a398af6…，0079）从未写过；候选 `ul98-haltwatch.img`（bf40bbb1…，0080，只差 kernel collection）。锁版见 `outputs/manifests/native-macos-27.3.json` 的 `locked_set_2026_12_04`。
Data：seed b2583ea517732505、store LBA 117735999（linux_data）未动；userdata 出厂重置过，无需备份。

## 12-04 10:1x the ABL door itself is broken (this is tonight's main line)
`reset fastboot` no longer reaches ABL fastboot. Two defects, both repaired by `patches/k27/0081-*.patch`: the OID
`machdep.piano_restart_started` lacks CTLFLAG_KERN, so PianoDwc3's mark returns EPERM, and the mark never claims the restart word, so
PEHaltRestart carries the asked reason back to normal. Evidence and the measurements are in
`docs/results-2026-12-04-the-console-reset-lost-its-reason-twice-over.md`; the kernel is built (`kernel-k273-0081-s0001-native.macho`
`c81abfbde0b6eeda...`, built, to be run) and no ESP carries it yet. Getting it onto the medium needs one ABL entry, bought by spending
the 7 remaining `slot-retry-count:a` (one per macOS boot) or by one press of the power key. After that, esp-write-round's phase 2,
switch-round, slot-rearm and the cold-start legs need nobody.

## 板子状态与恢复入口（唯一的人工步骤）
机主长按电源 15-20 s 再开机。`tooling/native/watch-and-resume.ps1`（watch PID 120164 → 子链 PID 122440，`logs\ul97failover-watch.log`）会自己写 ul97 并跑完整套腿；每趟等 300 min、歇 20 min、最多 12 趟，只有 exit 5（板子没答）才重试。

## 验收（缺一不可，全要实机；表由 `tooling/native/acceptance-summary.ps1 -Prefix ul97failover` 出）
三次冷启动 / 两轮 macOS<->HyperOS 往返 / 写盘中硬复位恢复 / 正常重启自愈 / 单帧硬解 + 连续播放 / 电脑切换与设备内 ABL 菜单分别验收 / `daily-checks.ps1` 全绿。GPU 日用三项（全屏进出动画卡、bilibili 白色控件透明、拖鼠标闪烁）不在表里，量法：`flicker-catch.ps1`（诊断 RAM 镜像带 piano-touch-inject=1）、`daily-checks.ps1` 的 cadence 腿。

## 未完成任务
1. ul97 验收跑完 → 读 `logs\ul97failover-acceptance.md` 的 OPEN 行。重启腿的 witness 会给 `last stage completed: X`；配合 0080 的 `piano-halt: begin <stage>` 定位停机卡住的那一步。
2. 触摸两轴要真手指且同 boot：ul97 装完后跑 `tooling/native/touch-axis-probe.ps1 -Judge`（ud、lr 各两下）。
3. 白天（09:00-22:00）跑 `tooling/native/daily-checks.ps1 -Tag ul97failover -Audio`（音频与连续播放）。
4. ul97 判决出来后：若 `piano_psci_reset()` 到点仍不能自愈，写 `ul98-haltwatch` 再看 bite 是否兜住；若停了那一步被指认，再谈 0081 的真修复（先证据后补丁）。
5. 上游每轮 `git fetch lenzhang main` 看一眼；现在 tip `5ba8df86`，`HEAD..lenzhang/main`=0。

## 本轮改过的文件（都已 push，origin/main tip `93d6f7f3`）
`patches/k27/0080-*.patch`、`patches/k27/README.md`、`tooling/k27/piano-guard/piano_guard_policy.h`、`tooling/k27/test-piano-guard.sh`、`docs/halt.md`、`docs/boot-guard.md`、`docs/display-flip-release-period.md`、`docs/results-2026-12-04-the-parked-restart-stops-printing-as-well-and-only-the-network-stack-still-answers.md`、`tooling/native/flicker-catch.ps1`、`tooling/native/watch-and-resume.ps1`、`artifacts/ARTIFACTS.md`、`outputs/manifests/native-macos-27.3.json`、`HANDOFF.md`。

## 阻塞
板子停在停机半途（console 停打、命令口不回、2222 refused、只有网络栈回 ping），`reset` 动词在哑掉的那条口上，软件无解；解除条件＝机主长按电源。压缩后先读本文件。

## 12-04 10:4x 机主的两项报告（全屏动画卡 / 切几次没声 / 白色控件不悬停不显示）：能机器判的都判了
新增并已 push（`2026-12-04..b3dcf346` 见 `git log`）：`tooling/native/overlay-controls-check.ps1` 加 `overlay-pixels.py`
（页面上三个色块就是判据：红=无 backdrop-filter 的栏、绿=有 backdrop-filter 的栏、品红=页面确实在屏），
`tooling/native/fullscreen-audio-round.ps1`（一条长流 + N 个真 AVPlayer 视频窗口，按 `machdep.piano_audio_ledger` 的
start/stop 判），`daily-checks.ps1` 的 7c 腿改成按 start/stop 判。判决与三次假 FAIL 的仪表 bug 记在
`docs/results-2026-12-04-the-page-keeps-its-own-bars-over-the-clip-and-one-long-stream-survives-five-video-windows.md`。
窗口态：两栏都在屏上（红 848x38/面积 16112、绿 848x40/面积 16960，同一 x），所以玻璃特效在能驱动的形态下不是原因，
`-GlassOff` 留给真人那一轮。音频：一条流 32.9 s 不间断扛过五个视频窗口，stop 记录在样本播完之后。
剩下的只差一件事：真·全屏切换。WebKit 无手势拒绝 `requestFullscreen()`，`System Events` 按键这条 -1712 超时，装机集的
51 个 `machdep.piano*` 里没有 touch 注入 OID（注入只在诊断 RAM 镜像里）；所以这一轮必须机主用手做，判据在
`docs/host-checklist.md` 最后一节。
