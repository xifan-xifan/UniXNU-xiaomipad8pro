# 2026-11-28 两条测量结论：内核从来没用过 PMIC RTC（0060 的闸门先被平台答案挡掉）；设备到主机的 NCM 发送会整条冻住

## 1. RTC：`piano-rtc=1` 装在日常 ESP 上，但内核历元这条路径一次都没进

同一发开机（ul14，19:01:15 起来）上取到两个读数，顺序正好说明问题：

| 时刻 | 读数 |
| --- | --- |
| boot+12 min（19:13:32） | `sysctl kern.boottime` = `1795585949`（Wed Nov 25 13:52:29 2026） |
| boot+27 min（19:28:45） | `sysctl kern.boottime` = `1795863675`（Sat Nov 28 19:01:15 2026） |

`kern.boottime` 是 `当前时间 - uptime` 推出来的，所以它从"三天前"跳到"真实开机时刻"只有一种解释：**中间发生了一次校时步进**
（这一发 Wi-Fi 后来连上了，NTP 走的这条路；boot+12 min 之前那几分钟它还在 `deauthentication reason 15` 循环）。
RTC 那对参数从头到尾没参与过这件事。

同发日志里 `piano-rtc:` 一条都没有。`patches/k27/0060` 里除了"参数没解析到"这一条早退，其它每条路径都会打印一行
（`the SPMI arbiter does not map` / `SPMI arbiter version …` / `RTC_RW APID … EN_CTL …` / `count … + offset … the calendar starts there`），
所以要么 `piano_rtc_calendar()` 根本没被调用，要么在 `PE_parse_boot_argn("piano-rtc")` 那条静默早退了。
另外三件事把可能性收窄：

- 装机内核确实带 0060：`out\persistent\esp-7ccdd855-k273-ul14.json` 的 `kc_has_rtc_calendar=True`，
  而且在 `out\k27-swap\kernel-k27-0066-native.macho` 里能搜到 `the calendar starts there`、`piano_rtc_calendar`（未压缩 Mach-O，这种搜索有效）。
- RTC 本身可达：同一发里 PianoPower 用同一套 SPMI 观察通道读成功 —— `PianoPower: rtc: RTC_RW APID 51 (owner EE 4) type 0x7 subtype 0x1 EN_CTL 0x80`，
  而且 `[0s] rtc: 19347060 (2026-11-28 11:01:18 UTC, offset 1776516618 from piano-rtc-offset)` 与参考钟只差 0.1 秒。
- 0060 的调用点是 `PEGetUTCTimeOfDay()` 里的 `if (*secs == 0 && piano_rtc_calendar(secs) == 0)`，
  而 `docs/drivers/rtc.md` §2 自己记着"ArmDTPlatform 不覆盖 `getGMTTimeOfDay`，基类答 0"（源码判据，来自 27.0.1 树）。
  这轮观察到的行为相反：**launchd 第一行（boot+2 s）就已经是 `2026-11-25 13:53:05`**，也就是说在 `settime.sh`（T≈135 s）之前
  历元就已经是那个 `droidvm-utc` 派生常数 `1795585949` 了。平台不再答 0，0060 的 RTC 分支就永远进不去。

所以最可疑的是这道 `*secs == 0` 闸门，不是"参数没传到"。要把这条判死并且修掉，都得动内核：0078 让 `piano-rtc=1` 时
**先问 RTC**，拿到 [2026,2100) 的日期就用它，拿不到再退回平台给的答案。代价说清楚（并且更正上一条 sweep 文档里写错的地方）：
重编内核 + 重出 KC/trust + 重出 ESP，**不需要重写 `boot_a`** —— 装机用的内核在 ESP 里的
`EFI/UniXNU/Payloads/kernel.macho`（`out\persistent\installed.json` 的 `inputs.kc.path` 就是这么写的），
`boot_a` 装的是 DarwinBoot 那半边。所以 #326 那条 GOP 刷黑补丁的代价也按这个口径改。

`docs/power.md` 那一格和 `artifacts/ARTIFACTS.md` 的 ul14 条目已经按"日历读数对、内核历元没走 RTC"改过。

## 2. 设备到主机的 NCM 发送会整条冻住，表现是"ARP 解不开 + TCP 一直超时"

19:31 那一发（`shutdown -r +1` 之后）到 boot+29 min，root SSH 一直连不上。控制台侧看设备是活的（userland 在起进程、
`PianoPower`/`PianoA830` 周期行都在），关键一行是它自己的计数：

```
PianoDwc3: net: link up, en1 up; to the Mac 113 frames 23466 bytes (113 NTBs), from the Mac 366 frames 53349 bytes (561 NTBs);
           NTB errors 0, bad datagrams 0; drops: send 0 (+0 bad length), receive 198 (queue) 0 (no mbuf) 0 (not up); TX stalls 0, restarts 0
```

`from the Mac` 一直在涨（我们的 SYN/ARP 都到得了设备），`to the Mac` 从 113 帧起就一动不动 —— 设备→主机方向整条冻住，
所以 ARP 回包发不出来、`arp -a` 里根本没有 `169.254.80.2` 这一条、TCP 是 `Connection timed out` 而不是 `refused`。
`TX stalls 0, restarts 0` 说明现有判据抓不到这种停。

主机侧能做的两件事都没做成：`arp -d 169.254.80.2` 只清缓存不解决；`Restart-NetAdapter`（`UniXNU piano network`，ifIndex 51）
报"拒绝访问"，要管理员权限，而无人值守方案不该要人去点 UAC。这轮用的绕法：**把控制台抓取挪到读回之后**。
内核控制台的监视口在新会话接上时会重放环形缓冲（`session N: the log resumes where the last session stopped (… bytes; a few lines may repeat)`），
所以开机那三行判据不会因为晚开而丢；这样读回窗口里不碰任何 COM 口，避免"一边刷串口一边等网络"这种互相干扰。
顺带记一句可疑但没证实的相关性：上一发能连上 SSH 之前我最后一次动 COM 口是 19:20 左右，这一发冻住之前我在 19:34/19:37/19:50/19:59
反复开合过 COM5/6/7（`capture-com.ps1` 一次开三个口，而且是 `Stop-Process` 硬停）。下一发按"读回之前不碰串口"的顺序跑，
如果冻住就不再出现，那触发点基本能定在主机侧对复合设备的开合上。