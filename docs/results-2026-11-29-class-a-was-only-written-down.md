# 2026-11-29 早上六点前：class A 一直只是写在纸上，这一次有人来执行了；顺带把饱和开机的观测通道摸清楚

开机 05:51（`boot_a` `624535ff` + ESP ul19，装机集没动）到 boot+35 min 仍然 `vm.loadavg` 770 / 740 / 620、
`CPU usage: ... 0.0% idle`，`ps`、`top`、`launchctl` 一个都跑不完，设备到主机的 NCM 发不出去（SSH 连不上），
连 `piano-usb-shell` 的用户管道都在 06:20 之后不再执行命令（COM6 只对探测字符有反应，任何命令都不返回）。
这一发没有退去，和 01:36 那一发（522 在十分钟内干净地退到 2.58，见
`results-2026-11-29-the-load-decays-after-all-and-a-sampler-replaces-the-spot-checks.md`）不是同一个结局。

## 一、风暴里在反复死掉的是 class A，而 class A 从来没人装

`tooling/native/piano-policy-agent/piano-policy-agent.sh` 的 `NEVER` 串（class A，`docs/policy.md` 4.1）写着九个
"永远关"的 label，策略代理自己说 "class A ... never touched here, also not as a test entry"，理由是它们该由安装
持久关掉。**而安装里没有这一步**：`configs/userland.toml` 的 `slim` 状态目录是空的，九个里只有
`com.apple.PerfPowerServices`（`piano-powerlog-policy`）和 `com.apple.watchdogd`（`piano-watchdog-policy`）
各自有脚本，另外七个只有名字。`/Library/Logs/DiagnosticReports` 在这一发和它前面几发的累计：

| 名字 | .ips 份数 | 死法 |
| --- | --- | --- |
| `Analytics` | 93 | core_analytics |
| `AppSSODaemon` | 44 | `EXC_CRASH/SIGABRT`，自己 abort 自己 |
| `watchdogd` | 36 | 已经有策略关掉，仍是历史累计 |
| `cryptexd` | 35 | `EXC_CRASH/SIGABRT`，`termination` = `LIBSYSTEM` code 2，起来到死 0.5 s |

`cryptexd-2026-11-29-055704.ips` 就是这一发的：`procLaunch` 05:57:01.7849、`procExitAbsTime` 差 0.496 s、`uptime` 350。
每一次崩溃都带走一次 spawn、一次 ReportCrash 和一次 core-dump 拒绝，launchd 按 throttle 再拉一次。普查里那
"29 个 xpcproxy 同时在可运行名单"和 06:11 时 pid 已经到 2033（内核日志里 `xpcproxy[2033]`、`xprotectd[2034]`、
`fskitd[2035]` 一秒一个），就是这个循环在生进程，不是首次开机的资产活。`docs/boot-time.md` 3.4 早就记着
`xprotectd` 每次 on-demand 都 exit 1、也属于 class A。

**加的东西**：`tooling/userland/piano-classa-policy.sh`（+ `com.unixnu.piano-classa-policy.plist`、
`configs/userland.toml` 的 `piano-default` 单元、`tooling/userland/test-classa-policy.py`）。它一次 `print-disabled system`
取全部 label 的答案、逐个按 label 整词比对，把 override 原样记进
`private/var/db/piano-userland/classa-policy/original`（label、原状态一行一条），再 disable + bootout；
`--check` 要求九个都 disabled 且都不 loaded，`--remove` 按记录把九个一个个放回去，回去的状态不对就保留收据退出。
`piano-powerlog-policy` / `piano-watchdog-policy` 留着不删：它们各自管自己那一条，这条把它们也覆盖掉，幂等。
主机测试 `python3 tooling/userland/test-classa-policy.py` 在 mac 上跑过（stub `launchctl`，假根，不碰平板也不碰 Apple 文件）：
预置两个已 disabled、一个显式 enabled、三个 loaded，`--apply` 报 `newly-disabled=7` 且九个全进 override、
loaded 清空，`--check` 过，再 `--apply` 报 `newly-disabled=0`，`--remove` 之后只剩预置那两个还是 disabled，
`PIANO_CLASSA_LABELS` 换成两条时报 `newly-disabled=2`，收据被写坏时 `--remove` 退出 1 且收据还在。

