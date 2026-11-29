# 2026-11-29 下午(3)：装机集换成 ul25-quiet，串口日志量就是"进去太卡"的大头

装机集 = ESP `out/persistent/ul25-quiet.img`（`372a4f5b4c78eb99ca4db0606dc73bf3ea24b866b10545a7819aa2a80424bc96`）+ `boot_a`
`out/persistent/boot-piano-macos-persistent-v6-sealed.img`（`df6d5a18…`，本轮没动）。HyperOS `OS3.0.309.0.WPYCNXM` 原样保留。

## 一、ul25-quiet 相对 ul23-pon 基线只改三条命令行参数

在 mac 的 `~/Codex/piano-esp` 上出图（Windows 只负责刷）：

```
PIANO_UNIT_PROFILE=$PWD/out/unit-profile/piano-7ccdd855-shim.json \
python3 tooling/k273/build-k273-esp.py --base out/persistent/ul23-pon.json --entry macos --name ul25-quiet \
  --root-part linux_rootfs --expect-store-lba 117735999 \
  --arg piano-touch-flip=2 --arg piano-wifi-l8status=600000 --arg piano-thermal-adc-s=30
```

三条都落在 split 的 tail 里（tail 640 B），`piano-pon-history=1` 保留。踩过的两道门记清楚，下次别重复试：

- **不带 `PIANO_UNIT_PROFILE` 直接拒**：`a Data store on linux_data needs data-store-lba=117998394 … not 117735999`。`common.py` 的 `DATA_LAST=124552186` 是参考机的布局，本机 `data_last=124289791`，
  `store_first(124289791, 6291649) = 117735999` 才对得上。照参考布局写会把 store 窗口盖到 ESP 上。
- **不带 `--root-part linux_rootfs` 直接拒**：`entries that would use linux_rootfs`（`unsafe_entry` 认的就是这条线名着 linux_rootfs）。
- **想再加 `native-gop-display-120=1`（25 B）就顶爆 `macos-diag`**：`piano-usbnet-address cannot read piano-usb-net through kern.bootargs`。
  `piano-usb-net` 被挤到 legacy clip 之后，而 `staged_readers()` 要 `PIANO_BOOTARGS_LIVE_DIR` 指着一个带 `userland-update.tar`+`live.json` 的目录才算"读得到"，本机没有这个目录。
  `--diag-reset-after 0` 不解决；`--drop-arg piano-gpu-delay` 能过，但那是测试里 daily `DRIVERS` 集合的一项，不该为省字节动它。所以这条留到下一块 ESP 单独验。

## 二、触摸：`piano-touch-flip=0` 当时是把正确的方向反向压掉了

开机串口两条一起看才说明白：

```
PianoTouch: orientation: this unit's Y reversed by the build (PIANO_TOUCH_INVERT_Y=1): piano-touch-flip=auto takes it; an explicit piano-touch-flip still wins
PianoTouch: orientation: flip X 0, Y 1 (piano-touch-flip; panel BOE by gpio100), position linear over the matrix
```

构建里本来就带 `PIANO_TOUCH_INVERT_Y=1`，ul24 用 `piano-touch-flip=0` 把它显式压成不翻；机主报"单指上下反、左右对"正是被压掉之后的现象。
ul25 显式 `piano-touch-flip=2`（bit 1 = Y），上板读数就是 `flip X 0, Y 1`，和构建本意一致。手感确认仍欠（见文末）。

## 三、装机集上量到的前后差

`fastboot reboot` 进 macOS 后，稳定态：

| 量 | ul24（`piano-wifi=8` 默认 `l8status=5000`、`thermal-adc-s=5`） | ul25-quiet |
| --- | --- | --- |
| 串口行数 | 5672 行 / 75 s = 75.6 行每秒 | 4369 行 / 95 s = 46 行每秒 |
| `PianoWifi: level 8 while associated` | 564 行 / 75 s | 0 行（`piano-wifi-l8status=600000`） |
| WindowServer 累计 CPU | 23 min 时 9:49，CSW 5 849 580 | 8 min 时 0:07.60，CSW 226 617 |
| `top` CPU（第二采样） | 10 % user / 90 % sys / **0 % idle** | 3 % user / 6 % sys / **91 % idle** |
| load1 | boot+21 min 仍 103～122 | boot+8 min 12.2，boot+9 min 4.48 |

`top -l 1` 的采样是从开机累计的，`CPU usage: … 0.0% idle` 那一行必须用第二采样或 `iostat` 的 `us sy id` 核对，否则会把已经空闲的机器读成满载——ul24 那几次"整机 90 % 系统态"是两回事叠在一起，
真实的持续性开销在日志/控制台这条路上：驱动按 5 s 一拍往串口写整段遥测，`logd` 和控制台线程把系统态时间吃光。

## 四、还欠

触摸方向的手感；音频真出声；亮度肉眼变暗；设备内 ABL 菜单按键（电脑侧无入口已证）。4K HEVC 仍卡在 `package/include/PianoVideoCodec.h:10` 的 1080p/level120 准入加 684 MiB 额外内存资格链。
另一条实测：`fastboot reboot` 回 macOS 后 `169.254.80.2` 会有几分钟不应（Windows 侧网卡 Up 但只拿到 APIPA），冷启动没这个问题。
