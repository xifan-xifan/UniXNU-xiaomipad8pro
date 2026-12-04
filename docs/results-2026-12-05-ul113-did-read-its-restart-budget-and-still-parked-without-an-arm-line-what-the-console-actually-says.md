# 2026-12-05 03:5x 我先怀疑预算没被读到，串口把我驳回了：ul113 开机就读到 piano-restart-failover=120，但 02:15 那次重启连一行 armed 都没打

## 先说被我自己推翻的那条结论

同一天 03:4x 那份记录（docs/results-2026-12-05-the-restart-budget-was-in-the-image-but-not-in-the-kernel-...）说
piano-restart-failover=120 落在 ADT 尾巴里、在 kern.bootargs 的 1023 字节裁切之外，所以内核读到 0。这条错了，两处都错：

1. tooling/adt/boot_args.py 的文件头写得很清楚：k27 0066 的语义是把 /chosen/piano-boot-args-NAME 追加进 boot-args，
   every PE_parse_boot_argn() sees both。1023 是 BOOT_LINE_LENGTH - 1 那个遗留 kern.bootargs 字符串的长度，受限的是
   LEGACY_READERS / SHORT_READERS（走 sysctl 那批），不是 PE 读者；合并后的上限是 MERGED_MAX = 4095。
2. 串口里有开机回显（logs/usb-console/ul113-first-com.log）：
   piano-boot-args: /chosen/piano-boot-args-macos (1019 bytes): 1018 bytes appended, boot-args 1719 bytes (line 700)，
   紧接着 piano-restart-failover: a restart that is still here 120 s later resets on its own (0: off)（出现两次）。
   ul110-first-com.log 里同一行也有。所以秒数确实被读到了。

由此：把 piano-restart-failover* 与 piano-touch-inject* 登记成 LEGACY_READERS 是错的分类，已回退（它把两枚 PE 读者参数挤上
loader 行，还直接把 macos-diag 条目挤爆：piano-usbnet-address cannot read piano-usb-net through kern.bootargs）。
顺带 ul114-touchinject 也没坏：piano-touch-inject 走 PE_parse_boot_argn（package/PianoTouch/PianoTouch.cpp:183），
尾巴里读得到，注入集不用重建，元素全屏那一轮该跑还能跑。

## park 真正缺的是证据：arm() 在 reboot_kernel 里没吭声

logs/usb-console/ul113acc-cold1-com.log 从 02:15 到 02:16 只有这些行：Userspace teardown took: 71007 ms →
Will be calling reboot(2) with flags: 0x0 → launchd quiesce complete → reboot: pid 1 launchd opt 0 error 0，
之后再没有第三方的行（内核自己的 PianoPower/PianoA830 一直打到 uptime 4567 s）。

reboot: pid 1 ... 是我们在 reboot() 里加的 printf，打在 error = reboot_kernel(uap->opt, message) 之前
（调用方 bsd/kern/kern_xxx.c:152，所以日志里的 error 0 只是 macf 检查的结果）。reboot_kernel() 的第一条语句就是 0079 的
piano_restart_failover_arm("reboot_kernel")（bsd/kern/kern_shutdown.c:212）。arm() 只要走到就必然三选一打印
（osfmk/arm64/machine_routines.c:1257-1292）：armed for the %s restart...、no thread (%d)...，或者被
piano_restart_failover_at != 0 挡回去时静默返回。三种里只有第三种不打字。arm 的字符串在装机的内核里存在
（out/k27/kc-ul113a.bin 里 armed for the 命中 3 次、watchdog %s from the restart 命中 1 次）。
两条早退条件里，secs == 0 与开机回显矛盾；conduit != SMC 也不像（ML_PSCI_CONDUIT_DEFAULT 就是 SMC，machine_routines.c:941，
而 boot-guard 的 piano-reset-after 用同一条 SMC 条件，历史上真的把板子送回过 ABL）。
剩下的解释只有一个：那次 boot 在 02:15 之前已经 arm 过一次（piano_restart_begin 也会 arm，USB 控制台的 reset 走的就是它），
后来的重启请求于是静默早退。

## 下一步：把静默早退变成有名有据的打印

arm() 的三条早退要各自打一行：secs=0、conduit=%u、already armed at %llu（who=%s，%llu s 前），外加 reboot_kernel 入口一行。
这是一枚纯诊断补丁（patches/k27/0084），它把 park 为什么不咬从推断变成串口事实。在拿到这行之前，park 的根因不该再写进 HANDOFF。
判分侧已经把话说明白：restart-evidence.ps1 现在有 Armed 读数与 BITTEN 状态（咬是兜底不是门，不能判成正常重启），
cold-boot-round.ps1 打 restart budget: 一行，验收表新增同名行；按现在装机的这套，那行会是 MISSING，而 MISSING 就是我们要盯的信号。

## 顺带纠正的两件事

- 上一份记录说 opts-0 的 reboot(2) 不进重启路径：不对，它进 reboot_kernel，缺的是里面那一跳的证据。
- ul115-failover.img（sha256 dd60b0af88e1710f2d60ddd0c07d7a5ae719d0a14d9eee121e97858fde21ac76）只是把两枚 PE 读者参数从尾巴
  搬到 loader 行，payload 与 ul113 逐字节相同，功能等价，不作为装机集；日常集仍是 ul113-budget.img
  （9f0af4137cecd1c25956804a42829524fb5340caa82db09bbdbaeaac757b3a1a）。