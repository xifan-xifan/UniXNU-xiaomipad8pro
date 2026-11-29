# 2026-11-29 ul23-pon：三次冷启动、装机集上的第二轮切换、亮度阶梯和连续运动都过了

## 装机集没动

仍是 `ul23-pon.img` `affd1dabbdd6813aeb6d7470851529abbdea82d5d23777296ef2c5a08f40f1ea`（ul20-flip 全部参数 + `piano-power-ps=1` + `piano-pon-history=1`）
加 `boot_a` 选择器 `624535ff`，`installed.json` 记 10:34:37。本轮只按切换流程换 `boot_a` 的内容，ESP、userdata、super、metadata 一个字没写。

## 三次冷启动（PMIC 自己记的那份算证据）

三轮都走 `tooling/native/cold-boot-round.ps1 -Mode shutdown`（板上 `/sbin/shutdown -r +1`，之后 ABL 数完 3 秒自己起 macOS，全程零按键）：

| 轮 | 重启前写的标记 | 读回 | 启动守卫 |
|---|---|---|---|
| `ul23-cold1` | `0339ee1b4b149f0351a83138cd41d707` | 一致 | `armed` → `exec of launchd at 2 s` → `healthy after 180 s, restart reason normal` |
| `ul23-cold2` | `3bf86bbed8cc0e103d457aeefdeeca8c` | 一致 | 同上 |
| `ul23-cold3` | `cf3bb7eb432e4fa437b35bc2e45aa7b0` | 一致 | 同上 |

第 3 轮读回时桌上 27 个标记 md5 全数一致（`logs\ul23-cold.log` 11:25:07），Data 侧每次都是
`Data store state 2 (resumed) ... first LBA 117735999, 6291456 pages, seed b2583ea5`，也就是同一个存储被接着用，没换 seed、没重建。

为什么这算"冷"而不算热复位：`piano-pon-history=1` 的每轮快照里都有 PMK8550 自己记下的这一段（`logs\usb-console\ul23-cold1-com.log`）：

    RESET  reset-trigger=PS_HOLD sid=0 pid=08 irq=4
    RESET  reset-type=HARD
    OFF    trim bytes=120
    OFF    PMIC-check sid-mask=03eb
    OFF    pon-trigger=USB_CHARGER sid=7 pid=1c irq=2
    OFF    pon-trigger=HARD_RESET sid=0 pid=08 irq=5
    PON    PON-sequence-start
    PON    PMIC-check sid-mask=03eb
    PON    waiting-PS_HOLD
    PON    warm-count=0
    ON     PON-success

`warm-count=0` 加上这段 OFF→PON 完整序列，说明 PS_HOLD 真的放掉、PMIC 走完一遍完整下电再上电。顺带一个有用的观察：OFF 段里挂着的 PON 触发包含 `USB_CHARGER`，
所以真整机下电之后插上充电也能自己起来 —— 这条本轮没做（不打算在没有把握的情况下整机下电），只是历史记录里读到的，别当已验证。

坑一条：冷启动头几分钟板上的时钟还没同步（`piano-rtc-offset` 的原始值先上），所以 `ul23-cold3.txt` 的 mtime 显示 `Nov 25 13:56:01`，
几分钟后才被纠正到真实时间。别拿这个窗口里的 mtime 当绝对时间用，判据用 `kern.boottime` 和宿主机时间。

## 装机集上的第二轮双向切换

- 第 1 轮 10:58–11:05：macOS → HyperOS（`OS3.0.309.0.WPYCNXM`、`25091RP04C`、`slot _a`、`sys.boot_completed=1`）→ macOS。
  Android 侧写 `ul23-sw1-android` `231bee9e9ecf6d26d83a52936584b28c`；回 macOS 后 `ul23-pre` `ee3e5de0`、`ul22-sw2` `786e8d90`、`round3-macos` `578aeb1f` 读回一致，
  另写 `ul23-sw1-macos` `d1022371`。两张图写前都按 pin 校验过 SHA-256（Android `7c444a2d...`、macOS `df6d5a18...`）。
- 第 2 轮 11:30–11:37：同一条路（`reset fastboot` → 闪 `boot_a` → `fastboot reboot`，Android 侧 `adb reboot bootloader`）。
  `ul23-sw1-android` 读回一致，写 `ul23-sw2-android` `7247b965cf12d5c37093728b44b1fe59`；回 macOS 后 `ul23-cold3`、`ul23-sw1-macos`、`round3-macos` 三个一致，写 `ul23-sw2-macos` `9f75fd83`。

A/B 元数据这几个时刻的实测（每次进 fastboot 都读三个 getvar）：

| 时刻 | 之前刚发生了什么 | successful:a | retry-count:a |
|---|---|---|---|
| 10:57:34 | 上一轮 macOS 用过 | yes | 2 |
| 11:00:51 | 闪 Android + Android 正常启动完 | yes | 6 |
| 11:30:51 | 闪 macOS + 连续冷启动三轮 | no | 3 |
| 11:32:00 | 闪 Android + Android 正常启动完 | yes | 6 |

