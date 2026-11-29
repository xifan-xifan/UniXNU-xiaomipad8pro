# 2026-11-29 晚上(6)：外放要更正一条口径——缺两份私有校准只是关掉"保护图"，直通图照样起，样本真到了 DSP 和功放

## 更正

晚上(4) 那份结果文件写"功放按设计上电不了"，这是把保护图当成唯一的扬声器图。`docs/drivers/audio.md` 的 `piano-audio-spk=1` 一条写的是：
缺文件或任何 FSADSP 错误时**从开始就走直通图**（level 8 的增益上限 231→160 另算）。本机实测支持这个口径。

## 本机读数（装机集 `ul28-gpu`，`piano-audio=8`，`kern.boottime` 19:27:54 那一次开机之前）

- `machdep.piano_audio_spk_state`：`request 0 ready 0 ... speaker down why this PianoAudio has no pins for them
  (built without private/audio/spk-prot.bin and spk-re25.bin)`——这说的是保护图，不是扬声器路径本身。
- `machdep.piano_audio_ledger`（`speaker-ledger1`，环形 128 条）：每次 `say`/`afplay` 都新开一个 epoch，
  同一刻 `written` 从 31 → 76 → 121 → 259（`overwritten 131`），`mode 1` 的记录里 `fill_before/fill_after`、
  `sent/returned/inflight` 都在往前走，`drops` 只在个别记录到 25。也就是说样本确实过了 DSP，直通图确实起来了。
- `afplay /private/var/tmp/piano-1080p-30s.mp4` 报 `AudioFileOpen failed ('dta?')`——那个测试片没有音频轨，不是通路问题；
  `say -v Tingting` 与 `/System/Library/Sounds/*.aiff` 都能走通。

**人耳确认还没拿到**（要机主点头才算过）：这一条按"通路起、样本到、音量待确认"记，不记成"外放已通"。
麦克风本轮没测。

## 解锁保护图需要什么，以及新加的取件口

`PianoAudio` 要两份私有文件（`docs/drivers/audio.md` 12）：`spk-prot.bin` 来自原厂 ACDB
（`odm/etc/acdbdata/Mi/Mi_acdb_cal.acdb`，同型号通用），`spk-re25.bin` 来自 persist 分区的 `fsalgo_rdc.bin`（本机工厂校准，四个喇叭各一份）。
两份都只能在设备上拿，本机 `private/audio/`、`retained/` 和 mac-lan 的 `private/audio/` 都是空的（已核实）。

新增 [tooling/audio/pull-spk-calibration.ps1](../tooling/audio/pull-spk-calibration.ps1)：等 adb、确认 build、把候选路径里的 ACDB 和
Re25 先 `cp` 到 `/data/local/tmp` 再 `adb pull`（避开管道转二进制），然后跑 `spk-prot-extract.py params/re25`，把结果连同 SHA-256 放在
`out/audio-cal/`。**状态**：PowerShell 解析通过，无设备时按"没有 adb 设备"优雅退出；ACDB 的实际路径与 `/persist` 是否可读要等一轮 Android
才能定，`/odm` 按常规是全局可读，`/persist` 通常不是——拿不到 Re25 就仍然只能走直通图，这一点不绕过。
