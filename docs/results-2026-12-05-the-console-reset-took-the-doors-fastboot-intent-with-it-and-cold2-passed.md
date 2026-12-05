# 2026-12-05 17:2x 串口 `reset fastboot` 在门集上丢了理由；cold2 拿下第一次冷启动

板：`7ccdd855`，装机集 `out/persistent/ul125-adcwatch-door.img`（`9eaef12e...`），`machdep.piano_boot_guard` = `deferred: piano-reset-after=1200 owns the watchdog and the restart reason`。

## 量到的

- 17:25:35 从 COM5 发 `reset fastboot`（`tooling/native/piano-console.ps1`，回显存 `logs/usb-console/park-exit-com5-1205.log`）。串口里只有 `machdep.piano_restart_started: SDAM restart reason 0x04 -> 0x00 (APID 586)` 与 `piano-restart-word: the restart begun at 1002366 ms (machdep.piano_restart_started) carries normal (0)`；`PianoDwc3.cpp:877` 的 `restart reason: bootloader (ABL fastboot after this reset)` 和 `:883` 的 `restarting` 都没出现。
- 重启停在 started，直到 1200 s 门自己咬：17:28:5x 端口消失，17:29:27 COM5/6/7 回来，17:32 ssh（2222）应答，`kern.boottime` = Sat Dec 5 01:29 本地。落回的是装机系统，不是 ABL。
- 读法：`patches/k27/0081` 让 `machdep.piano_restart_started` 一步做完 mark+claim，claim 取的是那一刻 SDAM 里的理由；`PianoDwc3.cpp:872` 先 mark、`:875` 才写 2，于是 claim 拿到的是 mark 自己清零后的 0（normal），门那份 `piano-reset-to=bootloader` 也一起被这个已 claim 的字锁掉。对比 16:58 那次门自己咬进 ABL，差别就在这一次 claim。
- 冷启动 cold2 17:37:18 PASS：`logs/manual-arr2acc-suite.log` 记 `marker 1182ec4c3a180dc28a2a13d5f7abe3cb read back, boot 1796463294 after 1796463168`。cold1 的 `NOT-STARTED`（`logs/manual-arr2acc-suite.log`，17:1x）后来被证明是假阴性：那一轮的抓取在触发之后才启动，关机行落在上一段日志里，而板子确实重启了（`logs/usb-console/manual-arr2acc-cold1-com.log` 302 273 B、17:17:12 还在写）。
- cold3 17:38:20 起在自己的抓取上 `Access to the port 'COM5' is denied`：只有 `-Resident` 的抓取会给 `piano-console.ps1` 写的 `.busy` 让路，先抓取后触发就把自己的端口占死了。
- sw1（17:38:51 -> android）、sw2（17:40:30 -> macos）各 exit=1，两条腿都靠串口 `reset fastboot` 进 ABL，撞的是上面第一条。
- dv1（17:41:05）运行时一次性位写得进：`flag 0xa1: default macOS, next boot once: Android`，marker `3dbd2a2b0360bafc3f8c7a799ed22b58`；随后 `GuardClear` 等 `restart reason normal` 等满 300 s，因为 deferred 的门整启动都不放手。

## 可用的免按键路径（本轮结论）

1. macOS->Android：运行时 `bootflag.sh once-android` 写一次性位，然后让门自己咬或让 `+1` 重启落 PSCI；选择器按一次性位落 HyperOS。
2. 进 ABL：**不发任何重启请求**，等 1200 s 门自己咬（16:58 实测进的是 ABL fastboot），`door-loop.ps1` 接手。
3. 只要 macOS 回来：串口 `reset`（cold2 实测 100 s 内落 PSCI 重启，约 17:33:1x 发、17:34:54 回来）。

## 工具改动

- `a4900fd3` `cold-boot-round.ps1`：抓取在触发之前启动。
- `c2793f0b` `capture-com.ps1` 任何抓取都为 `.busy` 让路；`cold-boot-round.ps1` 把触发回显写进 `<name>-trigger.txt`，判决同时读抓取日志和它。
- `device-switch-round.ps1` `GuardClear` 认 `deferred: piano-reset-after` 为已放手。

host：`tooling/native/tests/test-restart-evidence.ps1`、`tooling/native/tests/test-acceptance-verdict.ps1` 全绿；两处新顺序 built, to be run。
