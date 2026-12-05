# 2026-12-05 16:5x 装机集读得到 120 s 的兜底却打不到它：这一次的停车没有尽头

## 观测

- 16:31 从 ssh 发 `/sbin/shutdown -r now`。launchd 走完 `WRITE_DISABLED → WAITING_ON_COALITIONS → WAITING_ON_SHUTDOWN_STALL_REPORT → LAUNCH_SHUTDOWN_TEARDOWN → WAITING_ON_QUIESCE`，`reboot: pid 1 launchd opt 0 error 0` 之后内核打 `Attempt to take mutex 0xfffffff8cc0777a0 with preemption disabled (1) @lock_mtx.c:184`、`MACH Reboot`、三条空 `Nested panic string`（`logs/usb-console/resident/com-1205-1605.log` 第 707981-707991 行），板子没重启。
- 同一文件里 `piano-psci-halt: on:` 在两次开机的横幅里各命中一次（第 13249、20622 行），而这次重启全程没有一行 `piano-psci-halt: PE_halt_restart(1)`——处理器没被走到，不是 PSCI 被拒。
- 停车的证据是连续的：`PianoA830 ... at-us=` 从重启前的 700 s 一路连到 1071 s（16:37）和之后的 183726 B 新片段（16:41），中间没有 `piano-halt` 阶段行、没有 deadline、没有 bite；`USB\VID_1209&PID_0001\PIANODBG`（COM5/6/7 加 `UniXNU piano network`）仍在枚举，但 ssh 端口 16:31 之后只握手不给 banner——launchd 已经把用户态拆掉了，这就是"停车态四通道都下不了命令"的机制。
- 开机横幅确实打了两次 `piano-restart-failover: a restart that is still here 120 s later resets on its own (0: off)`（第 13248、20621 行），所以 0079 读到了预算；到 16:5x 为止 120 s 早就过了 15 倍，既没复位也没咬狗。这正是 0082 头部写的形状：`machine_lock_all` 已经停了别的 CPU，本该咬狗的线程再也排不上。

## 判决

装机的 ul113 带 0079/0080，不带 0082/0083：兜底属于一个重启里再也调度不到的线程，所以停车没有软件出口。0082 让重启自己的 CPU 接管看门狗（`PIANO_WDT_RESTART`、`piano_watchdog_freeze_pings`），0083 让超出预算后不再喂狗，32 s 的 bite 给这一晚收口——两者都在 ul124/ul125/ul126 的内核里（`kernel-k273-0084-s0001-native.macho`）。

## 装机预检（不需要板子）

- `logs/door-pending.txt` 两行的 SHA-256 与本机文件逐字一致：`ul125-adcwatch-door.img` `9eaef12ede85cfcf681d5c7fed1251a6b659750744eaec8d70a7cd01ef2834e8`、`ul126-trustlayer.img` `1bcd12559d3fafb689e9e0a6ec407b9fef1e7d60e8e8f3e9319bab70428d7be1`；回退 `ul113-budget.img` `9f0af4137cecd1c25956804a42829524fb5340caa82db09bbdbaeaac757b3a1a`。
- 看守 `door-loop.ps1 -Minutes 1440 -Tag door127`（pid 58720）跑的是含交接腿的新代码（`-SelfTest` 11 条判定 PASS，`dbf996cc`）。
- ul125 的门是 `--arg piano-reset-after=1200 --arg piano-reset-to=bootloader`：装上以后每 1200 s 自己回 ABL 一次，装机集之外的每一发都由看守接手；ul124 是同内核同 kext 的不带门那发，验收轮用它。
- 12-05 16:4x 想从 COM5 发 `reset fastboot` 结束这次停车，被审批审查拦下（`rejected: blocked by policy`），所以这一晚的出口在机主那边：要么授权我发这条串口命令，要么一次 15 s 的电源+音量下。

## 未做

Data 重启读回（`/Users/piano/rt-marker.txt`，SHA-256 `633dafb0970aa7b06ed0b23565f71bd6fe35961c37053a239e922e13a9a0ceb9`）还欠一次成功的重启；三次冷启动、两轮双向切换、正常重启与硬复位恢复同样未过。