读法：`fastboot flash` 把 retry 复位成 6；Android 正常启动会把 successful 标成 yes；macOS 这条路上没有任何东西去标 successful，
所以 macOS 每启一次 retry 掉一（6→3 正好是三轮冷启动），successful 停在 no。retry 掉到 0 之后 ABL 怎么处置**没实测**，
这条按日用风险记在下面"还欠"，别当成"改 GPT"的证据。

## 亮度：一次按键一步，能上也能下

先说踩到的坑：`C 70` 连发 5 次只走一步 —— consumer usage 按住不释放时 PianoDwc3 只算一次按键。补一条 `C 0` 释放就每按一步。
板上 `piano-backlight-exponential=Yes`、`piano-backlight-floor=128`，实测一级 120/code（`logs\ul23-daily.log` 的 `BLADDER2`）：

    11:46:26 start     code=968 percent=47 writes=40
    11:46:33 darker1   code=848 percent=41 writes=44
    11:46:40 darker2   code=728 percent=36 writes=48
    11:46:47 darker3   code=608 percent=30 writes=52
    11:46:55 darker4   code=488 percent=24 writes=56
    11:47:02 brighter1 code=608 percent=30 writes=60
    11:47:23 brighter4 code=968 percent=47 writes=72

四档下、四档上，回到起始 code，每步伴随 4 次写（两个 IC 都写），`piano-backlight-lit` 全程 Yes。
`System Events key code 144/145` 那条还是不通，原因见 `docs/drivers/backlight.md:138-146`（合成事件不经 PianoDwc3，NativeGopDisplay 是 external 屏，CoreBrightness 管不到），
可用通路就是 HID consumer `0x6F`/`0x70`（`C 6f`/`C 70` 或 `piano-input.py key brightnessup|brightnessdown`）。
内核侧证据到这儿算齐；肉眼看到没看到变暗还得机主确认一次。

## 连续运动：面板在连续换帧

拖 Finder 窗口（`launchctl asuser 501 osascript` 每 0.12 秒改一次窗口位置，约 215 秒）时 `PianoDpu: flips` 每 60 秒报告一次（`logs\ul23-motion.log`）：

    idle    1 in the last 67 s   (3805 in all)
    motion  234 in the last 60 s (4042 in all)
    motion  280 in the last 60 s (4322 in all)
    motion  283 in the last 60 s (4605 in all)
    motion  174 in the last 61 s (4779 in all)
    idle    1 in the last 67 s

累计 3805→4779（974 次换帧），latch mean 4936→4757 us、max 13171 us，几种 refused 计数仍然全 0，停下后回到每 67 秒一次。
同一窗口里的 `swap_wait(3823, 0x80000001, 0) = 0xe00002d5 (20000 failures)` **不是故障**：
`package/NativeGopDisplay/NativeGopDisplay.cpp:1554-1567` 写明了这个调用是非阻塞地问"上一帧换完没有"，超时就是"还没换完"，
同一 60 秒里 DPU 还在换 280 帧。别把这个计数当错误率读，也别据此说显示卡住了。

## 工具修正

- `switch-round.ps1` 的 `Get-FileHash` 在这台机器上不解析，一条腿在 ABL 里停住过（板子安全，ABL 稳定等）；现在退回用进程内 SHA256（`de877538`）。
- ssh 的 `Permanently added ...` 走 stderr，被 `2>&1` 混进标记内容 —— `ul23-sw1-macos.txt` 里那段乱码就是这么来的（md5 `d1022371` 前后仍一致，标记本身有效，只是难看）。
  `wifi-verify.ps1` 和 `cold-boot-round.ps1` 都加了 `-o LogLevel=ERROR`。
- `cold-boot-round.ps1` 之前只在本地，这次才进仓库。


## 补：装机集上的硬复位也过了（12:07 追加）

同一块 `ul23-pon` ESP，不靠 `piano-reset-after`，直接在 COM5 的启动守卫控制口发 `reset` 强制一次硬复位（`cold-boot-round.ps1 -Mode console`）：

- 复位前 11:57:55 写 `ul23-hard1.txt` `d9e7373287aec52749ea8b8af1e1b2df`；11:57:56 发出 `reset`；11:58:21 板上已经在起 macOS（`kern.boottime` 11:58:21，掉线 25 秒）。
- 守卫：`armed` → `exec of launchd at 2 s` → `healthy after 180 s, restart reason normal`；Data 仍是 `state 2 (resumed)`，seed `b2583ea5`。
- 12:07:50 读回：`ul23-hard1` `d9e73732`、`ul23-cold3` `cf3bb7eb`、`ul23-sw2-macos` `9f75fd83` 全部一致。
- PMK8550 的这次记录（`logs\usb-console\ul23-hard1-com.log`）：`RESET reset-trigger=PS_HOLD` → `RESET reset-type=HARD` → OFF 段 → `PON PON-sequence-start` → `warm-count=0` → `PON-success`，
  和 ul21-reset 那次定时硬复位逐条同形，所以"装机集上硬复位能不能自己回 macOS、Data 还在不在"这一条不用再另做一块带 `piano-reset-after` 的 ESP。

