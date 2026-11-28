# 2026-11-29 凌晨：开机风暴不再随时间退去，而 ps/top/sample 这条路本身走不通

装机集不变：`boot_a` macOS `df6d5a18...` / Android `7c444a2d...`，ESP `out/persistent/esp-mac-trial.img`
`42eae0f9893f50ad5839e6cedc4fb58930cc617549240b05e69743acfb74e5e5`。这一篇是双向切换验收之后紧接着做的日用检查，
全程走 Wi-Fi 上的 root SSH（`192.168.31.98:2222`），没有碰 COM 口。

## 先记录一次成功的启动

23:48:06 从 ABL 刷 macOS `boot_a` 并重启，`kern.boottime` = Sat Nov 28 23:48:29，root shell boot+281 s，
`sw_vers` 27.3，`date` 报 `Sun Nov 29 00:11:11 CST 2026`（时钟和时区都对，ESP 的 rtc-offset 生效）。
`/Users/piano/Desktop/` 下五个历史标记 MD5 全部不变：`ul15-cold1/2/3`、`ul16-rt1-back`、`ul16-rt2-macos`，
新标记 `ul17-daily-1.txt` `46c407ed3e0bef9d32ffb7bf35df0432`。这是当前日常集上连续第三次 macOS 启动，
`machdep.piano_boot_guard` 是 `healthy; restart reason normal; health at 180 s: exec of launchd at 2 s; 54/85 pings`
（launchd 2 s，比历史记录里 31 s 快得多）。

## 一、昨天定案的开机风暴解释，这一次对不上

| 读数 | 值 |
| --- | --- |
| boot+23 min | `load averages: 663.29 622.66 466.27` |
| boot+25 min | `load averages: 675.94 639.83 492.81` |

`results-2026-11-28-powerlog-holds-the-machine.md` 把 660-800 这段记在 `PerfPowerServices` 头上，
`results-2026-11-28-the-boot-storm-is-not-perfpowerservices.md` 把 boot+0..300 s 那段记在 `watchdogd` 崩溃循环加
`ReportCrash` 代办上。这次两个都不成立：

- powerlog 策略在本次启动确实生效：`/private/var/db/piano-userland/powerlog-policy/status` 写在 23:51（本次启动），
  `launchctl print system/com.apple.PerfPowerServices` 回 `Could not find service ... in domain for system`。
- `watchdogd` 本次启动没有再崩：`/Library/Logs/DiagnosticReports` 一共 209 个文件，最新一份是
  `watchdogd-2026-11-25-135848.ips`，11-28/11-29 一份都没有。

而且 load 不是 boot+300 s 的那种尖峰——它在 boot+25 min 还在涨。日志侧也没有东西在刷：`wifi.log` 557,657、
`install.log` 755,834、`piano-still-wallpaper.log` 9,812、`kernel-shutdown.log` 125，20 s 前后一字节没变。
所以这台机器现在是"六百多个可运行线程、不写任何日志、不产生崩溃报告"的状态。

## 二、真正的墙：观察工具本身在这台机器上跑不完

同一台、同一次启动、同一个 shell，快慢差成这样：

| 命令 | 结果 |
| --- | --- |
| `echo` / `date` / `uptime` / `stat` / `ls -lt` | 4-5 s 内返回（含建连） |
| `pgrep WindowServer` | 4.2 s，答 `172` |
| `launchctl print system/...` | 5 s 内返回 |
| `sysctl -n machdep.piano_*`（点名读） | 5 s 内返回 |
| `sysctl machdep`（整棵子树） | 数分钟才返回，23.5 万 token |
| `ps -Ac -o state=` | 5 min 没返回，手工中止 |
| `top -l 1 -n 0` | 2.5 min 没返回，手工中止 |
| `sample 172 3 -mayDie` | 2.5 min 没返回，手工中止 |

`pgrep` 用的是 `proc_listpids`，`ps` 还要对每个 pid 逐个取 BSD 信息和线程信息，`top`/`sample` 进一步要
task port 和线程采样。所以现在的证据形状是：**按 pid 列表能过，按 pid 深挖全过不了**。
这既解释了为什么 `Load Avg` 几百时 `ps` 普查只能读到 ~10 个 R（上一篇已经怀疑指标打折），
也意味着"下一轮拿 boot 窗口分段时间线"这条待办在现有工具下做不出来——想看清这 600 多个线程，
得先有一条不依赖 `proc_pidinfo`/task port 的采样路（内核侧计数，或者我们自己的 kext 记账）。

这一条要当作日用验收的正式阻塞项，而不是"已知现象"：桌面能进、SSH 能用、文件读回都对，
但一台连 `ps` 都跑不完的机器不算能用。

## 三、顺手记下的其它日用状态

- `machdep.piano_bootflag` = 0，`machdep.piano_sdam_survey` 里 `flag 0x49 = 00 (baseline)`：
  SDAM 启动标志还是出厂空值，也就是说 selector 那条设备内切换路现在只会走 fail-safe（去 macOS）。
- `machdep.piano_psci_halt: 1`，`machdep.piano_restart_started: 0`。
- `machdep.piano_data_io`：本次是 `mode=single-gate depth=1 ... write_back=0 cached=0 flushes=0`。
  日常 trial ESP 的启动行没有开并发和写回，和 `docs/BACKLOG-hardware.md` 里"已安装 v13.1y12q 开了并发"不是一套参数，
  换 ESP 时这个差别要单独确认，别当成回退。
- `machdep.piano_audio_spk_state`：`built without private pins`，扬声器这条路在当前构建里就没有。
- `machdep.piano_wifi_join: set (generation 1)`，Wi-Fi 关联是靠内核侧代填配置完成的。
- `piano-sshd.log` 一共 18 行，全是 `exec /usr/sbin/sshd -D -p 2222 ...`，没有异常行。
- `swap_wait` 的速率这次没量（要抓 60 s 控制台，会淹没会话，下次用 `-OutFile` 落文件再数）。
