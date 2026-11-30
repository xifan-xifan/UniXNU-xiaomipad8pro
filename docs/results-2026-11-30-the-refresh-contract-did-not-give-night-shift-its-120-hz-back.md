# 2026-11-30 120 Hz 契约没能把夜览的那一半帧率要回来；`native-gop-display-120` 现在住进 ADT 尾串

两枚实验镜像都是装机集 **ul37-no-ns** `031b1acab8895a8679c2c83d8c9cd872685023f1b88135b36ae5d92d54642647` 的下游：
payload 一个没动，Data store 仍是 `b2583ea517732505`（`linux_data` LBA 117735999，generation 4，构建时 `--expect-*` 三条都验过），
`boot_a` 仍是 `df6d5a18…`，HyperOS 那侧一行没写。
`ul38-ns120.img` `d9e5e458dc932acd9fa28a896637c4d97988636a69fe7b0b6d33659ce9e2d1d5` 是无效轮（加了驱动不认的键名，见下节），
`ul38b-ns120.img` `2e029c45caa0ef84a8e1718115e3269e242cd84ac1daf71a6795873b41858fa0` 是有效轮（夜览 + 契约）。
两枚都各写一次 ESP、各启动一次，marker 读回一致（`logs/ul38-flash.log`、`logs/ul38b-flash.log`），
写回 ul37 的那一轮是 `logs/ul37final-flash.log`。

## 先纠正一个键名：`native-n` 是我自己的 grep 把输出改了名
`rg -rn "gop-display-120"` 里的 `-r n` 是"把命中文本替换成 n"（`-r` 是 `--replace`，不是递归），
于是 `package/NativeGopDisplay/NativeGopDisplay.cpp:833` 的真名 `native-gop-display-120` 在输出里成了 `native-n`，
`b84df51c` 照着这个串名字改了工具。源码、`GopRefresh.h`、`tests/gop_host.cpp`、`docs/drivers/native-gop-display.md:75`
四处的真名都是 `native-gop-display-120`，`602c9610` 把键名换回真名。
所以 ul38 那一轮 120 Hz 契约根本没开，它只证明了一件事：夜览切片开着的时候还是 60。

## 实测：契约在不在，夜览这条路径都是 60
| 装机集 | 相关参数 | 目标节拍 | p50 / p99 | `missed_vsync` | 提交 / GPU 完成 |
| --- | --- | --- | --- | --- | --- |
| ul37-no-ns（装机集） | 无 night-shift | **118.78 Hz** | **8.333 / 8.398 ms** | 74 | 7127 / 7127，0 错 |
| ul38-ns120（键名无效） | night-shift，契约未开 | 59.9945 Hz | 16.987 / 19.336 ms | 3600 | 3599 / 3599，0 错 |
| ul38b-ns120 | night-shift + `native-gop-display-120=1`（都在尾串） | 59.9333 Hz | 17.140 / 19.550 ms | 3605 | 3595 / 3595，0 错 |

同口径：`piano-frametime --fps 120 --seconds 60 --load 16` 在登录用户的 GUI 会话里跑（`launchctl asuser 501 sudo -u piano`），
ul38b 的原始 JSON 留在板上 `/tmp/ft-ul38b.json`。两轮都报 `capture invalid` 与 `presented cadence unavailable`
（`zero_presented_time` = 全部帧），所以读的是 `display_link_target` 一节，与 ul36/ul37 那篇的口径一致。
`mode.reported_hz` 两轮都是 120、`matches_preferred_fps` true，`display_min_refresh_interval_raw` 两轮都是 35791394
（32.32 定点的 1/120 s）——包括契约根本没开的那一轮，所以这个字段不能当契约已发布的凭据。

**已证的**：夜览切片一旦启用，presented 节拍就固定在 60，加不加契约都一样；GPU 侧没有掉帧、没有错误（0 错、全部完成），
掉的是节拍不是算力。**没证的**：`native-gop-display-120=1` 放在 ADT 尾串里到底有没有被读到——驱动唯一的凭据是串口那行
`refresh contract: 120 Hz ...`（`docs/drivers/native-gop-display.md:75`），而这几轮的开机串口一个字都没抓到（见最后一节）。
所以剩下的怀疑对象还是驱动本身：`NativeGopDisplay.cpp:1517-1531` 的空判（`vblIdleStops` 被 `fWaitingSwap` 顶着）
和 `:1546-1551` 的起表路径（起表没走 `goprefresh::nextDeadline`）。那是改驱动的一支：先跑
`package/NativeGopDisplay/tests/gop_host.cpp`，再出 RAM 图验一版，才谈装机集。

## 顺手把字节预算这件事结清
`docs/results-2026-11-29-the-install-set-is-ul25-quiet-and-the-console-was-eating-the-cpu.md` 记的"再加 25 B 就顶爆
`macos-diag`"这次算清楚了：`native-gop-display-120` 不在 `boot_args.movable_long` 的名单里，留在加载行会把整行推 25 B，
`piano-usb-net` 在 `macos-diag` 里落到 1023 裁剪之外（1034 对裁剪 1018），构建器逐字拒绝
`macos-diag: piano-usbnet-address cannot read piano-usb-net through kern.bootargs`。
把真名加进 `tooling/k273/build-k273-esp.py:split_line` 的 `extra_tail_keys`（`602c9610`）之后，
头段还是 700 字节（diag 748），`piano-usb-net` 在 macos / macos-diag 分别是 961 / 1009，两个条目都没有被遮挡的读取者；
`check-daily-args.py` 对 `ul38b-ns120.json` 判 PASS；`tooling/adt/test-boot-args-length.py`、`test-adt-readers.py` 全绿。
以后往尾串加显示参数不用再动头段，这条限制对 `piano-*` 之外的键（`native-*`）也解开了。

