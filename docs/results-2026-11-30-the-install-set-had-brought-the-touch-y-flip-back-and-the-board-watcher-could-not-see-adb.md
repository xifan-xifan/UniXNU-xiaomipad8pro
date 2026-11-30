# 2026-11-30 晚：装机集把触摸 Y 翻带回来了，看板子的链条又看不见 adb 上的平板

## 一、机主报的"上下反、左右对"在装机集里是实参，不是手感

`logs/usb-console/resident/com-1130-1836.log:1485`（18:45 那一发开机）：

    PianoTouch: orientation: flip X 0, Y 1 (piano-touch-flip; panel BOE by gpio100), position linear over the matrix

同一发 `kern.bootargs` 只有 `piano-touch=2`：`piano-touch-flip` 走 ADT 尾串，`sysctl kern.bootargs` 里看不见它；构建记录
`out/persistent/ul39-120.json` 里写着 `piano-touch-flip=2`（bit 1 = Y）。`chooseOrientation`（`package/PianoTouch/TouchMatrix.h:496`-`517`）
在 `flipArg <= 3` 时直接取实参并把 `why` 记成 `piano-touch-flip`，串口那两行就是这么来的。

本机该取哪一档，`docs/results-2026-11-30-the-daily-set-had-lost-its-120-hz-and-the-clean-skip.md` 第三节已经定过：`piano-touch-flip=0`
（`ul31` 起串口打 `flip X 0, Y 0`；三次"上下反"读数全都落在 Y 翻那一档）。回归来自 `ul35`：那发的命令行"多一条 `piano-touch-flip=2`"
（`docs/results-2026-11-30-ul35-ran-the-whole-unattended-suite-green.md:4`），`ul37`→`ul38`→`ul39` 一路按基线继承派生，2 就跟着带到了日用集上。

顺带把当天那份"触摸采样近一半校验坏"的门限结掉：这一发串口 `frames at 686 s: reads 454 (checksum ok 454, bad 0)`，
100 % 过 `docs/drivers/touch.md` 的 99 % 门限（`piano-touch-khz=19200` + `piano-touch-reread=1` 之后）。

## 二、链条看不见 adb 上的平板：Flat() 把 adb 的制表符吃掉了

现象：`logs/ul39-finish.log` 从 15:08:50 到 18:26 一行没动，而平板这段时间一直停在 HyperOS（`adb devices` 看得见 7ccdd855）。
根因两条，都在读平板可见性的地方：

- `tooling/native/finish-ul39.ps1` 和 `tooling/native/android-boot-timeline.ps1` 先 `Flat()`（把连续空白折成一个空格）再 `-match "<tab>device"`，
  制表符已经被折成空格，这个模式永远不成立；
- 同一处的 `Test-Connection $Board -Count 1 -Quiet` 返回空串（旧日志里 `ssh=` 后面什么都没有就是它），所以 ping 这一路也拿不到"是/否"。

`tooling/native/rearm-finish-ul39.ps1` 用的是另一套写法（`Select-Object -Skip 1 | Where-Object { $_ -match "<tab>device" }`），所以看守进程 18:26
看得见平板，链条自己看不见。改法（commit `23d02d32`）：可见性在折叠后的形式上匹配 `7ccdd855 device`；到 SSH 端口做一次有上限的 TCP 连接代替 `Test-Connection`；
phase A 每 5 分钟把看到的状态复述一遍，这样"链条卡住"和"板子安静"能分开。当场核过：改后同一发 `visible: ... adb=True` 之后立刻报 `A: tablet answers on adb`，B 腿 18:46:33 `exit=0`。

## 三、这一轮把集子定死在 ul41-touch0

只改一处：`piano-touch-flip` 2 → 0（字节数不变，头段仍 700 B）。`native-gop-display-120=1` 保留；`ul40-vbl0` 那枚没测过的 `native-gop-display-vbl=0` 不掺进来。

- 构建机 `mac-lan:~/Codex/piano-esp`，树在它自己的 `45ef4b3a`（它是 main 的祖先，且此后的提交没有再动 `tooling/k273`，所以和 Windows 侧是同一套构建代码）；
- 命令：`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul39-120.json --entry macos --root-part linux_rootfs --name ul41-touch0 --arg piano-touch-flip=0 --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`；
- 产物 `out/persistent/ul41-touch0.img` SHA-256 `cbd00eca3819682ad69966c40ce548d490165ee625d80496d91339ae5d665d60`，种子 `b2583ea517732505`、store 绑 `linux_data` LBA 117735999-124027647 不变，`check-daily-args.py` PASS；
- Windows 侧取回后 SHA 一致（39 s；`.img` 和同名 `.json` 一起进 `out/persistent/`，`maint-session` 的 esp-final 要那份记录）。

装机与验收顺序（换集即作废旧 leg，按既有规矩）：`esp-write-round.ps1 -ESP ul41-touch0.img -Expect cbd00eca... -Tag ul41` →
`daily-checks.ps1 -Tag ul41a -Audio`（趁 09:00-22:00 窗口）→ `overnight-suite.ps1 -Prefix ul41`（`shutdown -r +1` / 控制台 `reset` / 过 ABL 三种冷启动
+ 两轮往返 + 途中带写入的硬复位）→ `acceptance-summary.ps1 -Prefix ul41 -Set ul41-touch0`。
写 ESP 之前 maint-session 自己先备份：NAS 集 `persistent-boot-20261130-185532-leluctsl`（GPT 主头、`boot_a`、以及会变成 37 号分区的 `linux_rootfs` 尾段），
`boot_a` 读回 `df6d5a18...` 与在装的 macOS 启动镜像一致。

## 四、还没闭的三件

1. 触摸方向要落地成实测：`/Users/Shared/axis2.html` 那一页把每次点按的 `x%/y%` 累积进 `localStorage`（重启不丢）并写进窗口标题，顶边、底边各点一次之后
   用 `osascript` 读标题就行；这一发要在 ul41 上读。`tooling/native/touch-axis-probe.ps1` 一次只留最后一笔，逼着人多问一句。
2. 设备内菜单这一条这套集满足不了：`ul41-touch0` 没有 `switcher`（`timeout 3`、默认 `macos`、无 actions），"在设备里选条目"得另开一轮加 `--switcher` 的集，不塞进这一轮。
3. 硅级 watchdog 咬那一发仍被 boot-arg 预算挡着（见交接里 15:2x / 15:4x 两条）；验收要求的硬复位腿是 PSCI 无 sync 那一发，`hard-reset-round.ps1 -Dirty` 现在就能跑。
