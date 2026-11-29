# 2026-11-29 深夜：ul30-audio9 的验收轮：三发正常重启、两轮往返、一次跨写盘的硬复位，85 个标记全数读回

装机集 = ESP `ul30-audio9.img` `d87195f0…` + `boot_a` `df6d5a18…`（`piano-audio=9`、`smp=1`）。HyperOS `OS3.0.309.0.WPYCNXM` 保留。
本轮全部无人值守：没有按键、没有确认、没有新备份。

## 一、过的项

| 项目 | 证据 |
| --- | --- |
| 三次冷启动（`shutdown -r`，自己回来） | `ul30-cold1` 23:05:56、`ul30b-cold1` 23:28:47、`ul30b-cold2` 23:41:32 全部 `exit=0`；`ul30-cold1` 那发的串口里有 `piano-boot-guard: armed` → `exec of launchd` → `healthy` |
| 两轮 macOS↔HyperOS | `logs\ul30b-rounds.log`：`sw1-android` 23:44:04、`sw1-macos` 23:49:19、`sw2-android` 23:49:53、`sw2-macos` 23:55:08，`rounds done, failures=0`；去程 `df /data` = `/dev/block/dm-56 376G 13G 363G 4%` |
| Data 跨重启读回 | 23:57:24 桌面 `*.txt` 共 **85 个**，`ul30-pre/cold1/cold2/hard1`、`ul30b-cold1/cold2/sw1-macos/sw2-macos` 逐条对上，上一套的 `ul29-*`、`ul28-*` 也都还是原样 |
| 硬复位恢复（跨写盘） | `ul30-hard1`：串口 `reset` 后 5 s 掉线，**61 s 自己回到 macOS**（boot 23:56:16），复位时在写的 `/private/var/tmp/dirty.txt` 停在 `line 2043 1795967751`（最后一行就是复位那一秒），85 个标记无损 |

## 二、这一轮踩到并修掉的三个坑

1. **ABL 的 A/B 预算**（详见 `results-2026-11-29-abl-spends-a-slot-retry-on-every-macos-boot-and-then-refuses-the-slot.md`）：
   `ul30-cold2` 就是被它卡住的，23:19 读到 `retry:a=0` + `unbootable:a=yes`；`--set-active=a` 救回 7/no，
   并把兜底写进冷启动轮与硬复位轮（`f1a44f30`、`c18ad212`）。`ul30b-cold2` 23:28→23:41 那一发就是兜底自己在跑。
2. `acceptance-rounds.ps1` 把 `-SshPort` 也塞给 `switch-round.ps1`，四条切换腿 1 秒全灭（`NamedParameterNotFound`）；
   改成只递给声明了该参数的腿（`e78d5f91`）。
3. `hard-reset-round.ps1` 的 `-Expect` 从这层外壳传进去时引号会被吃进去，`MISMATCH got==want` 是**假警报**
   —— 上面表里那一行三个 md5 与期望逐个相同。数据没事，工具的参数解析要做成能容忍整串传入，记在这里。

## 三、没盖章的

- **单帧硬解与连续播放**（`piano-play-probe`）和音量的听感复查挪到白天：机主 23:51 定了安静时段，音频类实机测试只在
  09:00–22:00 做（见 HANDOFF）。ul29 上那两项的证据仍然有效，但不算在这套装机集上。
- Wi-Fi 真流量、`swap_wait` 速率、RTC `0078`、扬声器保护校准、设备内菜单 selectable，都还没在这套上跑。
- 22:28:42 那次自发重启仍然没原因（无 `.panic`）；本轮三次冷启动和一次硬复位都没复现。
