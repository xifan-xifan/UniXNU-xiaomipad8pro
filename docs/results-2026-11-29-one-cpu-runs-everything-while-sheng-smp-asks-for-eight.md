# 2026-11-29 晚上(7)：**这台机器实际只有一个 CPU 在跑活**：`sheng-smp=1` 在命令行上，八个核里只有 CPU0 执行

## 怎么发现的

查"开机风暴里那 316 个可运行线程是谁的"时发现的。`ps`/`top`/`iostat` 三者的 CPU 读数互相咬不上，
于是直接量墙上时钟：

| 测法（板上游闲，装机集 `ul28-gpu`） | 结果 |
|---|---|
| 一个 300000 次自增循环（`/tmp/spin.sh`）单独跑 | `real 0m4.726s` |
| 同样的循环 8 份并行（`&` + `wait`） | `real 0m33.807s` |

八份并行不比一份快——33.8 s ≈ 8 × 4.2 s。**没有并行**。再看内核自己怎么报：

```
hw.ncpu=8   hw.logicalcpu_max=8   hw.physicalcpu_max=8     # ADT 里八个 cpu（ioreg 里 cpu-id 计数 = 8）
hw.activecpu=1  hw.logicalcpu=1  hw.physicalcpu=1
machdep.cpu.core_count=1  machdep.cpu.thread_count=1
```

装机命令行里 `sheng-smp=1` 是在的（`sysctl -n kern.bootargs`，整行 1015 字节），而 `docs/bringup-debugging.md:168`
写的就是这个开关的作用："Starts all eight ADT CPUs"。也就是说：**要求提了，核没起来**，
控制台在当前 debug 级别上没有 ArmCpu / PSCI `CPU_ON` 的任何一行（`logs/usb-console/ul28-fast3-com.log` 里 `ArmCpu|CPU_ON|PSCI|SMP` 全空）。

## 这条把前面几条读数重新定性

1. **开机风暴的真正含义变了。** `run=316`、`load1 536`、饱和约一分钟——这些是真的，但那是**一个 CPU** 上排着 316 个可运行线程。
   用户感知的"进去太卡"和开机 3–4 分钟的忙，第一解释是**单核串行**，不是"某某守护进程太多"。
   所以同日另一份结果文件里"饱和是真的"要加这个限定；`us/sy` 这些百分比也都是按一个 CPU 算的。
2. **userland 会照这个数自己缩。** 框架按 `hw.activecpu`/`hw.logicalcpu` 决定线程池大小，读到 1 就单线程化——这既是慢的原因之一，
   也解释了为什么"静音几个 daemon"看不到收益。
3. **CPU 时间读数本身还有一处要单独查。** 一个 `yes >/dev/null` 自转 4 s，`top`/`ps` 的 TIME 只走 0.80 s（约 5 倍偏小），
   四个 spinner 在 5 s 刻度里合计只记到 4.5 CPU-秒；`iostat` 那边四个 spinner 就报 `id=0`（八核该有 50% 空闲）。
   这两处与"只有一个核"是同一族症状还是各自的 bug，没定；`docs/power.md:221` 记的 ArmCpu 不注册 idle 回调（`processor_idle`、`idle_timer` 为 NULL）也在这一族里。

## 下一步（按依赖排）

1. 先确认可诊断口径：在 RAM 镜像上加高一档 debug，把 `sheng-smp` 起核的每一步（ADT 里读 MPIDR → PSCI `CPU_ON` → 从核进入调度）打到串口。
   `docs/el1-native-plan.md` §4 就是这条路线的输入（两个 cluster 的 `cluster-type`、MPIDR 列表、ArmCpu 的 `CPU_ON`）。
2. 顺带核实 `piano-boot-guard` 的 per-CPU 中断检查（`piano-boot-guard-cpus`，默认开）在单核下判的是什么——它判了 healthy，值得知道它看见几个核。
3. CPU 起来了再回头收"开机风暴该静音谁"：`ul28-fast4` 一轮正在跑，census 现在每刻度带 `pssec`（内核记到每个进程头上的 CPU 秒）与 `owners.N.txt`。
   在这台单核机器上这份名单的含义有限，先收着。

**没动的**：内核/ADT 一行没改，装机集没换。这条纯属测量与定性。
