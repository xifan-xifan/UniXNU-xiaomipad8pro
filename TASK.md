# TASK (2026-12-04 03:4x)

目标：piano 原生 macOS 27.3（26C5035r）日用可接受，保留 HyperOS OS3.0.309.0.WPYCNXM。
装机集：ESP out/persistent/ul95-holdend.img + boot_a df6d5a18… + 插件 0021 acbc2022…；种子 b2583ea517732505、store LBA 117735999 未动。

验收（缺一不可，全要实机）：三次冷启动、两轮 macOS<->HyperOS 往返、写盘中硬复位、正常重启自愈、单帧硬解+连续播放、
电脑切换与设备内 ABL 菜单分别验收、tooling/native/daily-checks.ps1 全绿。
已绿：logs/ul95fixacc2-suite.log failures=0（冷启动/往返/硬复位/重新武装），logs/ul95fixacc2-daily.log 只剩 cadence。

未完成：
1. 正常重启自愈：原因已经实测定死（开机 75 s、守卫 armed 时 shutdown -r now → 30 s 后停在 ABL；50 min  healthy 时自己回来）。
   修法 k27 0078 已写、主机测试三套全过、内核 kernel-k273-0078-s0001-native.macho 已出，待出 ESP 刷机后用
   tooling/native/normal-restart-round.ps1 验收（180 s 内与 healthy 后各一次，pass=1 parked=0）。
2. 额度：macOS 每开机吃一个 slot-retry，只有安卓标成功；要在守卫 healthy 后由 NativeUfs 写 boot_a 的 bit 54（含两份 GPT 与两个 CRC）。
3. 白天 09:00-22:00：daily-checks -Tag ul95fixacc3 -Audio。
4. 机主在场：touch-axis-probe.ps1 -Judge（本 boot 判决）、指针活性、设备内 ABL 菜单。
5. GPU 日用：全屏进出动画卡、bilibili 白色控件透明、拖鼠标闪烁（状态型，需在场复现）。
6. cadence：装机集实测 114.3/114.6 Hz；presented 79.8 Hz 判据方向 package/PianoDpu/DpuFlip.h:357-391。
7. 日历：被救回的那次开机后板上日历比主机慢约 8.5 天（Data 卷没有 org.droidvm.run.0.plist，没有 settime.sh）。

安静时段：音频类实测只在 09:00-22:00。
本轮改动：k27 0078（内核补丁＋piano_halt_policy.h＋主机测试＋check-policy-header.py 支持补丁序列）、
tooling/native/normal-restart-round.ps1（新增验收腿）、docs/results-2026-12-04-a-restart-before-the-health-point-parked-the-board-and-the-guard-had-said-so.md。