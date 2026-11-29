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


## 四、半夜补的两项（都不发声）

**Wi-Fi 真流量，ul30 上过**（00:09-00:10，boot 00:00:12）：网关 `192.168.31.1` 4/4，avg 6.03 ms；
`captive.apple.com/hotspot-detect.html` 200 用 0.042 s；`1.1.1.1` 3/3（193 ms）；`machdep.piano_wifi_link_drop` 0；
en0 还拿到两个公网 IPv6（SLAAC 正常）。`wifi-verify.ps1 -Marker ul30-wifi1` exit=0，
标记 `718bf322441091e25eb02c6e0809e3c4`，日志 `logs\wifi-rounds\ul30-wifi1.md`。这台 dig 不认 `+time`，域名解析那一条改用别的办法记。

**喇叭校准拉回来一半**（`tooling/audio/pull-spk-calibration.ps1`，00:05，Android `BP2A.250605.031.A3` / `25091RP04C`）：

- `/odm/etc/acdbdata/Mi/Mi_acdb_cal.acdb` 拉到并解出 `spk-prot.bin`：6780 B、27 个参数
  （子图 `0xb0000002` 15 个 / 6352 B，`0xb00000d5` 12 个 / 86 B），SHA-256 `273d8650efea0fbe3922977de8821a0975c585fc5152e67ae1b28121b87e9610`，
  1 个参数超出常规范围（脚本标了 out of band，构建前先看它）。要放到构建机的 `private/audio/`。
- `fsalgo_rdc.bin`（本机四只喇叭的 Re25）**没拿到**：`/persist` 在未 root 的 Android 里是 `Permission denied`
  （`/mnt/vendor/persist` 同样拒绝），只有 `/dev/block/by-name/persist -> /dev/block/sdf7` 看得见。
  走法写清楚，别再试 adb 侧的路径：用 root 的维护镜像把 `persist` 整分区 `receive` 到主机（`maint-session.py` 的
  `receive(dev, skip, count, bs, dests)` 就是干这个的），再在主机上挂载取文件。
  两份都齐之前，功放上限保持 231，不要为了响一点去动 243。

顺带：这一晚在 ul30 上多跑了一趟 macOS→HyperOS→macOS（`ul30-cal-android` / `ul30-cal-macos`，
回程 `markers-checked=1 mismatches=0`，`ul30-hard1.txt` `2c5e3b97…` intact），所以切换验收是两轮整 + 一轮附加。
