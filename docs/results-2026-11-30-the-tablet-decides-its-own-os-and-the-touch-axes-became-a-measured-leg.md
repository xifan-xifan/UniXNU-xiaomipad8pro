# 2026-11-30 ul42：切换的决定权回到平板手上，触摸方向从「读参数」改成「量手指」

装机集：**boot_a** = selector 合图 `out/persistent/boot-a-combined-ul18-sealed.img`
（sha256 `624535ffcbb689403b296dffe7866f5834d41364040feb0a069bc329ae6e9cd2`），
**ESP** = `out/persistent/ul42-switch.img`（`d44cb9c2…`，种子 `b2583ea517732505`，store `linux_data` LBA 117735999）。
HyperOS 仍是 `OS3.0.309.0.WPYCNXM`，槽 `_a`。

## 1. 设备内切换为什么一直「没到 selector」

20:58 那一发报 `FAIL: HyperOS did not come up, the flag did not reach the selector`。查下来是三件事叠在一起，
每一件单独都够让这条腿过不去：

1. **boot guard 在开机 180 s 内把 PMIC 复位原因钉在 bootloader。** `logs/ul42-first-boot-com.log:68-69`：
   `piano-boot-guard: SDAM restart reason 0x00 -> 0x04`、`… else a PSCI reset into ABL fastboot`。
   `docs/boot-guard.md:38` 写明了 ABL 的规矩：复位原因说 bootloader 就进 fastboot，否则 ABL 才去引导装好的系统。
   那一发 macOS 是 20:49:35 起的，20:51:07 就重启，只活了 92 s，所以 `shutdown -r` 直接落到 ABL fastboot，
   selector 根本没跑，`flag 0xa1` 一次都没被消费。
   **修法**：`tooling/native/device-switch-round.ps1` 重启前先等 guard 交还复位原因
   （`sysctl machdep.piano_boot_guard` 出现 `restart reason normal`），并且当板子落在 fastboot 时明确报出来、
   顺手 `fastboot reboot` 自愈，不把板子撂在那儿。
2. **`AdbText` 用 `Str` 把 `adb devices` 拼成一行。** `(?m)^<serial>\s+device` 需要行首，而 `Str` 用空格拼接把行首抹掉了
   （本机实测：`TEXT=[List of devices attached 7ccdd855<TAB>device ]` → `MATCH=False`），HyperOS 起来了也看不见。
   树里别的回合都是 `| Out-String`，这条是 11-30 新写脚本时抄错的。
3. **`switch-round.ps1` 的镜像 pin 是硬编码的。** `PIANO_MACOS_BOOT_A` 换了镜像，pin 还指着 `df6d5a18…`，
   于是 21:46 两发 to-macos 都在把板子送进 ABL 之后 `ABORT: sha256 does not match the pin`。
   **修法**：`PIANO_MACOS_BOOT_A_SHA256` 跟着镜像走，缺 pin 时在驱动板子之前就不干。

三个修法各自提交：`e0d89626`、`4220f6ea`、`f2709c67`。

## 2. 设备内切换（不碰电脑、不按键）两轮全过

每轮两侧各写一枚标记，跨系统读回。日志 `logs/device-switch-ul42-*.log`。

| 腿 | 时间 | 结果 |
|---|---|---|
| HyperOS → macOS | 21:13:25 → 21:14:54 | macOS 回来，`flag` 归 0 |
| macOS → HyperOS | 21:16:52 → 21:17:28 | `boot_completed=1`，`ul42-dv2-android` 读回 `2cbfbb59…` |
| HyperOS → macOS | 21:18:15 → 21:19:33 | macOS 侧 `ul42-dv2-macos` 读回 `2333047e…` |
| macOS → HyperOS | 21:21:41 → 21:22:21 | `ul42-dv3-android` 读回 `13ebe9fa…` |
| HyperOS → macOS | 21:22:58 → 21:24:16 | `ul42-dv4-macos` 读回 `7b35fa53…` |

