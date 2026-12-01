# 2026-12-01 v2 §12 日用验收表逐条打分：机器能测的都测了，剩下的分“待机主”和“未测”两类

对 `retained/original-plan-and-research-20261117/outputs/native-macos-plan-hyperos-3.0.309.md` §12 那张表逐条对账，状态只有三种：**本机通过**（有命令、有读数、当场可复现）、**待机主**（要手指或耳朵，且机主白天不在平板跟前）、**未测**（写清楚解除条件）。今晚的板子：装机集 `ul47-backlight.img` `42f09c84…`，store seed `b2583ea5` generation 6，20:13:05 冷启动那一发。

| 项目 | 状态 | 证据与缺口 |
| --- | --- | --- |
| 启动/重启 | 本机通过 | 今天 5 次冷启动全部读回 marker 且 `kern.boottime` 变新：`ul54h-cold1/2/3`（`shutdown -r +1`、console `reset`、经 ABL）加 `ul58-cold1`（marker `cf25494d…`，boot 1796127185>1796127082）、`ul58-cold2`（marker `6e93ef48…`，boot 1796127928>1796127900，console 里 `piano-boot-guard: healthy after 180 s`、`NativeRamBlock: Data store state 2`）。写盘中 PMIC 硬复位另有一腿（`ul54h-hard1`）。**已知缺陷**：每次 `shutdown` 都留一份 `shutdown_stall_*.shutdownStall`，两份（02:43 与 04:12:35）解码同构——`Duration 1.00 s`、`Total CPU Time` 0.684/0.650 s，活着的只有 launchd/securityd/akd/audioaccessoryd/bluetoothd/kernel_task，launchd 占样的就是上报任务，`akd` CPU `<0.001 s`；重启本身成功。候选修法（akd 进 classa 停用名单）未做，那要单独一轮 stage。 |
| 桌面/GPU | 部分，缺口是节拍 | 桌面帧静止 45 s 仍 `source=flip` 6,915,139 B（`logs/ul56c-daily.log`），Finder pid 1209 在，图形路径是 NativeAdreno+Iris（`piano-gpu=2`，GPU 行 `lvl=2 mhz=222 cap_mhz=1050 skin_ok=1`）。**缺口**：合成端节拍 59.43-59.59 Hz、3,528-3,542/3,565-3,572 个间隔不在 vsync 网格，而面板两条 INTF 按 120.04 Hz 扫 —— 动画“有点卡”就是这个数；干净冷启动、开机后零干预也是 59.43 Hz（`logs/ul58-daily.log` 20:22:46），所以不是我们开机后动了什么。窗口拖动/缩放要指针，待机主。 |
| 触控/键盘 | 待机主 | 触摸轴向 `logs/touch-axis-latest.json` 停在 12-01 00:30 的 0 tap，`daily-checks` 只能报 `inconclusive`；中文输入、快捷键、键盘盖重连全部未测。机主不在平板前，这些没有可排窗口。 |
| 网络 | 本机通过 | 20:29 那发冷启动上：DHCP `yiaddr 192.168.31.98`、`lease_time 0xa8c0`=43200 s、router/DNS `192.168.31.1`；DNS 解析出 CDN 链；`captive.apple.com` 200/0.06 s，`apple.com` 200/254 KB/0.65 s，连打五次 0.12-0.73 s；持续传输从 Mac `:8000` 拉 64,108,864 B 用 30.11 s（2,228,840 B/s）。**缺口**：在系统菜单里操作 Wi-Fi（GUI，待机主）；2.2 MB/s 这个量级没追。 |
| 音频 | 连续播放本机通过，音量待机主 | 连续播放：`played=30.00 s of 30.00 s wall=30.27 s stalls=0 rate=0.99`（`-t 40`，见同日前一篇），喇叭 ledger `written=69`。音量“够了”是 ul30-audio9 那次机主当场说的，其后的装机集变更没再复确认 → 待机主。麦克风、耳机未测（`tooling/native/piano-mic-diag` 那条路没走过）。 |
| 存储 | 本机通过 | 用户路径写入并跨 5 次重启读回；`/System/Volumes/Data` 24 Gi 用 2.4 Gi 余 22 Gi；`machdep.piano_data_io` `state=2 generation=6 seed=b2583ea5 errors=0`，`store_rd=24391/3517295us store_wr=13994/1851978us store_max=9727us`。 |
| 电量/充电 | 读数与充电本机通过，对比未测 | `pmset -g batt` 94 % charging、2:05-2:10 充满、AC；`pmset -g therm` 无热/功耗告警；热量另看 GPU 行 `skin_dC=421 filt_dC=615 skin_ok=1`。**缺口**：与同条件 Android 的功耗参考比较未做。 |
| 睡眠 | 未测 | 无人值守下睡下去可能醒不来（要按键或 `pmset repeat wakeorpoweron` 的调度设计），所以没跑。解除条件：先定“定时唤醒 + 失联判据 + 硬复位兜底”的方案，再跑三次短睡眠和一次长待机。 |
| USB | 部分 | CDC 日志/恢复通道（COM5 内核 console、COM6 root shell）今晚全程在用；键盘鼠标 U 盘这类外设未测（要人插）。 |
| 应用 | Safari 本机通过，其余分档 | `open -a Safari <url>` 起得来：Safari pid 3700（RSS 179 MB）、`com.apple.WebKit.WebContent` 144 MB、Networking 66 MB、WebKit.GPU 681 MB，25 s 内到位 —— 冷启动与网页渲染成立。passd 已按 classa 策略停用，影响是 Wallet/支付不可用（`docs/userland.md`）。ARM64 原生；Rosetta、商店/登录、DRM 未测。 |
| 视频 | 本机通过（性能见桌面行） | 单帧硬解 `fourcc=BGRA bytes=8294400 sha256=afc32c16…`；连续 IP/IBP 30 s 实时无 stall；应用级就是上一行的 AVPlayer/WebKit 路径。性能与功耗那条即第 2 行的节拍缺口；`NativeAdreno: BO clear early (under the retire lock)` 播放期间仍出现，未追。 |
| 配对回滚 | 本机通过 | 装机集/ADT/store 配对读回 5 次，跨换 ESP 也读回；`boot_a`/`boot_b` 有 NAS 备份，slot re-arm 实机过（`ul54h` 19:17:05 那腿）。 |

## 还差什么才算完

机器侧能推的今晚都推到边界了：真正剩下的两类是（一）要手指或耳朵的四项，机主不在平板跟前就没有窗口；（二）睡眠与外设，需要先设计成“失败了也能自己回来”的跑法。第 2 行的 60/120 节拍是日用体验上最实在的缺口，但它卡在 `docs/drivers/presented-time.md` 的 HOLD 上，而且今晚已经把两条猜测（flip 模式强制停表、开机后被动过手脚）用实机数据排掉了 —— 下一步该先定实验设计，不是先改驱动。