## 装机决定与串口这一课
装机集仍是 **ul37-no-ns**：日用要的是 120 Hz 的手感，夜览在这台单位上先缺席（macOS 里的夜览开关在 ul37 上是空操作）。
回滚链不变：`ul36-touch2.img` `5ace7009…` → `ul35-touch.img` `233dc609…` → `ul34c-nowb.img` `f9dcf04e…`。

串口：这三轮的 `logs/usb-console/ul3x-first-com.log` 全是 0 字节，`ul38b` 那轮留下的 `capture-com.ps1` 子进程
（`-Seconds 420`，08:15:59 起）过了期限还没退，攥着 COM5/COM6/COM7，把随后两轮 `esp-write-round.ps1` 的 phase 2
顶死在 `piano-console.ps1:16` 的 `Access to the path 'COM5' is denied`；手工结束该进程（PID 19972）后三个口立刻能用。
两件事要办：非 `-Resident` 的抓取要在 `Seconds + 宽限` 之后自我了断（`logs/usb-console/.busy` 里就记着 PID），
以及重启后端口重新枚举时抓取不能抱着一个已经死掉的句柄不放——冷启动那三轮的抓取是好的（`ul37-cold1/2/3-com.log` 各 ~1 MB），
只有这种"热"轮全哑，所以怀疑对象是后者。今晚的整机套件跑的是冷启动腿，不受这个影响。


## 但契约本身是有效的：ul39-120 把节拍格拉回 8.333 ms

写回 ul37 之后今早又测了四次（08:34、08:38、08:42，以及一次整机重启后的 08:44），ul37 全是
59.86–59.97 Hz、p50 16.88–18.78 ms：早上 06:4x 那组 118.78 Hz 复现不出来，`missed_vsync` 3600 上下、
串口 `period 10000 ms: 549 VBL ticks, 599 times the tick stopped`。也就是说没有契约的时候，
这台单位落在 120 格还是 60 格是不稳定的，早上那次是运气。

`ul39-120.img` `d5fa97b2e277eb71bab434074298cf9e4e2e90f29cc214851ad8a495bfdc5f99` = ul37 + `native-gop-display-120=1`
（进尾串，头段仍 700 字节，`check-daily-args` PASS），09:01 起来同一口径两次：

| 装机集 | 目标节拍 | p50 / p99 | `missed_vsync` | 备注 |
| --- | --- | --- | --- | --- |
| ul37-no-ns（今天） | 59.95 Hz | 16.88 ms（两个周期） | 3602 | 契约关 |
| **ul39-120** | **112.10 Hz** | **8.333 ms（一个周期）** | 474 | 契约开，GPU 0 错，`0 VBL ticks over 20 ms late` |

开机串口留下了契约已发布的直接凭据（这条也正是 `docs/drivers/native-gop-display.md:75` 说的那行）：

```
NativeGopDisplay: refresh contract: 120 Hz: timing element 120<<16, IOMFBDisplayRefresh published
  (min = max interval 0x2222222 32.32 s = 8333333 ns, 199999 mach ticks; step 0), VBL tick on ...
```

顺带证了工具那一步：`native-gop-display-120=1` 放在 ADT 尾串里，驱动的 `PE_parse_boot_argn` 读得到——
夜览参数一直在尾串里改变驱动行为，本来就是同一件事的证据。

## 2026-11-30 10:20 补：夜览那条链上又排除掉一个解释

趁平板不可见的时间读了一遍代码，想给"夜览一开就 59.9 Hz"找一个新的怀疑点：`NativeGopDisplay.cpp:953`
写的是 `fColorLog = (colorLog == 1 && !fExternal) || fDpuNightShift`，也就是开夜览会连带把颜色观察器打开。
第一反应是"观察器每帧取样把 120 Hz 拖死"，但读完 `set_matrix`（`:3481-3513`）和 `setBrightnessCorrection`
（`:3514-3525`）可以排除：两个都是事件驱动，窗口服务器改颜色矩阵时才进来，进来后只在哈希变化时打印，而且
`gopcolor::logged(changes)` 还做了限流，扫描线程上没有每帧开销。所以"观察器拖慢"不成立。

真正与夜览绑定的行为差异是另一件事：`set_matrix` 在 `!fColorLog` 时直接回 `kIOReturnUnsupported`（等于把颜色矩阵
请求原样交回图形家族），开了夜览才会走到 `nightShiftCall("PianoDpuNightShiftMatrix")`，由我们应答。也就是说
"夜览开"同时改变了谁在应答家族的彩色请求。下一支要验的是这个应答路径与 `IOMFBDisplayRefresh` 发布之间的相互作用，
不是观察器的开销；先跑 `package/NativeGopDisplay/tests/gop_vbl_nightshift_stress_host.cpp`（2026-11-30 10:20 在 mac 上
用 ASan+UBSan 跑通，输出 `VBL cadence: 512 relative and 2048 absolute ticks, 2475 skipped slots, 32 long-stall restarts`，
全绿），它没复现 60 Hz，所以怀疑点在家族应答语义而不是驱动内部的工作循环争用。
