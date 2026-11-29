# 2026-11-30 凌晨：ul35-touch 把整条无人值守验收跑绿了（三次冷启动、两轮 macOS↔HyperOS、跨写盘硬复位）

装机集 `out/persistent/ul35-touch.img` `233dc609b3770a71cd1dbb77157cb8ed0f585722d6a1fb521c5bf61708d2547f`
（内核集合 `2d239a7d0fe4ea41db519e6e888068087b5b3c67ff1c9f4e49075089e18c4dfa`，命令行多一条 `piano-touch-flip=2`），
`boot_a` 始终是 macOS 密封镜像 `df6d5a18f27054e69a394810e2b4d3452818d428cbed8795ea0b11641c5b1f30`，
Android 侧 `7c444a2d6aa930cd79e2d48c569f6c891fbaff054c63fc85c3a57fb61c660ac2`，Data 种子 `b2583ea5`、store `linux_data` LBA 117735999。

命令：`tooling/native/overnight-suite.ps1 -Prefix ul35 -Board 192.168.31.98`，日志 `logs/ul35-suite.log`，
04:23:13 起、04:48:06 结束，`suite done, failures=0`。

## 三条不同的重启路径

| 轮次 | 触发方式 | 结果 |
| --- | --- | --- |
| cold1 | macOS 内 `shutdown -r +1`（用户会做的那条） | 04:24:14 触发，04:27:18 `healthy after 180 s, restart reason normal`，写前标记 `ed50bf3a28329ad2d1cc44503485fa77` 原样读回 |
| cold2 | 控制台 `reset`（COM5） | 04:27:22 触发，04:30:46 PASS，标记 `44d18da3b646f293580f757de6563013` 读回 |
| cold3 | 经 ABL：控制台 `reset fastboot` 再 `fastboot reboot` | 04:30:50 进 ABL，04:31:21 起新内核，04:34:23 PASS |

三次都确认 `machdep.piano_data_io` 是 `write_back=0`、`state=2 (resumed)`、种子 `b2583ea5` 没变——写回保持 opt-in 之后没有再出现"暗板几分钟"。

## 两轮双向切换（每轮都写标记、都核对 HyperOS 身份）

- sw1→Android：04:34:35 在 ABL 时 A/B 是 `successful=no retry=1`；刷 `boot_a` 后 04:35:02 `boot_completed=1`、
  `ro.build.version.incremental=OS3.0.309.0.WPYCNXM`、`ro.product.model=25091RP04C`、`ro.boot.slot_suffix=_a`，
  `/data/local/tmp/ul35-sw1-android.txt` 写入后 md5 `dc92b29a7133eb237b3d5624d1cb036c` 现场校验通过。
- 04:35:14 回到 macOS 之前 A/B 已经是 `successful=yes retry=6`，成功位与重试次数按预期自己复原。
- sw1→macOS：刷回 `df6d5a18…`，04:40:18 读到 boot `{1795984540}`（04:35:40）与新标记 `dc3976244b2bb70873c1524412ab69f3`。
- sw2 两段同样 exit=0（04:40:54 / 04:46:10，macOS 侧新标记 `1f1ea85d79043653f2d5dd8157bee085`）。
  日志明细在 `logs/switch-rounds/` 与 `logs/android-rounds/`。

## 跨写盘的 PMIC 硬复位

`tooling/native/hard-reset-round.ps1 -Marker ul35-hard1 -Dirty`（04:46:10→04:48:06，`logs/ul35-hard1-hard.log`）：
复位时 Data 卷上有一个写者正在追加（复位后停在第 2087 行，最后一条 `1795985194`）；macOS 在复位后 61 s 回来，
`restart reason: 0`，cold1/cold2/cold3 三个标记的 md5 逐一读回一致，段落以 `DONE-HARDRESET` 结束。

## 仍未过的一栏：触摸校验率，以及"新坏帧分类为什么一条都没打出来"

`logs/usb-console/ul35-first-com.log` 的 326 s 统计是 `reads 5416`、`checksum ok 4172 / bad 1242 / inconsistent 2`
（77 %，门限 99 %）、`counter gaps 1047`。上游 `15143ece` 加的分类字段（`reread`、`bad on edge/level/blind`、
`first-diff front/middle/tail/no-whole`）在控制台一条都没出现：`PianoTouch::note` 的行缓冲是 400 字符
（`package/PianoTouch/PianoTouch.cpp:286`），而统计行恰好被打印到第 400 个字符为止，字段全被 `vsnprintf` 截在缓冲外。
把它们拆成独立的第二行之后（提交 `9caa0866`），mac 上的 PianoTouch 与 PianoIrq 主机测试都 PASS。

## 下一套（ul36）的门禁数字

内核集合 `out/k27/kc-ul36-touch2.bin` `47f1b1a688bff333fa95ffd8b78296204fbdf99c6d3783b4916dadfeaf5b68dc` 相对 `ul35` 的集合：
符号表 3697 条完全同名，2697 条地址不变、981 条统一位移 `-48`、其余 19 条的不规则位移全在 PianoTouch 自己的区间内
（PianoTouch 变小 48 字节，后面所有 kext 整体平移），符合 `docs/kc-space.md` 的"差异必须限制在被改 kext 内"。
另外逐条确认没有被静默换输入：NativeUfs 的 `authenticatesVolume`、`signedVolumeUuid`、`configureVerification`、
`_boot_progress_poll`、`_native_ufs_block_authenticates` 五个符号都在；两枚触摸固件都是 245,760 B 的真镜像
（`out/native-kexts/PianoTouch/gen/PianoTouchFirmware.c` 里两条 `incbin`，不是 `.quad 0` 桩）。