**built, to be run:** 没上平板。这一发平板已经不接受任何命令，装不进去。

## 二、观测通道：网络会整条冻住，串口才是活的

`PianoDwc3: net: ... to the Mac 1118 frames 321292 bytes (993 NTBs), from the Mac 1603 frames ...; drops: ... receive 225 (queue)`
——`TX stalls 0`，但 SSH 会话建不起来，`ping` 通。所以饱和开机的控制面要走 COM：

- **COM5 = PianoDwc3 内核监视口**（`piano-usb=2`）。命令只有 `help` / `log` / `live on|off` / `echo on|off` /
  `usb [cold]` / `spmi` / `ioreg [depth]`，没有线程转储。`live off` 能把周期性日志压掉，否则命令的回显被淹没
  （`tooling/native/piano-console.ps1` 会先把探测行的回显当成端口身份，所以它认 COM5 为用户管道是假的）。
- **COM6 = `piano-usb-shell` 的用户管道**（`tooling/native/piano-shell.ps1 -Port COM6`）。boot+35 min 之前能用：
  `date`、`sysctl -n vm.loadavg` 都拿到过；之后就只回探测、不执行命令。饱和到一定程度它也会停。

MacBook 上的 `com.piano.load-sampler` 这一发从 05:55 起就不写行了，但 `launchctl print` 说它 `state = running`：
`sampler.sh` 里那次 ssh 没有 `ConnectTimeout` / `ServerAliveInterval`，被冻住的 NCM 挂住了整轮。要修（下条）。

## 三、显示侧这一发的两个数

`NativeGopDisplay: 10962 swaps submitted, 10956 shown, 0 dropped, 0 ticks stalled`、每 10 s 492 个 VBL tick、
`0 copy wakeups over 20 ms`、`0 VBL ticks over 20 ms late`，所以面板和 VBL 没问题；
但 `59 copies mean 41609 us ... max 47552 us`、`swaps completed ... mean 63585 us max 72489 us`，
一次交换 40-72 ms，加上 `swap_wait(11804, 0x80000001, 0) = 0xe00002d5 (521000 failures)`（按 `at-us` 折算约 295 次/秒）。
"进桌面很卡"这句话在数字上是这两条，不是 GPU 上限：`lvl` 在 2/4/8 之间动，`mhz` 222/389/660，`cap=13`（1050 MHz）、
`why=demand`、`gpu-peak=645`，`skin=441`、`skin-ok=1`。

## 四、下一步

1. 平板恢复以后第一件事：装 `piano-classa-policy` 到 `/usr/local/libexec` + `/Library/LaunchDaemons`，跑 `--apply`，
   然后重启，用 census + 采样器对同一条曲线；判据是峰内 `xpcproxy` 的可运行个数和 pid 增长速率，不是 `load1`。
2. 采样器加 `ConnectTimeout=5 -o ServerAliveInterval=5 -o ServerAliveCountMax=2`，连不上就记 `down`，别把自己挂住。
3. `piano-usb-shell` 的用户管道在饱和时会停：要么给它自己的读循环留出不用 fork 的路径，要么接受"饱和时只有内核监视口"。
4. 历元这条路还是没走 RTC：这一发 `kern.boottime` 到 boot+5 min 还是伪造基 `1795585949`（`droidvm-utc=1795478400` 那条），
   几分钟后才跳到真值。`0078`（`piano-rtc=1` 时先问 RTC，拿到 [2026,2100) 就用）还没写；
   `results-2026-11-28-rtc-never-consulted-and-the-ncm-tx-stall.md` 记着它只需要重编内核 + 重出 KC + 重出 ESP，不动 `boot_a`。
