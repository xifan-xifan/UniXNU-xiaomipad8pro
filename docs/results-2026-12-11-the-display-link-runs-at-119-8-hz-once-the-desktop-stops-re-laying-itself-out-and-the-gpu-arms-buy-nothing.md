# 2026-12-11 中午(11)：显示链路本身能跑到 119.8 Hz，早上那 26.9 Hz 是桌面在反复重排；GPU 调频三臂一个都没赢

## 一、结论先说

同一启动内的重复中位数测出来：

| 臂 | sysctl | display-link 中位数 | 玻璃上真实出现的帧 |
| --- | --- | --- | --- |
| 装机默认（早晨） | 原样 | 26.33 Hz | 24.75 Hz |
| GPU 围栏改事件 | `piano_gpu_fence_event=1` | 26.86 | 25.25 |
| GPU 频率下限抬高 | `piano_gpu_ac_floor=900` | 25.45 | 24.04 |
| 下限 900 再要 late boost | `+ native_gop_late_boost=1100` | 28.54 | 26.75 |
| CPU 皮肤包络关掉 | `piano_cpufreq_skin_policy=0` | 28.67 | 27.40 |
| 桌面清空图标后 | 原样 | **119.77** | 0.27 |
| 图标放回后（Finder 重启过） | 原样 | **119.63** | 0.30 |

GPU 那三臂都没赢过默认值（`logs/gpu-ab.log`），所以 `piano_gpu_ac_floor` / `native_gop_late_boost` / `piano_gpu_fence_event` 维持原状。
CPU 那条也只是 9%：同一虚拟皮肤 46.6-48.0 C 下 c0 从包络最低档 384 MHz 抬到 960 MHz，中位数只从 26.33 走到 28.67
（`logs/thermal-ab.log`、`logs/thermal-ceiling.log`），皮肤安全包络按原样保留。
真正的差别出在桌面自己：清空图标或者重启 Finder 之后，display-link 直接跑到面板速率 119.6-119.8 Hz。也就是说早上的 26.9 Hz
不是驱动把节拍钳住了，而是**桌面一直在重合成**，探针读到的就是真实的出帧率。面板自己一直是 121 Hz：
`machdep.piano_dpu_snapshot` 的 intf 计数 1621 s 走 196796 帧（period 0x144d80 = htotal 576 x vtotal 2310），而同一时刻
`shown` 只走 29 帧/秒。

## 二、一直在重排的是 Finder，栈抓到了实处

`/usr/bin/sample`（板上有；`spindump` 没有）抓 4 s，主线程 44/44 全在同一条栈（`logs/finder.sample.txt`）：

`CGSDatagramReadStream::dispatchMainQueueDatagrams` -> `dockClientNotificationProc` -> `-[NSView layoutSubtreeIfNeeded]`
-> `TGlobalNodes::CryptexApplicationsNode()` -> `TNode::GetNodeFromPath` -> `TFSInfo::FetchProperties`
-> `TCFURLInfo::TranslateCFError`，其中 44 个采样里有 23 个落在错误分支内部，具体在
`PaddedBacktrace` / `SplitFrame` / `std::regex_match` 上——每失败一次就用正则解析一遍调用栈。

`/usr/bin/fs_usage -w -f pathname -t 3 <pid>`（pid 是位置参数，不是 `-p`）抓到失败点是
`getattrlist [2] /System/Volumes/Data/System/Volumes`，约 62 次/秒，路径走
`Preboot/Cryptexes -> App -> System -> Applications`（`logs/finder-fsusage.txt`、`logs/finder-pathname.txt`）。
对照真机 mac-lan（macOS 27.2.1）：`/System/Volumes/Data/System/Volumes` 同样不存在，`/System/Cryptexes/App`
也是同一个 `../../System/Volumes/Preboot/Cryptexes/App` 软链——所以 ENOENT 本身是 macOS 的正常状态，
反常的是每条 Dock 消息都重走一遍并解析回溯。机主桌面上当时堆着 285 个验收标记文件，把每次重排放大了两百多倍。

重启 Finder 之后同样的 3 s 采样里那条失败只剩 1 次，display-link 回到 119.6 Hz；把 285 个图标原样放回并重启 Finder，
Finder 又吃了 20.5 s CPU / 20 s 墙钟（`logs/desktop-icons-ab2.log`），但这次链路仍读 119.63 Hz——
所以病态的是那个从 12-09 那次启动一直活着的 Finder 进程的状态，不是图标数量本身。
HANDOFF 已经在两次独立观察里记过"安静桌面 Finder 占 98.8% 核"，这条回路会自己长回来，根因仍未解决。

