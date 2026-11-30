# 2026-11-30 晚：ul41-touch0 的验收腿全部落地，两处工具 bug 让它们本来就该早过

装机集 `ul41-touch0`（`out/persistent/ul41-touch0.img`，SHA-256 `cbd00eca3819682ad69966c40ce548d490165ee625d80496d91339ae5d665d60`，
相对 `ul39-120` 只把 `piano-touch-flip` 从 2 改成 0，种子 `b2583ea517732505`、store `linux_data` LBA 117735999 不变）。
验收表 `logs/ul41-acceptance.md`（23 行，`tooling/native/acceptance-summary.ps1 -Prefix ul41 -Set ul41-touch0` 生成）。

## 一、触摸 Y 翻回到正确档位，串口有实参

`logs/usb-console/ul41-cold1-com.log:5421`：

    PianoTouch: orientation: flip X 0, Y 0 (piano-touch-flip; panel BOE by gpio100), position linear over the matrix

同一发触摸校验比 `reads 454 checksum ok 454, bad 0`（门限 99 %，见 `docs/drivers/touch.md`）。机主"上下反、左右对"的来源是
装机集自己带的 `piano-touch-flip=2`，`ul35` 起一路继承，细节在上一份结果文档第一、三节。

## 二、验收腿的最终判决

| 腿 | 判决 | 出处 |
| --- | --- | --- |
| 首发写盘 + 标记一致 | 过 | `logs/ul41-flash.log` |
| 三次冷启动（`shutdown -r +1` / 控制台 `reset` / 过 ABL） | PASS x3 | `logs/ul41-suite.log:25,51,85` |
| 两轮双向切换 sw1/sw2 四条腿 | PASS x4 | 同文件 `:155,172,197,214` |
| 途中带写入的硬复位 | `DONE-HARDRESET`，回来 61 s，marker 7 个 0 失配 | `logs/ul41-hard1-hard.log` |
| 第三轮 sw3：两侧 marker 跨重启读回 | PASS | Android `logs/android-rounds/ul41-sw3-android.md:9` `intact: d008ec3aac4f1126c261477ded1f17b6`；macOS `logs/switch-rounds/1130-195629-to-macos-...` 之后 `20:03:27 ... markers-checked=1 mismatches=0` |
| HyperOS 仍是同一版 | `OS3.0.309.0.WPYCNXM`，`ro.product.model=25091RP04C`，`slot=_a` | 同上 `:4,6,7` |
| 日常腿（120 Hz、GPU、解码、连续播放、class A、触摸比） | 无 FAIL | `logs/ul41a-daily.log`、`ul41b`、`ul41c`、`ul41d` |

class A 这一发是两枚策略单元都 `PASS`（`piano-classa-policy: PASS disabled=on still-loaded=1 labels=9 policy=classa1`
与 `piano-passd-policy: PASS disabled=true loaded`，`logs/ul41d-daily.log`）。passd 的策略单元原先从没装过，`--check` 直接
`FAIL missing state directory`，补 `--install` 之后才有这条判决。

## 三、四个让验收腿假失败的工具问题

1. `switch-round.ps1:87` 用 `$d` 存 dirty 计数。PowerShell 变量名不分大小写，于是 `dirty=0` 那一发把仓库根 `$D` 冲成 `"0"`，
   离开 macOS 的那条腿于是去找 `0\tooling\native\piano-console.ps1`，`CommandNotFoundException` 之后 120 s 内等不到 ABL 而 FAIL
   （`logs/ul41-suite.log` 19:30:45 与 19:32:49 两条 `exit=1`）。改名 `$dirtyNow`（commit `61e4c689`），同一腿 19:34:16 `exit code 0 PASS`。