## 那条 4K HEVC 的 decline 到底拦在哪一步（读代码读出来的）

控制台那句 `PianoVideoVT V9d: HEVC decline ... native-reserve 0 ... status -12910` 里的 `native-reserve 0` 和 `-12910` 都是
`package/PianoVideo/vt/PianoVideoVTHost.cpp:679-680` 那行日志里的字面量（`-12910` 就是该文件的 `kUnsupported`），不是运行时量出来的资源数，
所以顺着这两个词去找"内存不够"是找错方向。真正拦下 4K 的是格式准入：

    PianoVideoVTContract.h:281-282   r.decision = "hevc-native-envelope"; if (!codec::nativeAdmitted(parsed)) return false;
    PianoVideoCodec.h:10             kHevcMaxLevel=120, kHevcMaxWidth=1920, kHevcMaxHeight=1080, kHevcMaxCodedHeight=1088

HEVC 的原生准入写死在 1920x1080 / coded 高 1088 / level 120，4K 的 SPS 一进 `nativeAdmitted` 就退；维度检查本身放行到 3840x2160
（`PianoVideoVTContract.h:270`），所以这不是解析失败，是**故意的资格边界**：`PianoVideo.cpp:1241-1242` 自己写着 V8 是
"bounded AVC ... geometry1920x1080"（已定格），V9 是 "HEVC Main/Main10 geometry3840x2160 ... candidate-unqualified"（还没定格）。
4K Main10 的 24/24 金样本只在 RAM 启动的 `ram16g-hevc1` 混合区上过一次（`docs/drivers/video.md` 顶部、`results-2026-11-26.md`），
装机集上这条路要连着 684 MiB 额外内存区一起定格，而 `piano-extra-ram`/`piano-gpu-tier` 是刻意关着的
（`docs/BACKLOG-hardware.md` 内存行：待机主核验、分层与驱动池定格未完成）。所以这条不是差一个小补丁，是要先把额外内存那条资格链定完；
改一行数把门放开不算定格。板上现状仍是：Safari 的 4K HEVC 走软件（11-25 那次 600 帧全解出来、0 丢帧），1080p 的 HEVC/AVC 走 Iris。

## A/B 那个 retry 额度：可逆的缓解，实测过（12:16 追加）

装机集当前的值（12:11:38 进 ABL fastboot 读 getvar）：`slot-successful:a: no`、`slot-unbootable:a: no`、`slot-retry-count:a: 5`。
把它补回去只要一条命令，而且不需要维护会话：

    fastboot -s 7ccdd855 --set-active=a      ->  Setting current slot to 'a' OKAY
    再读三项：                                 slot-successful:a no / slot-unbootable:a no / slot-retry-count:a 7

也就是说这台 ABL 的 `set_active` 会把额度抬回 7，但**不**把 successful 标成 yes —— 标 successful 得写 boot_a 的 GPT 属性位 54
（`tooling/persist/maint-session.py` 的 `slot-success-crc` 那一步，主机测在 `tooling/persist/test-slot-success-crc.py`）。
补完之后 12:12:14 `fastboot reboot`，12:12:38 板上已经在起 macOS（`kern.boottime` 12:12:38），
`ul23-hard1` `d9e73732`、`ul23-sw2-macos` `9f75fd83`、`ul23-cold1` `0339ee1b` 读回一致 —— 这条缓解不改启动的是哪个 OS，随时可做。

也别把"retry 走到 0 会怎样"当成已知：没测，也**不该**故意去测（macOS 这条是靠 `boot_a`，里面是 sealed 的 macOS 启动镜像，
ABL 会不会因为额度耗尽拒绝加载它未知）。现在能用的做法就是别让它见底，隔一阵 `--set-active=a` 抬回 7。

## 还欠

- 装机集上的硬复位见本页“补”那一节，已经过了，不用再切一块带 `piano-reset-after` 的 ESP。
- macOS 一直启动时 retry-count 只减不加（6→3 实测），掉到 0 之后 ABL 的行为没实测；日用要不要定期去标一次 successful。
- 音频真出声、亮度肉眼变暗：只有机主能确认。
- 4K HEVC：`PianoVideoVT V9d: HEVC decline ... native-reserve 0 ... status -12910` 还没追。
- PON 键真按一下那一次对照片没做；本轮用的是"PS_HOLD 真放掉 + PMIC 完整上电"这条能自证的口径。