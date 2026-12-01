# 2026-12-01 第一次真的去睡：park 过了，freeze 握手没过来（两次同一掩码 0xfe）

诊断集 ESP `ul59-sleep.img` `e0c159d512a1849279d2f3d22bdd3c33f1cd504754dd2e80561fba6e6c40e5dc`，从装机集 `ul47-backlight.img` `42f09c84…` 直接派生：KC、ADT、信任缓存、Data 种子 `b2583ea517732505`、store 窗口 LBA 117735999-124027647 全同，只在启动行的 ADT 尾上加了五个词 `piano-sleep=1 piano-sleep-state=0 piano-sleep-test=180 piano-sleep-test-count=3 piano-sleep-max=30`（`docs/power.md` §6 的 S1：CPU 停在 WFI，每 180 s 自动睡一次共三次，每次 30 s 后定时器自己醒）。构建 `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul47-backlight.json --entry macos --root-part linux_rootfs --name ul59-sleep …`，写入走 `maint-session … maint-exit`（NAS 备份集 `persistent-boot-20261201-210827-k2pbw0ed`：GPT 主/备、`boot_a` `df6d5a18…`、`boot_b`），21:15:12 与 21:32:30 各起一次。

## 一、睡眠真的被请求了，也真的走到 park

`sysctl machdep.piano_sleep` 起来就是 `on; state 0, poll 100 ms, wake mask 0x1, max 30 s` —— ADT 尾里的 `piano-sleep=1` 内核读到了（0066 的合并行生效）。两次开机的控制台（`logs/ul59-s1-com5.log`、`logs/ul59-b1-com5.log`）：

```
piano-sleep: test sleep 1 of 3 (piano-sleep-test): asking IOPMrootDomain to sleep now
IOCPUSleepKernel enter (piano: suspend-to-idle)
piano-sleep: wake sources: power key and volume-down PON APID 581, cover gpio80 IO 0x1, keyboard gpio95 INTR_CFG 0x756, Type-C APID -1
piano-sleep: suspend 1: CPUs down to wfi, wake on power-key timer, poll 100 ms, watchdog armed (32 s bite)
piano-sleep: automatic wake after 30 s (piano-sleep-max)
piano-sleep: suspend 1 entry: RPMh sleep aosd 0 entries 0.000 s, cxsd 0 entries 0.000 s, ddr 0 entries 0.000 s
PianoWifi: stage 718: level 7: stopped on request (a suspend or a shutdown), its normal end
piano-sleep: suspend 1 aborted: CPUs 0xfe did not stop taking interrupts within 100 ms
IOCPUSleepKernel exit (piano: aborted)
[System Event] … Report System Wake Event] Reason: piano.aborted Flags: 0x1 Device: IOPMrootDomain
```

两次一模一样：`machdep.piano_sleep` 都是 `suspends 1 (aborted 1) … last 0 ms by aborted, total 0 ms`，`woke after` 一次没有，`wakes: … timer 0`。板子每次都自己回来了：没有重启（`kern.boottime` 不变）、GPU/显示/触控照常、Data 完好。

## 二、失败点在 freeze，不在 park

0062 的两步握手（`patches/k27/0062-k27-piano-sleep-1-macOS-s-system-sleep-as-suspend-to.patch`）：

| 步 | 预算 | 判据 | 这次 |
| --- | --- | --- | --- |
| 1 park（845-863 行） | 1 s | 每个 CPU 在 `piano_park_here` 里置 `piano_parked` 位 | 过（报的不是 `did not park within 1 s`） |
| 2 freeze（866-879 行） | 100 ms | CPU0 置 `piano_park_frozen=1`，对每个 CPU 打一发 SIGPnop（`piano_park_signal`，676-684 行），等 `piano_frozen_ack` 集齐 | 没过，缺的正是 0xfe —— 七个 secondary 一个都没回 |