2. `daily-checks.ps1:104` 用 `ls` 判断板上探针在不在，而 `ls` 的报错文案里含被匹配的路径，缺失被读成存在，探针从没上过板；改成 `test -x`。
3. `daily-checks.ps1:116` 把 `cd /Users/Shared` 放在 `sudo -u piano sh -c` 里面，而 sh 在启动阶段就要 `getcwd`，继承来的 cwd 是
   root 的家目录，piano 读不到，于是每次先发两行 `shell-init: error retrieving current directory`。改成在外层 root shell 里 `cd`，
   `20:06:42` 那一发就只剩探针自己的判决 `presented cadence unavailable`（这一条是 `docs/drivers/presented-time.md` 的 HOLD，不是新问题）。
4. `acceptance-summary.ps1` 原先按文件名顺序取证据，于是同一腿最早那一发（常常是失败那一发）顶在表里。现在按日志文件时间倒序取，
   并且把 `logs/android-rounds/` 里的 `intact: <md5>` 也并进 Data read-back 那一行——这一行本来就该有 HyperOS 侧的读回。

## 四、如实记下的两个缺口

- `presented cadence`：探针在板上跑通（`/tmp/ft-ul41d.json` 524688 B），判决仍是 `presented cadence unavailable`，
  `presentedTime` 全零，属 `docs/drivers/presented-time.md` 的 HOLD（`same_frame` 拒绝占 97 %，有机主的"两图分析门"）。
- 音频仪表在 `20:0x` 那一发整机看不见：`sysctl -a | grep piano_audio` 只剩 `machdep.piano_audio_timing: 0`，
  `machdep.piano_audio_spk_state` / `_gain` / `_ledger` 全报 unknown oid，而 19:0x 那一发这三个都在（`ul41a` 的 ledger 从 1 走到 67）。
  `ioreg` 里 `PianoAudioDevice` 仍 registered/matched/active。这一发之后没串口可查（见第五条），原因未定，下一发 macOS 启动先看这三枚 oid 在不在；
  机主耳测的外放响度是另一条独立证据（"声音大了"），没被这条推翻。
- 顺带：常驻串口采集 19:01:47 打印 `yielding the ports to a foreground capture` 之后就没回来（`logs/usb-console/resident/com-1130-1836.log` 末行），
  所以 19:5x 那几发没有整发串口记录。已重开常驻采集（`tooling/native/capture-com.ps1 -Resident`，落到 `logs/usb-console/resident/com-1130-2009.log`）。

## 五、下一步（设备侧切换那一轮的材料已经齐）

`docs/write-plan-2026-11-29-selector-boot-a-and-switcher-esp.md` 的两件产物都在本机：

- `out/persistent/boot-a-combined-ul18-sealed.img` 100,663,296 B `624535ffcbb689403b296dffe7866f5834d41364040feb0a069bc329ae6e9cd2`
  （selector `a93b1fa8...` + Android `7c444a2d...` + UEFI 载荷 FD `cd43d327...`，`--check-signed --unsigned` 过）；
- 切换菜单的 ESP 不能用 ul19（那是 ul20-flip 之前的基线），本轮从 `ul41-touch0` 现打：
  `out/persistent/ul42-switch.img` 1,073,741,824 B `d44cb9c217819e756b34ec1c1ce737bdd88bb917e879fa5ebadfee4bff99c248`，
  构建机 `mac-lan:~/Codex/piano-esp` @`45ef4b3a`，命令
  `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul41-touch0.json --entry macos --root-part linux_rootfs --name ul42-switch --switcher --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`；
  构建记录里 `macos` 条目 700 B 逐字节不变，条目 `['macos','macos-diag','fastboot'] + switcher + actions`，
  `piano-bootflag-write=1` 本来就在 ADT 尾巴（`ul41-touch0.json` 的 `boot_args_split.tail`），所以这一发没动任何启动参数。
- 装机 FD `cd43d327...` 已含 0003 的三个菜单动作（上一轮结论），所以这一轮不碰 FD，也不碰 `xbl`/`abl`/`tz`/`hyp`/`vbmeta`/`dtbo`/`init_boot_a`/`vendor_boot_a`。
- 先按 `tooling/switch/run-selector-boot.ps1` 用 `fastboot boot` 跑一次合图（不写盘）看它落在哪一边，再按写计划持久写 `boot_a`。
