# 2026-11-29 早上七点：class A 装完之后风暴退得下去了，切换那一轮照样过；峰还在，尾巴没了

装机集没动：`boot_a` `624535ff…`（selector 合图）、ESP ul19 `5cde1759…`。这台上的改动只有 Data 里两个文件加
launchd 的持久 override 表（`tooling/userland/piano-classa-policy.sh`，见
`results-2026-11-29-class-a-was-only-written-down.md`）。

## 一、退得下去了：同一台、同一套、只差这九个 label 关掉

采样器（`tooling/native/piano-load-sampler/`，Mac 侧 launchd，45 s 一行）原始行，`load1`：

| boot+ | 05:51 那一发（class A 没装） | 06:49 这一发（class A 已装） |
| --- | --- | --- |
| 4.6 min | 还在往上（537 是 boot+5 min 的数） | 483 |
| 5.4 min | 690 | 282 |
| 6.1 min | 770 一带 | 141 |
| 6.9 min | 806 | 67 |
| 7.7 min | 838 | 32 |
| 8.4 min | 854 | 16 |
| 9.2 min | 846 | 8.2 |
| 9.9 min | 856 | 4.0 |
| 10.7 min | 860 | 2.1 |
| 11.4 min | （22:47Z 现场写 class A 之后才掉：823 → 427 → 210） | 1.3 |

`top -l 2` 第二次采样 boot+10 min：**66.87 % idle**、`ps -Ac` 0 s 出（506 个进程）、`top` 1 s 出。
对比 05:51 那一发到 boot+55 min 还是 `0.0 % idle`、`ps` / `top` / `launchctl` 一个都跑不完（上一条文档）。
崩溃侧也对得上：这一发 `cryptexd`、`AppSSODaemon`、`xprotectd`、`watchdogd` 一份新 `.ips` 都没有，
上一发 `cryptexd` 每 0.5 s 死一次、累计 35 份。

**峰没被这个改动削掉**：boot+4.6 min 还是 483。上一次普查点名的还有五个 `UARPUpdaterService*`、`SubmitDiagInfo`、
`SetStoreUpdateService`、`mobileassetd` / `softwareupdated` / siri 那一拨，它们不在 class A 里，
label 也还没核实，所以这一轮没动。峰要往下走是下一步的事，先别把它记成已经解决。

## 二、正常重启第一次通过，Data 跨重启读回通过

- `kern.boottime` 1795902663（05:51:03）→ 1795906164（06:49:24），没人按键，自己回到 macOS；sshd 在 boot+257 s 应答。
- `/Users/piano/Desktop/reboot-a.txt` = `20261128-224806`，md5 `8598e8b1493aa04dbf3009e4d277f92f`，重启前后一致。
- 代价记一条：`shutdown_stall_2026-11-29-064848_…shutdownStall` 又出来一份，从发起到真重启约 40 s，
  自己走完了，不用按键。这类 stall 还是每发都在（累计 20 多份），只是不致命。

## 三、切换第三轮：macOS → Android → macOS，两个标记都原样活着

这一轮是在 class A 生效之后重跑的，目的是确认改动没碰坏切换。

| 时刻 | 读数 |
| --- | --- |
| 07:00:51（macOS） | 写 `/Users/piano/Desktop/round3-macos.txt` = `20261128-230051`，md5 `578aeb1f5cf2d53c42787bdf8137e678` |
| 07:00:51 | `sysctl -w machdep.piano_bootflag=1` → `machdep.piano_bootflag: 0 -> 161`（`0xA1`，我们的请求码） |
| 07:01 前后 | `shutdown -r now` → 选择器读 SDAM `0x49` → 进 Android |
| 07:02 前 | adb 在 try 3 见到设备，`ro.build.version.incremental` = **OS3.0.309.0.WPYCNXM**，`ro.build.version.release` = 16 |
| 07:02:05 | `adb reboot bootloader` → 11 s 后 ABL fastboot 在（`getvar slot-suffix` ABL 不认，正常） |
| 07:02:16 | `fastboot reboot` → 选择器 flag 为 0，回 macOS |
| 07:0x | `machdep.piano_bootflag` 读回 `0`；`round3-macos.txt` md5 与写入时一致；`reboot-a.txt` md5 仍一致；`piano-classa-policy --check` = PASS |

也就是说 Data 连着活了"正常重启 + 一轮双向切换"两次以上，`F:` 那份出厂副本之外没有新的写入需求。
历元还是老样子：这一发起来自 `kern.boottime` 又是伪造基 `1795585949`（Wed Nov 25 13:52:29），
几分钟后 NTP 才把它跳正——`0078` 那条（`piano-rtc=1` 时先问 PMIC RTC）还是没做。

## 四、还没结的

1. **连续播放下的显示实测**。这台现在安静下来以后 `NativeGopDisplay` 的十分钟期报告根本不打印（屏上没东西动，
   VBL tick 停了），所以"卡不卡"这句话还没有一个干净的数：饱和那一发的 `59 copies mean 41609 us max 47552 us`、
   `swaps completed ... mean 63585 us`、`at most 7 frames in a second` 是在 0 % idle 时测的，不能当基线。
   需要一个自己动的画面（`WallpaperAerials` 那条解码路，或者一个本地 WebGL/canvas 动画）再取一次同样的报告。
   `swap_wait(...) = 0xe00002d5` 那个累计数顺带记清楚：它是 CoreAnimation 拿还没完成的 swapID 来非阻塞地问
   （`options 0x80000001`、`timeout 0`），`swap_wait` 按约定回"没好"，约 295 次/秒；
   `package/NativeGopDisplay/NativeGopDisplay.cpp:1557` 只把 `options & 0x7fffffff == 0` 那种良性 Busy 收成成功，
   所以这不是驱动出错，是计数器的名字太凶。
2. 把峰从 483 往下压：先核实那五个 `UARPUpdaterService*` 和 `SubmitDiagInfo`、`SetStoreUpdateService` 的 label，
   按 class A 那套（记原状态、可 `--remove`）再来一条策略，一次一组，每组一发开机。
3. 冷启动三次和硬复位恢复要按键，攒一次给机主；正常重启还差一发。
4. `swap_wait` 速率、扬声器、`0078` 这几条从昨天挂到现在。
