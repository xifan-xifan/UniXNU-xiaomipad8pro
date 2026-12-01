# 2026-12-01 presented cadence 这条腿改读 display-link 目标：每帧 presentedTime 都是 0，原来那行没法记账

## 一、结论

`tooling/native/daily-checks.ps1` 的 presented cadence 腿以前只打印 `piano-frametime` 给的一行，而板上每一帧的 `MTLDrawable.presentedTime` 都是 0（`docs/drivers/presented-time.md` 的 `m120d` HOLD），于是这腿连续几轮只有 `presented cadence unavailable`，整机流畅度没有可比的数。现在腿自己做两件事：把同一次采样的 `/tmp/ft-<tag>.json` 拉回 `logs\ft-<tag>.json`，presented 没有区间就明说“零在 N/N 帧，属已知 HOLD，不是回归”；节拍改用同一 JSON、同一窗口、同一批提交帧的 `display_link_target`，低于 55 Hz 判 FAIL（日用基线 59.5 Hz，见 `docs/results-2026-11-30-the-panel-scans-120-hz-while-the-desktop-presents-at-60.md`）。

## 二、三次实机读数（同一发装机集 `ul47-backlight.img` `42f09c84…`，桌面已解锁）

| 轮次 | 目标节拍 | p50/p99 | 离网格 | 错过 vsync | presented |
| --- | --- | --- | --- | --- | --- |
| ul56 19:39 | 59.59 Hz | 19.03/24.63 ms | 3553/3575 | 3624 | 3575/3575 帧为 0 |
| ul56b 19:50 | 59.48 Hz | 19.05/24.80 ms | 3538/3568 | 3630 | 3569/3569 帧为 0 |
| ul56c 19:53 | 59.54 Hz | 19.04/24.60 ms | 3542/3572 | 3627 | 3572/3572 帧为 0 |

同一轮里面板两条 INTF 的帧计数 9.27 s 走了 1,114 帧（`120.04 Hz`，`logs/ul56c-daily.log` 19:52:42），DPU 快照 `mode: live 120 Hz`，`piano-dpu-refresh-hz = 120`：面板在按 120 扫，合成端按 ~59.5 Hz 出目标时间戳，且 3,542/3,572 个间隔不在 vsync 网格上。ul32 那次量到 `119.900 Hz`、p50 8.333 ms、离网格 2 个（`docs/results-2026-11-30-the-daily-set-had-lost-its-120-hz-and-the-clean-skip.md`），所以这台机器两种状态都出现过，本轮落在 60 这一边。本轮不改驱动，只是把这条腿变成能记的账；`native-gop-display-120=1` 在装机参数全集里（`out/persistent/ul47-backlight.json` 六处，也在 12-01 02:43 那份 spindump 的 `Boot args:` 里）。

## 三、cold1 那条关机 stall：上报器自己在跑，没有东西卡死

`/Library/Logs/DiagnosticReports/shutdown_stall_2026-12-01-024321_Xiaomi-Pad-8-Pro.shutdownStall`（1,599,069 B）用 `spindump -i <file> -o <txt>` 解开（`-input` 会被拒，报 `Bad argument`）。窗口 2026-12-01 02:43:09.725 起 1.00 s，`Total CPU Time: 0.684 s`，还在的进程只有 launchd、securityd、akd、audioaccessoryd、bluetoothd、kernel_task 和 spindump 自己。launchd 唯一占样的是 `com.apple.xpc.launchd.shutdownstall` 队列上的“executing shutdown stall task”；`akd`（AuthKit，`Sudden Term: Tracked (allows idle exit)`，Footprint 2,993 KB）整窗口 CPU `<0.001 s`、`last ran 1.686 s ago`。也就是说这是计时器到点时的快照，不是忙等或死锁：一个被突然终止跟踪的守护进程没在期限内退出。那次 `shutdown -r +1` 本身成功（cold1 marker `b2c24135…` 读回，见 `docs/results-2026-12-01-the-acceptance-chain-passed-on-the-fixed-store-and-the-daily-instruments-came-back.md`）。
候选修法（**未做**）：把 `akd` 并进 `piano-classa-policy` 的停用名单。它和已停的 `passd`/`mobileactivationd`/`identityservicesd` 同属 AuthKit 一族，但这会改用户态策略并换 trust cache，得单独一轮 stage，别和下一发装机集混起来。

## 四、机主在场窗口更正

机主 19:55 更正：“前面说错了，白天不在平板跟前”。要手指/耳朵的四项（触摸上下左右手感、连续播放听感、喇叭音量、ABL 菜单选条目）因此没有可排的窗口，`daily-checks` 4b 只能报 `inconclusive`（`logs/touch-axis-latest.json` 停在 12-01 00:30 的 0 tap）。09:00-22:00 仍是出声窗口，不需要手指的仪表照跑；四项在盖章前不进任何验收结论。

## 五、本轮改了什么

- `tooling/native/daily-checks.ps1` 176-196 行：presented 腿改为拉回 JSON 本地解析，新增 `drawable presentedTime cadence` 与 `display-link target cadence` 两行，55 Hz 下限判 FAIL。
- `HANDOFF.md` 顶部 19:55 条目、`TASK.md`（未入库）。
- 本机验证：`logs/ul56-daily.log`、`logs/ul56b-daily.log`、`logs/ul56c-daily.log`（ul56c 是修好输出格式后的一轮，`FAIL -` 计数 0；`drawables` 全零与 59.5 Hz 两行都来自板上同一份 JSON）。
