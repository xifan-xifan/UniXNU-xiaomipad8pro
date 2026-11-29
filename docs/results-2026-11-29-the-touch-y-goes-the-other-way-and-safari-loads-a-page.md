# 2026-11-29 ul24-touch：这台本机的触摸 Y 在原生 macOS 上要正向；Safari 开着页、Wi-Fi 走真流量

## 换了什么

装机 ESP 从 `ul23-pon.img` `affd1dab...` 换成 `ul24-touch.img` `d26867a22f1830bd2be2cec5e02f0ed5f8d45cc0f5e518b59a32a8a7c7c49d21`，
只多一条 `piano-touch-flip=0`。在 mac `~/Codex/piano-esp` 构（`build-k273-esp.py --base out/persistent/ul23-pon.json --entry macos --root-part linux_rootfs --arg piano-touch-flip=0`，
`--expect-seed b2583ea5 --expect-store-lba 117735999 --expect-store-part linux_data` 三闸门都过），scp 过来两边 SHA 相同。
逐文件比：`kernel.macho` `d4892e26…`、trust cache `12c24bc4…`、`scratch-data.img` `a1d64f60…`、两枚固件与 ul23 **逐字节相同**，
只有 `kernel.macho.adt`（`03353d98…`→`eec8b98e…`，命令行尾巴带的就是它）和 `unixnu.toml` 变；`store`/`seed`/`data_store`/`partition` 四段记录相等。

写全程没按键：COM5 发 `reset fastboot` 直接进 ABL（不用绕 Android），`maint-session.py --new-backup maint-boot map backup esp-final check maint-exit`
**exit=0**（12:59:42 起，13:07:33 完），备份集 `retained\backups\persistent-boot-20261129-130117-sjajjyxn\`（每张读回校验，
`linux_rootfs-tail-esp` 备份的正是上一块 `affd1dab…`）；写完 `post slot-retry-count:a 6`、`post slot-successful:a yes` —— dd 这条路不动 A/B 元数据。
日志 `logs\ul24-flash.log`，开机串口 `logs\usb-console\ul24-first-com.log`。

## 触摸方向：这台本机跟构建里那个常量的方向相反

构建里打的是 `PIANO_TOUCH_INVERT_Y=1`（11-27 那次机主报"左右对、上下反"之后加的编译期常量，见
`docs/results-2026-11-27-touch-serves-frames-and-no-password-change.md`），装机集上串口一直是 `orientation: flip X 0, Y 1`。
11-29 机主在装机集上又报同样的"上下反、左右没问题"，于是这一位在这条路上得取反方向。`piano-touch-flip` 是压过一切的一档
（`PianoTouch.cpp:202`、`TouchMatrix.h:chooseOrientation`），取 `0` 就是 X、Y 都不翻：

```
PianoTouch: start: ... threshold 200, flip 0 (none), poll 1 ms ...
PianoTouch: orientation: this unit's Y reversed by the build (PIANO_TOUCH_INVERT_Y=1): piano-touch-flip=auto takes it; an explicit piano-touch-flip still wins
PianoTouch: orientation: flip X 0, Y 0 (piano-touch-flip; panel BOE by gpio100), position linear over the matrix
```

同一次启动：`NativeRamBlock: Data store state 2 (resumed) ... seed b2583ea5 ... generation 4`（换 ESP 没动 Data 口）、
`piano-boot-guard: exec of launchd at 2 s` → `healthy after 180 s, restart reason normal`；写在上一次启动的 `ul24-pre.txt` `53d3019c…` 原样读回。
机主手感那一条要人摸玻璃才算闭环，工具替不了。

## 浏览器和网络：这两条第一次拿到"页真的开出来了"级别的说法

`tooling/native/safari-check.ps1`（新入库，判据照这次实测改的）：

| 测什么 | 读数 |
| --- | --- |
| 本机页 | `open file:///Users/Shared/safari-check.html` → 窗口标题 `UL24 SAFARI OK`（标题是页里 `<title>` 写的） |
| 联网页 | `open https://example.com/` → 窗口标题 `Example Domain`，`WebContent` 进程 3 个 |
| Safari 本体 | `pgrep -x Safari` 1，History/BookmarksSync/SearchHelper/SandboxBroker 全套都在 |
| 直接对 Safari 发 Apple 事件 | `-1712`（`with timeout` 包着也一样）→ 标题一律从 System Events 读，它会答 |
| Wi-Fi | `en0` `192.168.31.98/24` + 两个 autoconf v6 + 一个动态 v6；`en1` 是 USB 那张（`169.254.80.2`） |
| 默认路由 | `route -n get default` 网关 `192.168.31.1`；`ping -c 4` 4/4，均 6.98 ms |
| 真出口 | `curl http://connectivitycheck.gstatic.com/generate_204` → `code=204 time=0.114 s` |
| DNS | `dig apple.com A` → `17.253.144.10` |

串口上那阵 `join N ended ... a deauthentication` + 30 s 重连是 `piano-wifi-rejoin` 的梯子在工作，这一段实测期间链路是可用的；
关联反复断这件事还没根因，只是不影响这次读数。

## 工具的两条坑（都记进脚本注释了）

- osascript 不包 `with timeout` 会挂住整条 ssh（这次挂过 4 分钟没输出）；包上以后 8 s 就返回错误码。
- `Out-String` 会把远端输出整包攒到最后，探针脚本别用它，逐行 `Write-Output` 才看得见进度。