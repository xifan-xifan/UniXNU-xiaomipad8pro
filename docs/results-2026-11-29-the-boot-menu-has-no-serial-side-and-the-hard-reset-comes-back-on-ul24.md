# 2026-11-29 ESP 菜单在电脑这边没有入口；顺手拿到 ul24 上的一次硬复位恢复

## 为什么要一个进程既听又写

`tooling/native/capture-com.ps1` 和 `tooling/native/piano-console.ps1` 都要独占那块 CDC-ACM，谁先开谁赢
（13:24:59 那次是捕获进程占着 COM5，`piano-console.ps1` 报 `Access to the path 'COM5' is denied`，线根本没发出去）；
而板子一进 ABL，CDC 设备整个消失（`Could not find file 'COM5'`）。所以看开机菜单必须同一个进程先开住口、发出重启、
再一边重开一边读。这就是重写后的 `tooling/native/abl-menu-probe.ps1`，它照旧只发一个键、绝不替你选条目。

## 读数：ABL 阶段串口上什么都没有

`logs\usb-console\ul24-pon2-com.log`：

```
### 13:26:35.394 OPEN COM5 (open #1)
### 13:26:35.398 console sent 'reset'
### 13:26:35.482 | PianoA830: ...                     <- macOS 最后几行
（此后 28.8 s 没有任何字节，也没有 OPEN）
### 13:27:04.199 OPEN COM5 (open #2)
### 13:27:04.234 | Kernel boot args: debug=0x14e ...   <- 已经在新的 macOS 里
```

结论：**ESP/ABL 那个启动菜单（`timeout = 3`、`Press any key`）没有 USB 控制台**，`reset fastboot` 之后 ABL 也只剩 fastboot 这一个函数。
所以"设备内菜单"这一项在电脑这边没有可驱动的路，要验收只能机主在面板上按一次键；
同时它也不挡无人值守——`timeout=3` 数完自己走默认项，这里连着重演两次：13:19:57 `fastboot reboot` → 13:20:22 已在 macOS，
13:26:35 硬复位 → 13:27:04 已在 macOS，两次都没停在菜单上。

## 顺带拿到的一条：ul24 上的硬复位自己回来了

13:26:35 控制台发 `reset` 强制硬复位（`piano-boot-guard: SDAM restart reason 0x00 -> 0x04`、`armed: restart reason bootloader until healthy`），
掉线 29 s，13:27:04 回来：`flip 0 (none)` → `orientation: flip X 0, Y 0 (piano-touch-flip; panel BOE by gpio100)`、
`NativeRamBlock: Data store state 2 (resumed) ... seed b2583ea5 ... generation 4`、`exec of launchd at 2 s`。
桌面标记 48 个全部原样读回（`ul10-cold-1` 一路到 `ul24-pre` `53d3019c…`），这块 Data 口已经跟着换了六代 ESP 没动过。

## 两个工具坑（都改了）

- `abl-menu-probe.ps1` 第一版把 `select`、`timeout` 也当菜单横幅，结果 13:26:35.482 命中的是 macOS 自己的日志（`media: autoselect`）；
  横幅正则收紧成 `press any key|press a key to|boot menu|choose an entry|timeout: \d|select an entry`。
- 横幅那行日志的字符串插值写坏了（把 `' + $Banner + '` 原样打了出来），一并修掉。