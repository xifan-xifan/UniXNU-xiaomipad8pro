# 2026-11-29 装机集上三次 macOS 启动之后 `slot-successful:a` 还是 yes，retry 也不再往下掉

## 要回答的那一条

HANDOFF 一直记着：这条 macOS 启动路上没人把槽 A 标 successful，所以三次 macOS 冷启动把
`slot-retry-count:a` 从 6 吃到 3，`slot-successful:a` 停在 no；retry 掉到 0 以后 ABL 怎么做没实测（也别故意去测）。
写 boot_a 的 GPT 属性位 54（`slot-success-crc`）是唯一把 successful 真标上的办法，但标完能不能扛过一次 macOS 启动，
之前只有"刷完立刻读"这一条证据。这次把它跑成"标上以后连看三次"。

## 怎么读的

`slot-success-crc` 在今天中午那次维护会话里写的：`WRITE lun4-gpt-backup-header-bit54 -> /dev/sde at block 378879 of 4096 bytes`，
先备份后写、两份 GPT 一致才落笔，备份集 `retained\backups\persistent-boot-20261129-*`（LUN 4 GPT 前后各一份）。
读用新入库的 `tooling/native/slot-hold-check.ps1`：板上 `echo up` 确认在 macOS → COM5 发 `reset fastboot` 进 ABL →
`fastboot getvar` 读三条 → `fastboot reboot` 回 macOS，一轮不碰盘（除了往桌面写一个标记）。日志
`logs\slot-hold-20261129-125129.log`。

## 读到的

| ABL 读数的主机钟 | 之前那次 macOS 启动 | slot-successful:a | slot-unbootable:a | slot-retry-count:a |
| --- | --- | --- | --- | --- |
| 12:35:13 | 标 bit 54 之后、还没起过 macOS | yes | no | 6 |
| 12:43:45 | 约 12:37–12:43 那次（`reset` 之后自己回 macOS） | yes | no | 6 |
| 12:51:39 | `kern.boottime 1795927449`（12:44:09） | yes | no | 6 |
| 12:55:46 | 约 12:52 那次（板钟还没同步，boottime 显示 11-25） | yes | no | 6 |

三次 macOS 启动，`successful` 一直是 yes，`retry-count` 一直是 6 —— 同一块 ESP、同一个 boot_a，中间只有 ABL 的
`reset fastboot` 和 `fastboot reboot`。对照之前那三次冷启动把 retry 从 6 吃到 3，差别就是这一位。

## 作废与确认

- 确认：`slot-success-crc` 写的 bit 54 跨原生 macOS 启动保持，不需要每次启动再标一次，retry 预算不再被 macOS 这条路吃掉。
- 作废：`fastboot --set-active=a` 只是把 retry 抬回去（实测 5→7），`successful` 仍是 no —— 它替代不了 bit 54（今天 12:12 那次已经试过，这里再记一次结论）。
- 仍未测、也不打算测：retry 掉到 0 时 ABL 的行为。现在这条路不吃预算，那条边界已经没有日常风险。

## 顺手记的两个工具坑

- 这台机器的 `ssh` 告警走 stderr，`2>&1` 会把它们混进标记正文，`Get-FileHash` 在这台不解析；新脚本统一
  `-o LogLevel=ERROR` 加 `-o ServerAliveInterval=5 -o ServerAliveCountMax=3`，输出项逐个转字符串再拼，别用 `Out-String` 整包（否则 fastboot 走 stderr 的那几行会变成 `NativeCommandError` 糊满日志）。
- 板子上（Darwin）的 `tr` 不接受 `tr "\n" " "` 这种经 ssh 传过去的写法，会打 usage；跨启动读标记就直接 `md5 <目录>/*.txt`，让主机侧折叠空白。