## 三、这轮改动

跨启动验收标记从 `/Users/piano/Desktop/` 换到 `/Users/piano/Piano-marks/`，10 个 round 脚本和 `hard-reset-writer.sh`
都改了，写标记前先 `mkdir -p`。理由写在上面：桌面上的图标数量直接决定 Finder 每次重排的代价，而验收读回靠的是 md5 和
`kern.boottime`，本来就不需要它们在图标视图里排着。板上已备份回 PC
（`logs/desktop-board-20261211/desktop-20261211.tar`，287 条），283 个 `.txt` 移到 `~/Piano-marks`（owner piano:staff），
桌面只剩 `.DS_Store` 和 `.localized`。

## 四、还欠的

1. 在健康状态下测真实工作负载的出帧率：B 站全屏播放和全屏切换动画的 `shown` 速率，这才是机主说的"卡"。
2. 桌面左侧那一列小组件仍然没有内容宿主（`pgrep -x WidgetRenderer` 为 0，`NotificationCenter` 1292 在跑），
   和 11-29 那次"小组件无限交叉淡化"是同一个子系统，也是机主报的"日历天气不显示""白色控件透明"的候选解释。
3. Finder 的重排回路为什么会自持：怀疑节点缓存的键里体积不稳定（我们有 `k27-volgrp-ids=0` 折叠文件 id 空间的前科），
   `fsgetpath` 在 3 s 里出现 28 次。
4. 触摸本轮一帧都没有（`frames=0`、`downs=0`、`irq_events=0`），要从启动日志重查；顺带纠正交接里的误读：
   `irq_storm=%u` 打印的是 `piano-touch-irq-storm` 这个开关（`PianoTouch.cpp:2109` 的 `gArgs.irqStorm`），不是故障位。

## 五、健康桌面上跑 `fullscreen-leg`（`logs/fs1211a-fsleg.log`，12:01-12:03）

桌面清空、Finder 重启之后跑机主那条腿（`-Toggles 6 -PeriodMs 6000`）。这是机主报的现象本体，不是代理指标：

| 切换 | 时长 | 动画帧 |
| --- | --- | --- |
| 进全屏 | 1072 ms | 129 / 129 |
| 退全屏 | 1008 ms | 121 / 121 |
| 进全屏 | 1321 ms | 159 / 158 |
| 退全屏 | 940 ms | 113 / 113 |
| 进全屏 | 1012 ms | 121 / 121 |
| 退全屏 | 873 ms | 105 / 105 |

六次切换每次都是 873-1321 ms、105-159 帧，也就是动画期间约 120 帧/秒且不掉帧；切换之间的 `dl=` 读 120，动画途中最低 86。
声音这一腿 `sound: PASS (1 start and 1 stop, in that order)`，六次切换后没有哑掉——机主 12-04 报的"切几次之后没声音"
在健康桌面上不复现。

同一条腿里三根坏仪器，本轮修了两根：

* `proof of life` 假阴性：拉起用的 `nohup ... &` 并没有真正脱离 ssh，`starting:` 那次调用一直阻塞到整轮跑完，
  于是探测循环只在结束后执行，而它只看 `tail -3`，`fs: start` 早就滚出窗口了。改成把任务交给 launchd
  （`launchctl asuser 501 launchctl submit -l piano.fsl.<tag>`，脚本走 `sh -s` 的标准输入，绕开引号），
  判活改成 `grep -c 'fs: start'` 全文；清理时一并 `launchctl remove`。这条不修的话每次腿都在盲测。
* `audio feed: FAIL (the driver fed 0 periods with sound)` 与 `sound: PASS` 自相矛盾：`AudioFeed` 读的是
  `ioreg` 里 `piano-audio-live` 的"N periods, M with sound"，而功放上限之后走的是 passthrough 图，
  这条计数不涨（见归档记录）。先记下为仪器不覆盖 passthrough，不据此判音频坏。
* `holders at the start: sysctl: unknown oid 'machdep.piano_gpu_opens'`——这个 oid 在当前构建上不存在，腿里的 holder 采样是空的。
