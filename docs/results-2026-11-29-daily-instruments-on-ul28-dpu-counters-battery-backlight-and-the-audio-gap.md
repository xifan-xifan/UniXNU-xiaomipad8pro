# 2026-11-29 晚上(4)：ul28-gpu 的日用仪表读数：DPU 硬件计数器证明连续扫描 120 Hz，电池与背光正常，外放是硬缺口

装机集没换（ESP `ul28-gpu.img` `ca663eb6…`，`boot_a` `df6d5a18…`），都在 18:37 那次硬复位后的同一个启动里读，`healthy after 180 s` 之后。

## 连续运动：用 DPU 自己的计数器，不靠肉眼

`sudo sysctl -n machdep.piano_dpu_snapshot` 连拍两张，间隔 9.09 s（524.110569 s → 533.203581 s）：`intf1`/`intf2` 的 `frame` 从 65064 走到 66156，
**1092 帧 / 9.09 s = 120.1 Hz 连续扫描**；同一张里 DSI 的 `lanes 00001f00→00001f1f`、`clk-status`、`fifo` 都在变，`phy-err 00088888` 与 `ack-err 0` 两张一致不累加。
这条比"四张 md5 不同"更硬：计数在 INTF 上，是面板真在按帧取数。

## 电池、背光、GPU 在干活

- 电池：`pmset -g batt` → `Now drawing from 'AC Power'`、`InternalBattery-0 95%; charging; 2:27 remaining present: true`（ul22 那条 `piano-power-ps=1` 在 ul28 上还在）。
- 背光：PianoDpu 上 `piano-backlight-percent 45`、`piano-backlight-writes 4`、`piano-backlight-primary-readbacks 1`、`piano-backlight-errors 0`、
  `piano-backlight-secondary-errors 0`、`piano-backlight-found 1`、`found-code 1390`、`code/primary-code/secondary-code 921`，`corebrightnessd` 在跑。
  也就是说亮度值确实写到了面板且有回读，零错误。欠的是"人手调"这一档：`launchctl asuser 501 osascript … key code 145/144` 各两次之后
  `percent` 仍是 45、`writes` 仍是 4——合成的媒体键没走到背光，键盘调亮度只能等机主手感确认。
- GPU：`machdep.piano_gpu_busy` `busy_us 6556465 submits 6272 bursts 124`，`machdep.piano_gpu_state` `lvl=2 mhz=222 cap=13 cap_mhz=1050 why=demand bind=skinband`。

## Wi-Fi：硬复位之后复跑真流量

`en0` `192.168.31.98`（还拿到 IPv6 全局地址），网关 `192.168.31.1` 4/4（min/avg/max 4.911/5.502/6.014 ms），
`http://captive.apple.com/hotspot-detect.html` 返回 `Success` code=200 用时 0.049 s，`dig apple.com` 出 `17.253.144.10`。

## 外放：这一条现在是硬缺口，别拿"流在跑"当通过

`machdep.piano_audio_spk_state`：`request 0 ready 0 active 0 failed 0 starts 0 fallbacks 0 live-reads 0 vbat-sends 0 vbat-uv 0 speaker down
why this PianoAudio has no pins for them (built without private/audio/spk-prot.bin and spk-re2…)`。
本机 Windows 的 `private/`、`retained/` 和 mac-lan 的 `~/Codex/piano-esp/private/audio/` 都没有这两份校准文件，`piano-audio-spk=1` 的保护图起不来，
功放按设计保持下电（串口那条 `PianoAudio: stream: silence (the amplifiers stay down)` 是同一个原因）。
解除条件写在 docs/drivers/audio.md 第 12/14 节：要拿到 Android FSADSP `SP_RX/SP_TX` 的 V/I 反馈校准做成 `spk-prot.bin` / `spk-re2.bin`，
再用 `piano-audio-spk=1`（可叠 `piano-audio-miplay=R`）起来，之后 `machdep.piano_audio_spk_probe=8` 这类探针才算数。

单帧与连续播放沿用 17:09 在同一套 ul28-gpu 上的核对（四张 md5 互不相同、第 10 s 与参考帧逐块一致），本轮的计数器读数是补在扫描那一层。
本轮用完 QuickTime 就退了（`open` → 6 s → `quit`，退完 `pgrep` 0），交还桌面时没有循环播放的窗口。
