# 2026-11-29 晚上(8)：只有一个 CPU 的原因是启动参数名字过期——装机内核里没有 `sheng-smp`，`smp=1` 一加，八个核全起来了

## 一、结论先说

装机内核的命令行一直带着旧的开关名 `sheng-smp=1`，而这个内核里的 `ArmCpu` 根本不解析它：
对 `ul28-gpu.img` 里那份 `kernel.macho`（115,130,368 B，`mcopy -i ... ::/EFI/UniXNU/Payloads/kernel.macho`）做二进制计数，
`sheng-smp` 命中 **0** 次，`sheng-*` 只有 `sheng-data-reset`(3) 和 `sheng-gpu-addon`(1)；同一份文件里 `piano-boot-guard` 命中 19 次、
`NativeRamBlock` 51 次、`armcpu-diagnostics`/`smp-gic`/`armcpu-self-ipi`/`armcpu-spi-ipi`/`armcpu-skip-gic`/`armcpu-edge` 各 1 次——
也就是说驱动在，开关名换成了 `smp`。`/Users/zhangqi/Codex/k27work/src/ArmCpu/ArmCpu.cpp:246-253` 写得很直白：
`ArmCpu::probe()` 对非 boot CPU 先读 `PE_parse_boot_argn ("smp", ...)`，`smp == 0` 直接 `return nullptr`，
注释 "Secondary startup is opt-in (smp=1)"。所以七个核不是卡在 PSCI，而是在 probe 阶段就没注册成 IOCPU nub——
这解释了之前 `ioreg -r -c ArmCpu` 计数 1、cpu1 `state = waiting`、`hw.activecpu=1` 而 `hw.ncpu=8`。
`docs/bringup-debugging.md:168` 和 `unixnu.toml` 里那条 `sheng-smp=1` 是上游老名字，本机内核已经改名，文档要先修。

## 二、只改一个参数造出来的 ul29-smp

按 ul28 的逐字节基线只加一个参数（`cd ~/Codex/piano-esp`，env 照 `tooling/k273/recipes/esp-k273.sh`，
`PIANO_UNIT_PROFILE=/Users/zhangqi/Codex/piano-unit/piano-7ccdd855-shim.json`、`PIANO_DATA_STORE_RELAYOUT=1`、`PIANO_BOOT_FD_RAM_WINDOW=1`）：

```
python3 tooling/k273/build-k273-esp.py --base out/persistent/ul28-gpu.json --entry macos \
  --name ul29-smp --out out/persistent --root-part linux_rootfs --split \
  --expect-store-part linux_data --expect-store-lba 117735999 --expect-seed b2583ea5 --arg smp=1
```

`macos` 条目只差这一个词（`only_new: ['smp=1']`，31 个参数，行 694→700 B），种子 `b2583ea517732505`、store `linux_data` 117735999-124027647、
`macos-diag` 条目 748 B 仍在。想同时带 `armcpu-diagnostics=1` 时 builder 直接拒（`macos-diag: piano-usbnet-address cannot read piano-usb-net
through kern.bootargs`），因为诊断条目会超预算，所以这一版只有 `smp=1`。
`out/persistent/ul29-smp.img` 1,073,741,824 B，SHA-256 `8d2bba25ce1634c99feeb31913f05790763358b1268aa63c975306c2180f48be`。

## 三、路上踩到的两条规则，都值得记下来

1. **slot A 的 successful 位变 `no` 之后，维护镜像起不来**。`fastboot boot boot-ram-maintenance.img` 报
   `Failed to load/authenticate boot image: Load Error`，`esp-write-round.ps1` 停在 FAIL-3。ul24/26/27/28 四轮 `pre slot-successful:a`
   全是 `yes`，这一轮是 `no`——差别就在这。解法是一趟 Android 启动把它写回：`switch-round.ps1 -To android -AlreadyInFastboot`
   （`7c444a2d…`）→ `sys.boot_completed=1`、`OS3.0.309.0.WPYCNXM`、`25091RP04C`、`slot_suffix=_a` → `adb reboot bootloader`
   后 `slot-successful:a: yes`、`retry=6`。凡是维护镜像被 Load Error 拒，先看这一位。
2. **ESP 和 boot_a 必须成对写**。boot_a 当时是 Android，maint-session 的成对规则拒绝只写 ESP：
   `boot_a unknown contents (7c444a2d…) takes the RAM window of ESP ul29-smp.img (13310 MiB): its DarwinBoot's bound is unknown MiB ->
   that pair never boots`。它给的顺序就是文档第 34 行那条：`map backup boot-a esp-final check maint-exit
   --boot-image boot-piano-macos-persistent-v6-sealed.img --esp ul29-smp.img --esp-final ul29-smp.img --allow-unsigned-boot --new-backup`，
   21:09:42 `maint exit=0`（备份集见 `retained\backups\persistent-boot-20261129-*`）。
   `esp-write-round.ps1` 那套"只写 ESP"只在 boot_a 已是带 DarwinBoot 的 macOS 镜像时才成立。
3. 顺带：`maint-session.py` 要 ESP 的 build record 在同机 `out/persistent`，跨机造的镜像要把 `.json` 一起拷回来。

## 四、实机结果（21:10:16 那次启动，SSH 走 192.168.31.98:2222）

```
hw.activecpu: 8   hw.logicalcpu: 8   hw.physicalcpu: 8
machdep.cpu.core_count: 8   machdep.cpu.thread_count: 8   hw.ncpu: 8
cpu1..cpu7 "state" = <"running">      （之前：只有 cpu0 running，cpu1 waiting，ArmCpu nub 只有 1 个）
```

* 并行度：一个 spinner `real 0m1.592s`（单核时代同一件事要 4.726 s）；八个 spinner `real 0m3.459s`
  （单核时代 33.807 s，即八并发反而比单发慢 7 倍）。同一台机器、同一份负载，从 0.14× 变成 4.6×。
* 开机风暴基本消失：boot +2 min `load averages: 8.87 4.32 1.76`，+3 min `4.69 3.89 1.74`；
  ul28 上第一个刻度是 `load= 19.38 190.58 147.07`、`id=0` 持续到第 60 s。
* 没回归：`ul28-pre`、`ul28-cold1/2/3`、`ul28-sw1-macos`、`ul28-sw2-macos`、`ul29-pre` 六条旧标记加新标记全部逐字节读回，
  DPU 仍 `mode: live 120 Hz`，GPU `cap=13 cap_mhz=1050 why=demand`（没被热限压回 160 MHz）。
* 新的待办：`machdep.piano_cpuidle` 报 `psci version 0xffffffffffffffff, CPU_SUSPEND features -1`、`level 0 of 0`、
  `cpu0 not idle yet`——八个核都在线，但 idle 状态一个都没枚举出来，省电路径还没通。


