# 2026-11-29 晚上(11)：声音"开到最大还是很轻"的根因是命令行停在 level 8，换 ul30-audio9 之后走 level 9

## 一、机主报的现象与根因

机主：音量拉到最大仍然非常小。根因不在 macOS 的音量滑块，而在启动命令行：装机集的 `macos` 条目带的是
`piano-audio=8`，8 是测试级 —— 功放增益被 `AUDIO_AMPS_TEST_GAIN`（`FS19XX_GAIN_TEST` 160，0.375 dB 一档，等于 **-35.6 dB**）
封顶，数字侧满幅又压到 -20 dBFS（`docs/drivers/audio.md` §8.9）。两者叠加，CoreAudio 的 0..100 只是在这个已经低了
五十多分贝的天花板里 scaling，所以最大声也只有正常音量的零头。

9 才是日用级：`AudioLive.c:656` 的 `live_gain_cap()` 在 `level >= 9` 时给 `FS19XX_GAIN_CAP` 231（**-9 dB**），
`AudioLive.c:346` 同步把 `cfg.gain` 也取 231，另外启用内核主音量与静音（`piano-audio-volume`，默认 100，-36 dB 平方曲线）。
243（-4.5 dB）那档只在 DSP 喇叭保护真的跑起来时才会用，本机构建没有那两份私有校准，所以上限就是 231 —— 与上游
`xiaomipad-8pro-mainline` 的上限一致。

## 二、改了什么，怎么证明生效

在 mac 的 `~/Codex/piano-esp` 从同一基线出图，命令行只差 8→9（长度不变，`macos` 条目仍 700 B / 31 参数，四个 payload 与基线逐字节相同）：

```
PIANO_UNIT_PROFILE=$PWD/out/unit-profile/piano-7ccdd855-shim.json \
python3 tooling/k273/build-k273-esp.py --base out/persistent/ul28-gpu.json --entry macos --name ul30-audio9 \
  --root-part linux_rootfs --split --expect-store-part linux_data --expect-store-lba 117735999 \
  --expect-seed b2583ea5 --arg smp=1 --arg piano-audio=9
```

`out/persistent/ul30-audio9.img` 1073741824 B SHA-256 `d87195f02b5ae7542c7cce86d7826386f90e78a8c2722796085acdf287887657`。
ESP 写入并回读：`/dev/sda37` 与 `/dev/sda` 两条路径都读出同一个 `d87195f0…`，`check` 步 `ok ESP = ul30-audio9.img`，
`boot_a` 没动（还是 `df6d5a18…` 的 `boot-piano-macos-persistent-v6-sealed.img`），Data store 仍是 LBA 117735999 / 种子 `b2583ea517732505`。

板上 22:53:08 起来之后：

- `ioreg` 的 `piano-audio-live` = `level 9: ...`，`piano-audio-levels` = `4 passed, 5 passed, 6 passed, 7 skipped`；
- `afplay /System/Library/Sounds/Glass.aiff` 之后 `machdep.piano_audio_ledger` 从 `written=0` 变成 `written=10`，
  行里 `fill_before 2880→3600`、`producer_frames 240`、`want/got 480/480`，是真实在出帧；
- `machdep.piano_audio_spk_state` 仍然报 `built without private/audio/spk-prot.bin and spk-re25.bin`，
  即 DSP 喇叭保护依旧缺席 —— 这是"上限取 231 而不是 243"的原因，不是本次改动引入的。

**机主已确认：`23:00` 前后放了 `say` + `Ping`/`Funk` 之后回答"声音大了"** —— 音量这条盖章，level 9 是这台机器的日用级。DSP 保护缺席时不要再往 243 抬：那需要 `spk-prot.bin` 与本机 `spk-re25.bin`，见 §12 与 `tooling/audio/pull-spk-calibration.ps1`。

## 三、装机集换了，验收要重跑

装机集现在是 ESP `ul30-audio9.img` `d87195f0…` + `boot_a` `df6d5a18…`。ul29-smp 上那批验收（三次冷启动、两轮往返、
Data 读回、正常重启、硬复位）是在别的 ESP 上拿的，按仓库惯例对新装机集一律重跑，见 HANDOFF 待办。

## 四、顺手纠正一个仪表，和一件没查完的事

- **`machdep.piano_dpu_snapshot` 的 `shown` 不是"内容变了多少"**：桌面完全静止（连拍 8 张同一个 md5）时 `shown`
  仍以约 30 张/秒 增长。所以判断"画面在不在循环"只能用帧 md5 的取值个数，`shown` 只说明展示路径在被反复合成。
  上一条结果里用 `shown` 当循环证据的地方，以 md5 为准。
- 本次连拍之后（22:25:34→22:27:56，boot 22:19:34）没有再出现小组件那种两帧来回：10 张里 4 个取值集中在末尾，
  之后 8 张同一个 md5。小组件淡入循环这一发没复现，继续用 md5 判据观察。
- **22:28:42 那次自发重启没查完**：上一发 boot 22:19:34，没有 `.panic` 文件，`DiagnosticReports` 里只有
  `Analytics-2026-11-29-222935.core_analytics` 和 `ManagedClient-2026-11-29-222946.ips`（都在重启之后）。
  时间上和我挂的那个 gop-shot 连拍后台脚本重叠，但没有直接证据。下一轮起把串口抓取常驻，
  下次自发重启必须留下原因。

## 五、这次踩到的两道维护流程的门槛（下次别重复试）

1. `build-k273-esp.py` 不带 `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json` 直接拒，
   报 `a Data store on linux_data needs data-store-lba=117998394 ... not 117735999`（`tooling/persist/common.py` 的
   `DATA_LAST` 是参考机几何）——这条在 11-26 和下午(3) 那两份结果里都写过，我又踩了一遍。
2. `maint-session.py` 的 `esp-final` 要 `out/persistent` 里有同名构建记录：只把 `.img` 拷过来会
   `STOPPED: ul30-audio9.img: no build record in out/persistent`，`exit=3`。`.json` 要一起拷。
   `esp-write-round.ps1` 的 `-ESP` 参数只搬 `.img`，这次就是它把第一轮挡住的（`.img` 没写进去，ESP 保持原样）。
