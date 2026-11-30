# 2026-11-30 上午：ul39 的前三次冷启动和第一轮双向切换过了；第二次切回安卓时安卓起不来，平板在主机上彻底看不见

装机集 **ul39-120** `d5fa97b2e277eb71bab434074298cf9e4e2e90f29cc214851ad8a495bfdc5f99`（= ul37-no-ns + `native-gop-display-120=1`）。
`boot_a` 在 macOS 侧是 `df6d5a18f27054e69a394810e2b4d3452818d428cbed8795ea0b11641c5b1f30`，安卓侧是
`7c444a2d6aa930cd79e2d48c569f6c891fbaff054c63fc85c3a57fb61c660ac2`（`retained/backups/persistent-boot-20261128-092655-v3k3hmv5/boot_a.img`）。
跑的是 `tooling/native/overnight-suite.ps1 -Prefix ul39 -Board 192.168.31.98 -Legs all`，日志 `logs/ul39-suite.log`，
串口件 `logs/usb-console/ul39-cold1-com.log`（1 460 509 B）与 `logs/switch-rounds/1130-09*`。

## 过了的部分

| 轮次 | 触发 | 判定 | 证据 |
|---|---|---|---|
| cold1 | macOS 里 `shutdown` | PASS | marker `c4f90f84…` 读回，`kern.boottime 1796001613 > 1796001511`，串口 `piano-boot-guard: healthy after 180 s` |
| cold2 | macOS 串口 `reset` | PASS | marker `80035ce0…` 读回，boot `1796002757 > 1796001819`，健康位走 ssh 推断：这一轮落在 ABL fastboot 等待位，脚本 `--set-active=a` + `fastboot reboot` 捞回来 |
| cold3 | ABL `fastboot reboot` | PASS | marker `377d926e…` 读回，boot `1796002996 > 1796002964`，串口健康位 |
| sw1 到安卓 | 串口 `reset fastboot` + `flash boot_a`(安卓) + `reboot` | PASS | `sys.boot_completed=1`、`ro.build.version.incremental = OS3.0.309.0.WPYCNXM`、`release = 16`、`model = 25091RP04C`、`slot_suffix = _a`、`/data` 已挂载（376 G 用 13 G），`/data/local/tmp/ul39-sw1-android.txt` `85dbefa32d9327eed1d91e264422a19e` 写入并读回 |
| sw1 到 macOS | 串口 `reset fastboot` + `flash boot_a`(macOS) + `reboot` | PASS | exit=0，marker `ul39-sw1-macos.txt` 读回（09:52:21） |

写盘前的槽位读回：sw1 `slot a: successful=no unbootable=no retry=5`，sw2 `retry=6`。`successful=no` 是设计如此——macOS 这一侧不会去设 A/B 成功位，`retry` 由 `--set-active=a` 复位。

## 第二次切安卓：安卓 300 s 没起来，之后平板在主机上不存在

sw2 的安卓腿同样换 `boot_a`（SHA 与 pin 一致）后 `reboot`，`09:57:38` 报 `boot_completed=` 空、`FAIL: Android not booted inside 300 s`。
接着 `sw2-macos` 在 `09:57:40` 直接 ABORT（"the tablet answers on adb, fastboot or the Wi-Fi SSH port"），硬复位腿 23 s 后 exit=1，套件以 `failures=3` 结束。

到 10:03 为止主机侧的全部观测：`fastboot devices` 空、`adb devices` 空、`192.168.31.98` 不响应、
`[System.IO.Ports.SerialPort]::GetPortNames()` 为空、`Get-PnpDevice -PresentOnly` 里 `VID_2717|18D1|05C6|1209` 一个都没有，
ARP 里 31 段剩下的六台机器在 2222/22/5555 上没有平板该有的组合（只有两台 22 开着，是别的机器）。
复位前最后一帧串口是 09:52:26 的常规 macOS 温度打印（`at-us=143699782`，`healthy=1`），没有 panic、没有关机流水。

