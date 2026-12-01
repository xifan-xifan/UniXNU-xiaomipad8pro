# 2026-12-01 背光 hold 住了灯，面板还是黑的：灭屏是 NativeGopDisplay 关的

## 装机与写入证据（ul47-backlight）

`tooling/native/esp-write-round.ps1 -ESP ul47-backlight.img -Expect 42f09c84... -Tag ul47`（`logs/ul47-flash.log`）：
SHA-256 对上 `42f09c8423620107656b9d96f9c75fd2659a1568e0ce1f4dac8666d8703464d3`，daily-args 闸门 PASS，
写盘前 Data marker `PIANO-ul47-pre` md5 `77895d33442ffec92dcf82cfc7d228a5`，`maint-session exit=0` 后
`slot-retry-count:a = 5`、`slot-successful:a = yes` 与写前一致，首启后同一 marker 在另一块时钟上读回同一个 md5。
首发串口 `logs/usb-console/ul47-first-com.log` 950,543 B（这次不是 0 字节）。

## 幽灵熄屏确实来了，背光按设计不理它

```
PianoBacklight: start: piano-backlight=3 (control, display off held lit); boot level 45 % ...
PianoBacklight: stay-lit: WindowServer's off with the system awake will not darken the panel (piano-backlight-stay-lit=1)
NativeGopDisplay: display off
PianoBacklight: display power: system 1, WindowServer 0: off
PianoBacklight: display off ignored (piano-backlight-stay-lit=1): lit while the system is awake
```

## 但屏还是黑：亮屏与灭屏的 gop-shot 差一个数量级

装机轮 phase 5（`caffeinate -u` 之后）：`shot: source=flip ... 9270538 Dec 1 13:26`。
静止 115 s、不加任何唤醒断言再拍：`source=boot ... 89825`。
差在 `do_power_state_change_gated()`（package/NativeGopDisplay/NativeGopDisplay.cpp:1588）：
`on = systemPowerState && apiPowerState` 一假，就先把 `fPanelPower.request(false)` 发下去并 `publishDisplayPower(false)`，
DSI 链路与扫描输出先 down；背光只是 KTZ8866 的两路灯。所以在背光层 hold 的结果是灯亮着、面板黑——
`PianoBacklight` 的那条 note 排在 `NativeGopDisplay: display off` 之后，不是巧合，是顺序。

## 于是把 hold 提到 GOP 层（a859b086）

`gopcompose::stayLitHeld()`（package/NativeGopDisplay/GopPanelPower.h）判 `stayLit && system && !api`，
在同一个决策点把 `on` 拉回 true：面板电源请求、copy worker、VBL tick 与报给 WindowServer 的状态从此一致；
`systemPowerState`/`apiPowerState` 原样不动，真睡眠（system=0）照旧下去。拼写仍用 `piano-backlight=3`：
这一位 NativeGopDisplay 早就在解析（同一函数体 line 944 用它决定背光 callout），装机命令行一个字节都不多——
arg 预算已经顶满，加 `piano-backlight-stay-lit=1` 会把 `piano-usb-net` 推过 1023 的裁剪线，`macos-diag` 直接被
`tooling/adt/boot_args.py:check_userland` 拒（ul41-guardbite 同因流产）。
主机测：`gop_power_shot_model_host` 新增 `testStayLit`（idle off 不产生 blank/parkTouch/sleep 事件、灯与触摸保持，
系统睡眠仍走 blank→parkTouch→sleep 再唤醒），连同 `gop_host`（2501 checks, 0 failures）在 mac 上跑过。
装机与实机亮屏证据由 ul48 那轮补，见 `docs/results-2026-12-01-*` 的下一篇。

## 记账用的两条杂项

- 构建机复位：`mac-lan:~/Codex/upstream-tip` 之前停在本地 `2b2f6753` 加未提交的 PianoBacklight 改动（整文件 CRLF 差异把
  `git diff` 撑成 1557 行）。三个文件去掉 CR 后的 sha256 与我们已推送的 `b3816e82`+`791ee943` 内容逐字节相同
  （`eae34050…`、`1ef30031…`、`3683ca0b…`），所以直接丢弃工作副本、`git checkout -B codex-ul48 fork/main` 到 `a859b086`，
  ul48 的 KC 从这一个提交构建。
- Windows 侧 `out/k27/kc-ul47-backlight.bin` 原是 12:53 的旧产物（`d4378ec5…`），与入包的 `5edaaa9f…` 不等；已按 mac 上
  13:06 的产物重取覆盖，尺寸同为 115,130,368 B。

## 10:02 那次失联到现在还没归因

`logs/usb-console/resident/com-1201-0902.log`：10:01:33 还是 `alive: 3 port(s) open, 95717 byte(s)`，
10:02 起三个 COM 口从"访问被拒绝"变成不存在，10:25 仍是 `alive: 0 port(s) open, 0 byte(s)`，10:30:34 回到 `3 port(s) open`。
端口消失是 USB 侧的 gadget 没了，同一时间窗 LAN 上的 ssh 也不通，所以是整机失联，不是采集脚本单侧的问题。
未归因；ul48 的整夜套件会把这段的采样密度留在 `logs/usb-console/resident/` 里继续比对。