parked 的循环（571-620 行）把 `frozen_ack` 放在循环开头：CPU 只要再迭代一次就会置位。所以缺 ack 只有一个解释 —— **那些 CPU 从 `piano_idle_do` 里没回来**：它们自己那支虚拟定时器已被遮掉（`CNTV_CTL_EL0.IMASKED`），freeze 之后循环也只剩不重新开中断的那条分支，只能等一个外部唤醒事件。pre-freeze 那段（605-611 行）说明作者指望 IPI 把 parked 的 CPU 敲醒（`piano_park_windows` 就是数这个的），freeze 之后用的还是同一条 `cpu_signal(…, SIGPnop, …)`。实机看到的是：这条路在 Gunyah 下没把 parked 的 secondary 叫醒。要落地得拿到 per-CPU 证据，而 `piano_park_windows` / `piano_park_swallowed`（308 行）没有导出，`machdep.piano_sleep` 只有聚合计数 —— 这是下一步的前置。

## 三、附带三条，不改驱动也能定

1. **`pmset sleepnow` 这条日用路径根本没进内核。** 21:34 那发 `sleepnow`（COM6 root shell 发的）在 `pmset -g log` 里没有条目、`suspends` 不动、控制台无 `IOCPUSleepKernel enter`；同一开机里只有 `piano-sleep-test` 的调用者留下 `Entering Sleep state due to 'Software Sleep pid=-1'`。当时 `pmset -g assertions` 是 `PreventSystemSleep 0`（只有 `PreventUserIdleSystemSleep 1`、`UserIsActive 1`），所以不是断言拦的。
2. **abort 之后 Wi-Fi 回不来。** radio 被 `stage 718 … stopped on request` 停掉后没有 restart，两轮都是 ssh 彻底失联（Wi-Fi 邻居 `Unreachable`；`192.168.88.2` 在 macOS 侧不听 2222 —— 那是维护环境的地址），手动 `launchctl kickstart -k system/com.unixnu.piano-wifi-join` 也不重连（同一个开机的收据还是旧的，见 `docs/drivers/wifi-toggle-rejoin.md` 的 join-helper 一节）。重启才恢复。也就是说 S1 现在的失败模式对无人值守有代价：一次 abort 换一次网络。
3. **abort 之后同一开机不再试。** `test sleep 2 of 3 in 180 s` 打出来了，但 180 s 后没有任何请求，`suspends` 停在 1 —— 测试调用者的节拍挂在真 wake 事件上，aborted 的退出没算。

## 四、救回板子的是哪两条通道

COM6 的 root shell（`piano-usb-shell=1`，`tooling/native/piano-shell.ps1 -Port COM6`）在网络全丢时照样能跑 `pmset`、`sysctl`、`launchctl`；COM5 的 `reset` 是无按键重启的唯一手段。两条都在装机 entry 里，这次第一次真正用上。另记一个坑：`capture-com.ps1` 会把所有 COM 端口占住，`piano-shell.ps1` 就报 `Access to the port 'COM6' is denied`；要同时用就带 `-ExcludePorts COM6,COM7`（45 行真的跳过 open）。

## 五、没做的，别当已完成

S1 没通过，S2/S3、长待机（M）、GPU 侧（G1-G3）、`pmset` 日用路径、S4 的实体唤醒源全部未跑；v2 §12 的“睡眠”这一行仍是未测，只是现在有了明确失败点。诊断集已写回装机集 `ul47-backlight.img`（`42f09c84…`，`logs/ul59back-flash.log`），`boot_a` 自始至终没动。

## 复现

```
ssh mac-lan 'cd ~/Codex/upstream-tip && PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json \
  python3 tooling/k273/build-k273-esp.py --base out/persistent/ul47-backlight.json --entry macos \
  --root-part linux_rootfs --name ul59-sleep --expect-seed b2583ea517732505 \
  --expect-store-lba 117735999 --expect-store-part linux_data \
  --arg piano-sleep=1 --arg piano-sleep-state=0 --arg piano-sleep-test=180 --arg piano-sleep-test-count=3 --arg piano-sleep-max=30'
tooling/native/esp-write-round.ps1 -ESP ul59-sleep.img -Expect e0c159d512a1849279d2f3d22bdd3c33f1cd504754dd2e80561fba6e6c40e5dc -Tag ul59
tooling/native/sleep-round.ps1 -Marker ul59-s1 -KernelWindow 900 -ExtraSleeps 2 -CapSeconds 1500
```