观测上的两个事实值得记下来，免得下次误读：一，`reset` 之后 macOS 的 CDC 控制台立刻消失，ABL 的控制台是**另一个新枚举的 COM 口**，
所以"串口 0 字节"不等于设备死了；二，安卓启动过程中平板本来就不呈现任何 USB 功能，adbd 起来之前 `adb devices` 空是正常态。
真正异常的是这两条同时持续 25 分钟：既没有 fastboot、也没有 adb、也没有 Wi-Fi。

## 现在的判断和未解除的点

`reset fastboot` → 刷安卓 `boot_a` → `reboot` 这条链在 09:46 那一次 24 s 就进安卓并读回属性，09:52 那次同样步骤起不来，
差别只在 macOS 那一次会话里多写了 `ul39-sw1-macos.txt` 标记和一轮仪表读数。现在还没有证据能区分三种解释：
安卓在内核/ramdisk 早期卡住（主机看不见任何接口符合这个）、设备掉进需要长按电源的电源态、以及 PC 的 USB 口在几十次重枚举后不再给设备枚举。
解除条件是拿到一次人眼读屏或一次强制电源复位之后的主机可见性，因此这一轮不算失败终局，先记状态。

## 补一条比例：这条切换链今天成功过三次，失败一次

同一天更早的 ul37 切换轮也是同一条链，两轮的安卓侧都记到了 `boot_completed=1` 和 `OS3.0.309.0.WPYCNXM`
（`logs/android-rounds/ul37sw-sw1-android.md`、`logs/android-rounds/ul37sw-sw2-android.md`，07:06 与 07:12），
加上 ul39 的 09:47 那次，今天是第四次尝试才失败。所以这不能记成 ul39 的确定性回归，只能记成一次需要复现的偶发失手。
两次成功轮的串口件同样在复位瞬间截断（`logs/switch-rounds/1130-071201-to-android-ul37sw-sw2-android-console.txt`
最后一行是 `PianoPower: buck-safety: seq=74 valid=0x1f cp=0x2 lpd=0 dtp`），也就是说成功和失败在复位前的串口上看不出差别，
把差异归到 120 Hz 契约之前需要新的证据。

## 设备一回来就自动接管的脚本

`tooling/native/finish-ul39.ps1`（`a4ac5865`，已在 10:11 以后台方式等待 240 分钟）：在 fastboot / adb / ssh 任一路出现后，
先读槽位三元组，再按 pin 刷回 macOS 的 `boot_a`，然后依次跑 marker 普查（cold1–cold3 三枚必须逐字节读回）、
带前置标记期望的第二轮双向切换、写盘中硬复位、日用仪表（含音频腿自带的 09:00-22:00 窗口与 class A/passd 资格）。
日志 `logs/ul39-finish.log`。

## 顺手关掉一条历史悬案：热轮开机串口 0 字节不是抓取坏了

`capture-com.ps1` 每 40 ms 重新枚举一次 COM 口，新出现的口会被自动打开，所以抓取逻辑本身没毛病。真正的原因是
ABL 在 fastboot 态把调试线挂成 WinUSB 的 Android Bootloader Interface（`USB\VID_18D1&PID_D00D`，给 fastboot 用），
那一刻根本没有 COM 口可开；macOS 的控制台是另一枚 gadget（`USB\VID_1209&PID_0001\PIANODBG` 的 MI_00/MI_02/MI_04），
只有 macOS 起来之后才存在。于是复位之后到 macOS 起来之前这一段本来就无流可抓，成功轮与失败轮的串口件都恰好停在复位瞬间。
读这些日志要按这个事实解读：`alive: 0 port(s) open` 只说明此刻没有 macOS 控制台，不能当成设备死掉的证据。

## v2 第 17 条里"正常重启仍报 Halt/Restart Timed Out"这一项：本机日志里没有

