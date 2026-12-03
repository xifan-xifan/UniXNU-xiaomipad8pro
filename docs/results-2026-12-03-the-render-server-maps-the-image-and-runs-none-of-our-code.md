# 2026-12-03 render server 把镜像映射进去了，但一行我们的代码都没跑

装机集：ESP `ul82-hold.img` `111e4d828c5f75186f8451dafc5d2ef5ce65a97712b33a96be6095173de03f0b`（只比 `ul81-hold.img` 换插件：0017 v5，
`NativeAdrenoMetal` `7fdff98d0302b0ccadf7856bb9ec9ea6db892120bf93fc01b0f957faf7881a84`，CDHash `134946dfe7dfa02df05f967b683597cd46c94109`），
`boot_a` 仍是 `df6d5a18`，store/seed 未动。v5 相对 v4 只改一件事实：`holdNote()` 打开失败不再永久记住，最多重试 60 次，
失败样本改投 `/Users/Shared/hold-open-fail-<prog>.txt`（开机 `/private/tmp` 会被清），并且镜像里加了 constructor canary，
任何一个进程只要加载了这个 image 就会先写一行 `loaded`。

## 量到的

- 换 bundle 后 `codesign` 在板上报 CDHash `134946df`，`lsof -p 158`（WindowServer）里
  `/Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal` 确实映射着，就是被换过的那份。
- 本轮 `/private/tmp/hold-*.txt` 七个：ControlCenter、CursorUIViewService、Finder、NotificationCenter、TextInputMenuAgent、
  TextInputSwitcher、com.apple.dock.extra，全部属主 `piano`，每个第一行都是 `open attempts=1`、第二行 `loaded`。
- **没有** `hold-WindowServer.txt`，`/Users/Shared/hold-open-fail-*` 一个都没有（重试 60 次 + 第二条路径都没留下东西），
  `machdep.piano_gpu_hold` 仍是 `6 connections, 0 tickets`。
- `/private/tmp` 与 `/Users/Shared` 都是 `drwxrwxrwt`，`sudo -u _windowserver touch` 两处都成功；统一日志里本轮 0 条
  WindowServer 相关的 deny。`launchctl procinfo 158` 只能回答 `sandboxed = probably`。

## 判决

"WindowServer 走到了 commit，只是打不开文件" 这一支被排除：真打不开会在 `/Users/Shared` 留下样本，而 constructor 连一次都没写。
剩下的解释只有一个——**WindowServer 里的 `-[NBCommandBuffer ...]` 不是这份 image 的代码**（`sample` 的符号名归属另一份实现，
或者这份 image 在 WindowServer 里被映射而未初始化）。`vmmap` 在这台机器上对 pid 158 只给 19 行、对写了 note 的 Finder 也给
0 命中，所以以前那条"vmmap 里只有一份"不算证据，别再引用它。

## 顺带查到的、更像是 60 Hz 的那一刀

cadence 腿要的是 `display-link target >= 110 Hz`（`daily-checks.ps1:299-311`），现在读 59.99 Hz 且 WindowServer 只有 1.9 % CPU。
本轮把源头挖到底：

- `ioreg` 里 display 服务发布 `"refresh-hz" = <3c000000>` = **60**，`IOMFBDisplayRefresh.displayRefreshStepMachTime = 0`；
  同一个 registry 里 `piano-dpu-refresh-hz = 120`，面板按 120 扫。
- `package/NativeGopDisplay/NativeGopDisplay.cpp:845` 取 `fRefreshHz = adtNumber(node, "refresh-hz", ...) : 60`，
  而 `docs/drivers/native-gop-display.md:74` 写明这个数就是"rate told to WindowServer and of the VBL timer"，
  §2 第 5 步又写明 swap 只在 VBL tick 上被编程。启动词里有 `native-gop-display-120=1`，**但没有 `native-gop-display-hz`**
  （`out/persistent/ul83-hz120.json` 的 `boot_args_split.tail` 尾部可查）。
- 所以 120 的 contract 与 60 的 tick 是矛盾的，而 `native-gop-display-120` 的说明里就有"publication 被拒就整体退回 60 Hz contract"
  这句话，与 `displayRefreshStepMachTime = 0` 对得上。

## 下一发

`ul83-hz120.img` `96e6a2314fffb39cda4d1398903e43c76b0c4edd3863ed229329aa4b9e837369` ＝ ul82 只加一个词 `native-gop-display-hz=120`。
读回三样：`refresh-hz` 属性、`IOMFBDisplayRefresh.displayRefreshStepMachTime` 是否非 0、cadence 腿的 target Hz。
hold 的代码留在镜像里不动，票数为 0 这件事另案（上面那条判决）。

## 另记一笔（人的判定）

机主在 ul81/ul82 这套上手测触摸"光标跟、方向对"（上下不反、左右不反）。`piano-touch-flip=2 piano-dpu-flip=4` 仍是 measured-good，
`esp-write-round.ps1` 的 FAIL-0c 闸门继续生效；本轮 ul83 的 tail 里这两个词原样保留。