guard 那一行现在是被量到的：`21:21:41 | guard: healthy; restart reason normal; health at 180 s (decided at 180 s)`，
重启前标记仍是 `flag 0xa1`，之后被 selector 消费掉。

## 3. ul42 其余验收腿

- **三次冷启动**（`ul42colds`）：cold1 shutdown、cold2 console、cold3 ABL，各自 `PASS` + 标记读回 + `healthy` 串口证据。
- **写盘中途 PMIC 硬复位**（`ul42hard-hard1`）：`DONE-HARDRESET`，回来 `restart reason: 0`，27 枚标记逐个读回，写入线到 2081。
- **电脑侧切换两轮四腿**（`ul42sw2`）：sw1/sw2 × {android,macos} 全 `exit=0`；装机集镜像按 `624535ff…` 校验后回写，
  没被冲成普通 macOS 镜像。
- **日用仪表**（`ul42b`、`ul42c`）：120.03 Hz、clean-skip `skip 819 failed 0`、触摸帧 8823、GPU 在转、
  Data `state 2 seed=b2583ea5 generation=4`、单帧硬解出帧、Wi-Fi 有网关、电池充电中。
- 汇总：`tooling/native/acceptance-summary.ps1 -Prefix ul42,ul42a,ul42b,ul42c,ul42colds,ul42hard,ul42sw2 -Set ul42-switch`。
  `-Prefix` 现在能吃一串前缀，因为一条装机集的记录本来就横跨好几组腿。

## 4. 触摸上下又反了：把「方向」变成量出来的腿

机主报「上下反、左右对」。先查配置：每次开机串口都是 `PianoTouch: orientation: flip X 0, Y 0`，
live 侧 `ioreg` 里 `piano-touch-flip=0`，`display-rotation = 00000000`。也就是说 ul41（机主手指确认过方向对的那版）
和 ul42 在参数上没差别——**串口那行只说驱动器被告知了什么，不说玻璃和画面对不对得上**，
过去三轮装机集都是靠这行给自己发合格证。

所以把校验改成量的：

- `tooling/native/touch-axis-probe.ps1 -Judge`：桌面上开一页把指针坐标写进窗口标题（`AX xNN yNN`，按窗口百分比，
  不假设分辨率），采样期内手指先点靠**上**边、再点靠**下**边（`-Axis lr` 换成左/右）。按静默分段认出两次点击，
  两点沿 y（或 x）相差不到 15 个百分点判 `inconclusive`，否则直接判 `normal` / `reversed`，
  写 `logs/touch-axis-<tag>.json` 和 `logs/touch-axis-latest.json`，退出码 0/1/2。
- `tooling/native/daily-checks.ps1` 多了 `touch flip configured:` 和 `touch axis measured:` 两行：
  前者是参数，后者是量到的结论加时间戳，量到 `reversed` 就写 `touch axis: FAIL`。
- `tooling/native/acceptance-summary.ps1` 多了 `touch axes match the picture` 一行，只认量出来的结论；
  顺手把那组「其实没跑」的腿从 `evidence` 改成 `not run`（`-Audio` 没给、安静时段跳过都算没跑）。提交 `d1837221`。

**还没量。** 这条腿要手指，量一次就知道到底是触摸映射反了还是画面反了——现在这两种情况在日志里长得一模一样，
分不清就不该动手改 `piano-touch-flip`。

## 5. 还欠

- 触摸方向的实测判定（等机主点两下，见上）。
- 连续播放 + 音频：安静时段（22:00 以后）不做，白天 09:00–22:00 补 `daily-checks -Audio` 和 `piano-play-probe`。
- 音量档位、连续播放听感、开机菜单肉眼、`presented cadence unavailable`（`docs/drivers/presented-time.md` 的 HOLD）。
- `logs/ul42-acceptance.md` 里 `OPEN` 的两行就是上面这两条。
