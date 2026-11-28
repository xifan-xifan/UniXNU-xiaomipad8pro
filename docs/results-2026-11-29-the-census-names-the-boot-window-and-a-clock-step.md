# 2026-11-29 凌晨：窗口普查抓到了风暴里在跑的东西，还抓到一次 3 天 11 小时的时钟前跳

装机集没动（`boot_a` macOS `df6d5a18...`、Android `7c444a2d...`、ESP `esp-mac-trial` `42eae0f9...`）。
这次只多装了一个开机普查单元：`/Library/LaunchDaemons/com.unixnu.piano-storm-census.plist`
（`RunAtLoad` + `LaunchOnlyOnce`），脚本在 `/usr/local/libexec/piano-storm-census`，
只读、只在 `/var/tmp` 下写，跑 90 轮、每轮名义 15 秒。下面全部来自 boot C（`kern.boottime` = 11-29 01:36:29）。

## 一、峰值还是没被采到，但原因清楚了：普查自己要到 boot+207 秒才被拉起来

`RunAtLoad` 的作业排在 01:39:56 才开始，也就是开机后 207 秒，launchd 才轮到我们；
它打出的第一条记录（01:40:02）已经是 `load= 522.54 202.71 81.47`、`CPU usage: 47.0% user, 52.99% sys, 0.0% idle`。
风暴的最高点在我们能看见之前就过去了。第二件事也一样拖累采样：风暴里一轮要花 25～45 秒（`top -l 2 -s 3` 加两次
`timeout` 包住的 `ps`），第一条到第二条之间隔了 230 秒。名义上的 15 秒周期在最需要密的时候反而最稀。

衰减本身是干净的，11 分钟走完全程：

| 本机时刻 | 距开机 | load1 | `top` idle | 进程态直方图（R=可运行） |
| --- | --- | --- | --- | --- |
| 01:40:02 | 213 s | 522.54 | 0.0 % | `169 R 248 S 1 U` |
| 01:43:52 | 443 s | 406.56 | 0.0 % | `17 R 442 S 4 U` |
| 01:44:28 | 479 s | 232.43 | 59.75 % | `15 R 450 S 4 U` |
| 01:44:54 | 505 s | 153.36 | 79.60 % | `1 R 466 S 4 U` |
| 01:46:06 | 577 s | 48.07 | 79.37 % | `5 R 467 S 4 U` |
| 01:48:03 | 694 s | 7.44 | 81.63 % | `2 R 468 S 4 U` |
| 01:50:24 | 835 s | 1.38 | 69.57 % | `2 R 467 S 4 U` |

真正不饱和是从 01:44:28 开始的（boot+479 s）；后面 `load1` 那串数字只是 1 分钟均值的尾巴，不代表机器还在忙。

## 二、`load 522` 在任何一次线程普查里都还原不出来

峰值那条重档（`/var/tmp/piano-storm-census/heavy/e301465-load522.txt`，108 KB，`ps -Ace -M`，`timeout 120` 内跑完）离线数下来：
420 个进程、1158 个线程，进程态 `S 386 / R 33 / U 1`，线程态 `S 1078 / R 77 / U 3`。
同一轮里 `ps -Arc` 的进程态直方图给的是 `169 R`，两条快照隔了几秒却差五倍——风暴里本来就是瞬时读数，
但两把尺子都指向同一个量级：**几十**，不是 522。

所以本机的 `load average` 在开机头几分钟不是"当前有多少东西可运行"的读数，它被一个我们采不到的瞬时尖峰喂出来了。
这条要写进结论的口径里：以后引用开机负载只引用同一份记录里的 `top` idle 和 R 计数，不引用 `load1`。

## 三、在跑的东西有名字，两拨：配件固件升级服务，和第一启动的资产/AI 常客

重档里 `%CPU` 最高的一串（同一分钟内五个 Apple 配件升级服务全在场）：

