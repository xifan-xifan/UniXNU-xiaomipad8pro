# 2026-11-29 ul22-ps：电量出来了，音频、连续播放、两轮切换都在当前集上过了一遍

## 装机集

`ul22-ps.img` `558fecebf3303a16eb4c6be93a479340751f2389df4eb04684148aca6d2616fb` = ul20-flip 的全部参数 + `piano-power-ps=1`，
不带 `piano-reset-after`。维护会话 `maint-boot map backup esp-final check maint-exit`，日志 `logs\ul22-flash.log`（`done`），
备份集 `retained\backups\persistent-boot-20261129-093215-x317bcyc\`，写完 `ok ESP = ul22-ps.img`（LUN 0 与分区两路读回都是 `558feceb...`），
`boot_b`/`vendor_boot_a`/`init_boot_a`/`boot_a 624535ff` 逐张读回"不变"，GPT 与写前同哈希、`sgdisk -v` `No problems found`，
存储口仍 `linux_data` LBA 117735999 / seed `b2583ea517732505` / generation 4，`installed.json` 记 09:37:12，
`slot-retry-count:a` 写前写后都是 2。开机 09:41:38，boot guard `healthy; restart reason normal`。

`piano-power-ps=1` 走的是 ADT 尾巴（装载行仍 694 B），所以 `kern.bootargs` 里看不到它 —— 别看错，判据是电量出来了：

    -InternalBattery-0 (id=6815843)	95%; charging; 2:04 remaining present: true

## 日用仪表（同一次启动）

- GPU：`machdep.piano_gpu_state` = `lvl=2 mhz=222 cap=13 cap_mhz=1050 why=demand bind=skinband ... skin_ok=1`，ul9 那条修法仍在生效，没被 160 MHz 钉住。
- Data：`machdep.piano_data_io` = `persist=2 state=2 lba=117735999 bound=117735999 generation=4 seed=b2583ea5 errors=0`。
- 音频：`afplay -v 0.6 /System/Library/Sounds/Glass.aiff` 之前 `piano-audio-live` 是 `speaker down (0 starts, 0 periods, 0 with sound...)`，
  之后 `level 8: speaker down (1 starts, 558 periods, 84 with sound, 1 underruns, 0 slips), mic down (0 starts, 0 periods);
  frames offered 136560, taken 121200, dropped 15360` —— 输出流真的起来了、真的在送非静音帧。
- 连续播放：`su piano -c "/var/tmp/play-check /var/tmp/piano-1080p-30s.mp4"` →
  `RESULT file=/var/tmp/piano-1080p-30s.mp4 seconds=30.0 restarts=0 end=0 samples=28 late=0.75 not-ready=0`，exit 0（和 ul6/ul10 同档）。
  `piano-video-owner-name = WallpaperAgent`，硬解有人在用。
- 显示：`machdep.piano_dpu_clean_threads=1`、`machdep.native_gop_flip_lossless=1` 仍在。
  待办：`piano-display-power=No`、`piano-backlight-lit=No` 但 `piano-backlight-percent=45`、`primary/secondary enable=63` 都读回过、
  `errors=0`、`writes=6` —— 屏幕是亮的，所以这两个 No 说的是驱动自己的"显示电源/背光使能"记账没跟着 DPU 那条路上电，
  亮度的用户可见验证（拖滑块看屏幕）和 GPU 合成（`NativeSoftMetal` 那条）还欠着。

## 在当前集上重跑的两轮双向切换

| 轮 | macOS 标记 | Android 侧 | 回 macOS |
| --- | --- | --- | --- |
| 1 | `ul22-sw1.txt` `9294dd7d...`（bootflag `0 -> 161`） | `OS3.0.309.0.WPYCNXM`、`slot=_a`、`/data/local/tmp/piano-sw1.txt` `27919d90...` | boottime `1795917078`，flag 回 0 |
| 2 | `ul22-sw2.txt` `786e8d90...` | `piano-sw1.txt` 仍 `27919d90...`（Android 侧也读回）、新写 `piano-sw2.txt` `e9b86eed...` | boottime `1795917500`，flag 回 0 |

两轮 `slot-retry-count:a` 都是 2 不动；回 macOS 后 `ul20-switch2.txt 25f555fc`、`ul21-hard-pre.txt fbbc0753`、
`ul22-pre.txt 27c961e3`、`ul22-sw1.txt 9294dd7d`、`ul22-sw2.txt 786e8d90` 全部读回一致。

## 还欠的

三次冷启动（要 PON 键；`piano-pon-history=1` 没在我们的启动参数里，下一块 ESP 顺手加上，好让每次启动自己记 PON 原因）、
显示连续运动的实测、亮度滑块的用户可见验证、GPU 合成。
