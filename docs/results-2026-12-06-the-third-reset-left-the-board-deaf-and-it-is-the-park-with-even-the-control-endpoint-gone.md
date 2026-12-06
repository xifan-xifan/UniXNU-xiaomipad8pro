# 2026-12-06 08:2x 第三次 reset 之后板子失联：这是停车态，四条通道各自的下场都记下来了

## 观测

- Windows 侧仍在枚举：`USB\VID_1209&PID_0001\PIANODBG`，MI_00/MI_02/MI_04 = COM5/6/7，MI_06 = `UniXNU piano network`（`以太网 4`，480 Mbps，链路 Up）。设备节点 PnP 状态 OK。
- 三个 COM 口一个也开不了，原文：`open failed COM5 : Exception calling "Open" with "0" argument(s): "连到系统上的设备没有发挥作用。"`（ERROR_GEN_FAILURE，COM5/6/7 逐字相同，`logs/usb-console/resident/com-1206-0759.log` 每 20 s 重复一次到 08:26）。CDC-ACM 的 `SerialPort.Open()` 要先发 SET_LINE_CODING 与 SET_CONTROL_LINE_STATE 控制传输：控制端点不响应就是这一句，若是被别的进程占用则是"访问被拒绝"。所以这不是抢占，是设备端不服务控制传输。
- 网络：`169.254.80.2` 在邻居表里是 Unreachable，ICMP 无回；`adb devices` 与 `fastboot devices` 都空。主机侧想复位这台 composite 设备也走不到：`Disable-PnpDevice -InstanceId 'USB\VID_1209&PID_0001\PIANODBG'` 报"常规故障"（会话在 S-1-16-8192，非提权）。
- 07:49:35 串口那一发是 `reset`（不是 `reset fastboot`）。装机的 ul133 内核是 0084，`reboot_kernel` 在第一条语句里就 panic（0085 治的 stackshot 弃权路径），panic 之后就是停车：03:04、16:31（12-05）与 07:49 三次形状相同。

## 判决

不是 ABL 的 retry 预算耗尽：那要求板子已经回到 ABL，`slot-retry-count:a` 才会可读，而现在连 fastboot 都不存在。也不是掉电或半死重启：设备还在枚举，说明供电与 DWC3 的 D+ 上拉都在，是 macOS 那一侧的 gadget 已经不再服务控制端点。这与 `docs/results-2026-12-05-the-installed-set-reads-its-120-s-backstop-but-cannot-fire-so-a-park-has-no-end.md` 记的停车形状一致，只是这一次连"控制台写得进去读不回来"都没有了，控制传输本身就超时。

软件出口在这台设备上不存在，且 0082/0083 没有改变这一点：ul133 的内核带 0082/0083，07:49 停车到 08:5x 已经 65 min，没有一次咬。两条候选解释都要留给下一发补丁分辨——0080 的 panic 分支在打印线程现场之前把看门狗交还（`piano_watchdog_unfreeze_pings` 那条路径），于是 panic 型停车的狗反而是健康的；或者 `PIANO_WDT_RESTART` 在这台机器上根本不归我们（`PianoPower: wdog: WD_CFG 0000 ... pets 0 ... the DSP owns the PMIC dog`）。无论哪条，本轮能真正让停车不再发生的是 0085（`ul134-stackshot.img`），不是再敲一次门。

剩下的唯一出口是一次实体长按（电源+音量下 ~15 s）把板子送回 ABL fastboot；看守 `tooling/native/flash-on-arrival.ps1 -Esp out\persistent\ul134-stackshot.img -Expect eef05ab8... -Tag ul134 -Minutes 240` 已经盯着 fastboot，板子一上线就写。