| 进程 | %CPU |
| --- | --- |
| `UARPUpdaterServiceHID` | 16.1 |
| `UARPUpdaterServiceUSBPD` | 15.3 |
| `UARPUpdaterServiceLegacyAudio` | 11.7 |
| `UARPUpdaterServiceDisplay` | 5.5 |
| `UARPUpdaterServiceAFU` | 4.4 |
| `siriknowledged` | 2.2 |

可运行名单（线程数按属主）：`accessoryupdaterd` 4、`UARPUpdaterServiceUSBPD` 4、`routined` 4、`suggestd` 3、
`contactsd` 3、`siriactionsd` 3、`UARPUpdaterServiceLegacyAudio` 2、`dasd` 2、`cfprefsd` 2、`communicationtrustd` 2、
`assistantd` 2、`siriknowledged` 2、`VTDecoderXPCService` 2。
另外几轮的可运行/最忙里反复出现 `softwareupdated`、`mobileassetd`、`com.apple.Mobile`、`WallpaperAerials`、
`siriinferenced`、`modelmanagerd`、`cloudd`、`mdmclient`、`SetStoreUpdateService`、`trustd`、`systemstats`。
这台机器上没有能升级的 USB 配件，这五个 `UARPUpdaterService*` 是在空转。

还有一只挂住的：`/usr/sbin/system_profiler -xml -micro`（pid 1536）由 `SubmitDiagInfo`（pid 1389）在 01:44 左右拉起，
到 01:51 还在（etime 09:50），并且反复出现在可运行名单里。诊断上报在没有完整 Apple 服务的机器上会这样挂着，
它也是 `mdmclient`/`softwareupdated` 那一拨的同类。

## 四、时钟在 boot+200 秒前后整体前跳了 3 天 11 小时 43 分

普查的 `t0=$(date +%s)` 在启动时读到 `1795586132` = **11-25 13:15:32**，而同一行里它自己打的
`kern.boottime` 是 `1795887389` = **11-29 01:36:29**（真实时间）。旁证很硬：`softwareupdated`（pid 111，开机即在）
的 etime 是 `3-11:58:43`。也就是说开机前两百来秒内核历元停在 11-25，之后某个时刻整个前跳 ≈ 3 天 11 小时 43 分，
而跳变前后的那几分钟正是我们唯一观测到 `0.0% idle` 的那一分钟；11-25 这个起点和 Wi-Fi 起来之前的默认历元同量级，
`01:39:56` 这个跳变时刻又和 wireless 起来的时间同量级。

这给出一条能判定的实验，比继续猜大户便宜：**在 launchd 之前把时钟摆正**（RTC 那条 0078 补丁正在待办里），
再用同一个普查跑一遍，看 `0.0% idle` 的那一分钟、五个 `UARPUpdaterService*`、以及 `load1` 的尖峰是不是一起消失。
在跳变之前算好的所有定时器会在跳变之后同时到期，这类机器上最容易出现的正是这种几分钟的集体重算。
现在还不能把它写成结论，只能说时间对得上、方向对得上。

普查脚本这一版因此加了重锚：相邻两轮之间如果 `date` 跳变超过 `PIANO_CENSUS_CLOCK_STEP`（默认 900 秒），
就打一条 `### clock-step prev=... now=... delta=...s re-anchored t0=...` 并把 `t0` 挪到新值，
否则跳变之后所有 `e=` 都会带上那 30 万秒（这份记录里的 `e=301465s` 就是这么来的，读数本身没错，只是标尺错位）。

## 五、下一步跟这块有关的三件事

1. 让采样早于风暴：ESP 上加 `piano-usb-shell=1`（本来就在写计划里），从 boot+30 秒就能取数，别等 launchd 排到我们。
2. 把时钟摆正再跑一次同样的普查（0078）。这是唯一能判定第四节那条因果的做法。
3. 如果 1、2 之后仍有饱和窗口，再按名字停东西：先停五个 `UARPUpdaterService*` 和 `SubmitDiagInfo`，
   一次只停一组，每停一组跑一次冷启动，按之前的规矩记结果。
