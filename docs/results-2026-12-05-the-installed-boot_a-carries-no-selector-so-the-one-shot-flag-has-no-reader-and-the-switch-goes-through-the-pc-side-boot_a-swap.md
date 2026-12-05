# 2026-12-05 19:1x 一次性切换位没有读者：装机 `boot_a` 里根本没有选择器，无人值守的双向切换得走电脑端换 boot_a

## 一、把三次"没消费"归到一处

`flag 0xa1: default macOS, next boot once: Android` 在 15:16、15:59、18:25 三次实测里都没被消费，16:0x 那一轮又证明 SDAM 那一格**运行时写得进去**（`machdep.piano_bootflag: 161 -> 0`，observer 通道独立读回）。写得进、没人读，剩下的解释只有一种：读它的那个东西不在这台机器的启动链里。

- 选择器活在 `boot_a` 的 kernel 字段里（`tooling/switch/pack-selector.py` 把它塞进 Android boot 镜像），菜单里那三个 `android` / `android-default` / `macos-default` 动作还要 FD 带 `firmware/patches/unixnu/0003` 且 ESP 用 `--switcher` 构建（`tooling/k273/build-k273-esp.py:74`）。
- 装机的 `boot_a` 一直是 `df6d5a18f27054e6…`（v6 持久 loader，只有 BootShim + FD）。`ul70-selector.img` 那一发在 `maint-session` 第 3 阶段被自己的 `--selector-r1` 硬门拒绝，**盘没写**（`HANDOFF.md` 2026-12-02 23:47）。当前 ESP 的构建记录里 `switcher = null`，菜单里没有那三个动作。
- 所以 `piano-bootflag-write=1` 在尾巴里、`sysctl` 也真写 SDAM，只是没有任何一跳会去读它。热启动不消费、硬复位也不消费，都是同一件事。

## 二、无人值守的双向切换走哪条路

电脑端换 `boot_a` 是这台机器**已经跑通过**的路（`docs/results-2026-11-28-two-way-switch-on-the-daily-set.md` 两轮往返、marker 逐字读回），而且它以前卡住的唯一一步"从 macOS 免按键到 ABL"现在由门补上了：装集带 `piano-reset-after=1200 piano-reset-to=bootloader`，到点自己落 ABL fastboot。于是每一腿都不需要手：

1. macOS → 等门自己咬（≤1200 s）→ ABL → `switch-round.ps1 -To android -AlreadyInFastboot`，写 Android `boot_a` `7c444a2d6aa930cd…`，`fastboot reboot` → HyperOS。
2. HyperOS → `adb reboot bootloader`（不需要按键）→ ABL → 写回 macOS `boot_a` `df6d5a18f27054e6…` → `fastboot reboot` → ESP 菜单默认条目起 macOS。

两枚镜像的 SHA-256 刚在本地逐字核对过（`out/persistent/boot-piano-macos-persistent-v6-sealed.img`、`retained/backups/persistent-boot-20261128-092655-v3k3hmv5/boot_a.img`），`userdata` / `super` / `metadata` / ESP 都不在这一腿的写入集合里。设备内菜单那条（选择器 + `--switcher` ESP + 0003 FD）仍是独立研究分支，没验之前不混进主线。

## 三、顺手钉住的两个继承坑

ESP 是从上一发 ESP 长出来的，`--arg` 加进去的词和 base 里原有的词都会一路继承，构建记录自己看不出哪条是当代批准过的：

- `piano-touch-inject=1` 是 ul114 为元素全屏那一轮 `--arg` 加进去的，之后每一发都带着它，日常线的触摸判词因此连续自作废；现在它在 `configs/daily-boot-args.json` 的 forbidden 里，构建记录直接被拒（`2a4374dd`）。
- `native-gop-display-damage=0` 是 ul123 去掉的，但 ul127 的 base 是 ul113（比 ul123 早），它跟着 base 回来了，`check-daily-args.py` 如实报 `MISSING native-gop-display-damage`。

判据固定成一句话：新集出图后与装机集**逐词 diff `/chosen` 尾巴**，只允许出现这一轮要点名的那几条。ul127 的 diff 就是 `only in ul125: piano-touch-inject=1`、`only in ul127: native-gop-display-damage=0`，加第二个 `--drop-arg` 之后两者皆空。