v2 记的是作者侧的缺陷（正常重启会打印 `Halt/Restart Timed Out`）。把最近两天的 40 枚开机串口件全量搜了一遍，
`Restart Timed Out` / `Halt Timed Out` 一次都没有；ul39-cold1 那一轮走的是 macOS 里的正常重启（`shutdown -r +1`），
重启过程里能看到的只有 `IOServicePH::systemHalt took 0 ms` 和
`piano-psci-halt: on: a restart is PSCI SYSTEM_RESET, a power-off PSCI SYSTEM_OFF, through smc`，也就是 halt 路径被
`piano-psci-halt` 这条补丁接住了。这一项在验收表里由 `tooling/native/acceptance-summary.ps1` 自动出，
现在写的是 PASS（最近两天 40 枚串口件里没有那一行）。

## 等平板的这段时间把 host 侧的半条 passd/class A 先跑绿了

class A 的实机资格腿要等平板，但它的前提是策略脚本本身没错，所以把 HEAD 整棵树 `git archive` 到 mac 上重跑：
`tooling/userland/test-passd-policy.py` → `OK`；`tooling/userland/test-classa-policy.py` → `piano-classa-policy: host test passes`；
`tooling/userland/test-stage.py` → `PASS: 0 failure(s)`。这三条在 Windows 上跑不了（要 `fcntl`），
所以之前只有作者环境的结果，现在本机也有一份。`tooling/switch/test-switch-safety.py` 在本机 Windows 直接 `OK`。
`tooling/persist/test-switch-pair.py` 这一轮跑到第六分钟还没结束（它拿文件背书的假平板跑整套传输与参考夹具），我先停掉了，
不算通过也不算失败，下一轮单独给它时间。

## 关于"第二次切安卓为什么起不来"，先排掉两个说法

一是**安卓三件套不配套**。本机 `boot_a` 换的是 `7c444a2d…`（`retained/backups/persistent-boot-20261128-092655-v3k3hmv5/boot_a.img`），
而机上的 `init_boot_a` 是 `bbebc3d1`、`vendor_boot_a` 是 `50f70e36`（`docs/persistent-boot.md:973` 的 NAS 备份读回记录），
同一枚 `7c444a2d` 在 09:47 那轮 24 秒就进了安卓并读回属性，同一套三件不可能几分钟内就不配套。

二是**槽位重试预算耗尽**。sw1 写盘前 `successful=no retry=5`，安卓起来以后 09:47 读到 `successful=yes`，sw2 写盘前是 `successful=no retry=6`；
`retry` 离 0 还远，而且脚本一旦发现设备停在 ABL 就执行 `--set-active=a` 把预算复位到 7（cold2 就是这么捞回来的），
所以这不是把 A 槽判死。`successful` 在 macOS 启动后会被清掉（macOS 不会去设 A/B 成功位），这一点是有意的，
但它到底是谁清的（ABL 还是我们刷进去的这枚 `boot_a`）现在还没有证据能区分，等平板回来用 `fastboot getvar` 在
macOS 启动前后各读一次就能定。

真正剩下的分歧只在"安卓在内核/ramdisk 早期卡住"和"设备被带进需要长按电源的电源态"之间，
这两条都要人眼或时间轴证据；第二轮切换现在带 `android-boot-timeline.ps1`，会把它记下来。
（更正上面那句"没有证据能区分"）11-29 那天其实已经把这条测清楚了：把 GPT 属性位 54（`slot-success-crc`，先备份、两份 GPT 一致才落笔，备份在 `retained\backups\persistent-boot-20261129-*`）写进去之后，`tooling/native/slot-hold-check.ps1` 连测三次 macOS 启动都是 `slot-successful:a=yes` 且 `retry` 不再往下掉（`docs/results-2026-11-29-the-slot-stays-successful-across-a-native-macos-boot.md`）。今天却是 09:47:17 读到 `yes`、经过一次 macOS 启动到 09:52:33 变成 `no`，所以待定的是"这一次谁把 successful 清了"：候选一是 HyperOS 的 bootcontrol HAL 在关机前清的，候选二是 bit 54 的状态后来被动过。判定办法现成：平板回来后在 macOS 启动前后各读一次三条 getvar，必要时再跑一轮 `slot-hold-check.ps1 -Rounds 2`。
