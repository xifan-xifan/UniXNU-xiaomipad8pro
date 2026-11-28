# 2026-11-29 凌晨：装机 FD 里本来就有三个菜单动作；带切换动作的 ESP（ul19）已经打出来

装机集不变（`boot_a` macOS `df6d5a18...`、Android `7c444a2d...`、ESP `esp-mac-trial` `42eae0f9...`）。今晚没有刷写任何东西。

## 一、`--require-efi-map` 那条 FAIL 不属于切换器，所以不用重打 FD

板子上这颗 `boot_a`（v6-sealed）用的 FD 是 `cd43d32783abd8656a71ca32c93222af1bd1aff86f3587127c6a97f4db2941f9`
（3,145,728 B，mac-lan 的 `out/fd/piano-uefi-A-bundled.fd`，11-28 02:17 打的）。用我们自己的检查器逐项过：

```
PASS PianoBootFlag.h in the patch = firmware/selector/bootflag.h
PASS the three actions parsed / android = once-Android request / sources listed in the inf
PASS built FD contains menu dispatch for android / android-default / macos-default
PASS built FD contains RAM payload precedence
PASS built FD contains the extended DarwinBoot window
PASS built FD contains the extra-RAM handoff
FAIL built FD contains the EFI-map audit handoff
```

`piano-efi-map-audit` 这个标记是 16 GiB 内存归属审计那条线要的取证口
（`docs/drivers/ram16g-owners.md`：把 EFI 内存图抄进 `/chosen` 好离线分级），和板子上跑不跑得起来、
和菜单动作没关系。所以 **`docs/uefi-switch-y12t-rebase.md` 里那颗"替换 FD"（`873339e6...`）不是切换器的前置**：
装机 FD 已经有 0003 的三个动作。少这一步就少一次 FD 重建、少一次 boot_a 换芯，也少一次 RAM 窗口配对的风险。

## 二、封签过的 selector 候选通过打包器的签名检查

`out\persistent\boot-a-combined-ul18-sealed.img`（100,663,296 B，`624535ffcbb689403b296dffe7866f5834d41364040feb0a069bc329ae6e9cd2`，
基图 `45815d4b...`，selector `a93b1fa8...`，Android `7c444a2d...`，FD `cd43d327...`）在 mac-lan 上：

```
python3 tooling/switch/pack-selector.py out-android-boot_a.img \
  --check-signed out/switch/boot-a-combined-ul18-sealed.img --unsigned out/switch/boot-a-combined-ul18.img
PASS signed image matches the stock footer
```

（`pack-selector.py` 用 `os.O_NONBLOCK`，只能在 mac 上跑，Windows 上直接 `AttributeError`。）

## 三、把 A0 那道门的只读证据先取回来了

在跑着的 macOS 上（没改任何东西）：

- `sysctl -w machdep.piano_bootflag=1` → `sysctl: machdep.piano_bootflag=1: Operation not permitted`，
  写完再读仍是 `0`。默认关死的拒绝行为实测到位，这正是 `piano-bootflag-write=0` 那道门要的取证。
- `sysctl machdep.piano_sdam_survey` 给出 SID 0 / SDAM `0x7100` 的 `0x40..0xbf` 共 80 字节，
  `flag 0x49 = 00 (baseline)`：

```
40: 00 00 00 00 04 00 00 00 00 00 00 00 00 00 96 72
50: 00 00 00 00 00 00 00 00 01 00 48 07 5a 6c fa f1
60: 99 6b 00 00 00 00 00 01 00 00 00 00 00 00 00 00
70: 00 00 00 00 00 00 00 00 00 00 00 00 08 00 00 00
80: 0d 00 00 35 93 27 01 00 00 40 f3 20 01 00 00 00
90: c8 ea 00 00 00 00 00 00 00 00 00 00 00 00 00 00
a0..bf: 全 0
```

Android / ABL / 关机充电下同一字节的读数还缺，A0 不算收口，但 macOS 这一份已经是基线。

## 四、`build-k273-esp.py` 加了 `--switcher`，ul19 打出来了

以前两个 ESP 打包器只会写 `reset`/`shutdown`/`tools`，切换器的三个动作根本进不了菜单（y12t 文档里也点了这条）。
现在 `--switcher` 会追加 `android`（"Boot Android once"）、`android-default`、`macos-default` 三个 `type = "action"` 条目，
读回时再核对一遍 id/action，记录里多一个 `switcher` 段。`python3 -I tooling/persist/test-k273-only.py` 在 mac 上
**PASS: 0 failure(s)**，之后打的图：

```
esp-7ccdd855-k273-ul19.img  1,073,741,824 B  sha256 5cde1759b34bbbfe117d0a455b15df6ba6a3cd7b9719bef917c1dfd13940b6d9
entries ['macos', 'macos-diag', 'fastboot'] + switcher + actions
switcher {"entries": ["android", "android-default", "macos-default"], "bootflag_write": true, ...}
装载行 694 B；ADT 尾巴 492 B，末尾是 piano-bootflag-write=1；store 仍在 linux_data LBA 117735999-124027647（bound，seed b2583ea517732505）
```

同一个命令打第二次，图逐字节相同（`ul19`/`ul19b` 的 sha 一样，把多出来的那份删了）。`piano-bootflag-write=1`
落在 ADT 尾巴里，和其它 `piano-*` 一样经 k27 0066 的合并进 `kern.bootargs`，这条路径本机已经证过（驱动都吃到了）。

## 五、路上撞到的两条拒绝，都是有用信息

1. `--arg piano-usb-shell=1` 被 `boot_args.check_userland` 挡下：
   `pianousb-shell cannot read piano-usb-shell through kern.bootargs. rebuild the kernel collection with k27 0076.`
   —— 想要 boot+30 s 就有早期 USB shell，得先重建 kernel collection，这是另一条活，今晚放弃这个参数。
2. 存储口的自检要求 `data-store-lba=117998394`，和板子上真实的 `117735999` 不同：合并上游之后
   `common.py` 的 `DATA_LAST=124552186` 是上游那台机器的几何（它的 ESP 被挪进 linux_rootfs）。
   本机几何得由 unit profile 提供，`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json`
   （`data_last 124289791`、`esp_first 124289792` → 窗口正好 117735999）。以后凡是打 ESP / 跑写工具都要带上它。

## 六、下一步要落地的两件事，以及卡在哪

写 `boot_a`（换成 `624535ff...` 的 selector 图）和写 ESP（换成 `5cde1759...`）都走 ABL，
而从现在这块正在跑 macOS 的板子去 ABL，只有三条门：电源键+音量下（实体按键）、ESP 里 `fastboot` 条目（要按键选）、
Android 里的 `adb reboot bootloader`（得先在 Android）。macOS 侧没有可编程的门：UFS 只把 linux_rootfs / linux_data 暴露成
`disk0..disk5`，整个 LUN0 和 `misc` 都不在，所以没法从 macOS 直接 dd。
写计划见 `write-plan-2026-11-29-selector-boot-a-and-switcher-esp.md`；这次写完，以后 macOS→Android→ABL 全在软件里，不再需要按键。
