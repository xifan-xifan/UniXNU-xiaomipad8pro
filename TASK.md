# TASK.md — 当前目标与状态（2026-12-02 02:10，供压缩后第一轮读回）

## 目标（external goal，勿降级）
piano（SM8750，序列 7ccdd855）原生 macOS 27.3（26C5035r）装到日用可接受，保留 HyperOS OS3.0.309.0.WPYCNXM。
验收=三次冷启动、两轮双向切换、Data 写盘重启读回、正常重启、写盘中硬复位、v2 日用检查全部实机通过。
机主已授权全部刷写、无需备份、不用他按任何键。**机主白天不在平板跟前**（19:55 更正），要手指/耳朵的四项（触摸上下左右手感、连续播放听感、喇叭音量、ABL 菜单选条目）没有可排窗口，继续挂起，不得写进验收结论。
音频只在 09:00-22:00 出声。

## 已经落定的（细节在 docs/results-2026-12-01-*.md 与 HANDOFF.md 顶部，别重做）
- ul54h 套件 18:42:04→19:17:05 `suite done, failures=0`：三冷启动、两轮双向切换、写盘中硬复位、slot re-arm 全绿，Android 每次都是 OS3.0.309.0.WPYCNXM。
- store 修好并跨重启/跨换 ESP 读回（seed b2583ea5、generation 6）；装机集 = `ul47-backlight.img` `42f09c84…`；锁屏已修；用户态整套已装回。
- 日用仪表现在全可计数：presented cadence 腿改用 display_link_target（ul57b 59.51 Hz、3539/3570 离网格）；播放腿 `-t 40` 断言 stalls/rate，实测 `played=30.00 of 30.00 wall=30.27 stalls=0 rate=0.99` —— 以前的 `rate=0.93` 是 30 s 预算的假象。
- cold1 的 `shutdown_stall` 已归因（上报器自己在跑，`akd` 没按时退出，无忙等）；“flip 模式停表导致 60 Hz”这条假设已用 ul37/ul39 同样带 `piano-dpu-flip=4` 排除。
- 上游 `git fetch` 后只多两个 README 提交，无可摘技术内容。

## 下一步（按顺序，2026-12-02 04:30 更新）
0. 上面第 2 条已量完并判决：合成节奏 57.5-58.4 Hz 与 GPU 负载/时钟无关，clean check 79-81 us/帧，defer 13.6-15.4 ms → H3（flip 完成时机），见 `docs/results-2026-12-02-the-desktop-is-pinned-to-58-hz-by-the-swap-completion-not-the-gpu.md`。诊断轮 `piano-dpu-cadence=5` 的 ESP 已建好（`ul48-cadence.img` `dee315c9…`），写盘后跑 `piano-frametime` + 串口抓 `cadence N:` 行，`latch p50/p95` 与 vsync 中断计数就是改 `waitLatch` 的依据。
0. 装机集没动（ul47-backlight `42f09c84…` + `boot_a df6d5a18…`，store seed `b2583ea5` gen6）。ul47i 已拿到 cold1/2/3 PASS + 第一轮往返；ul48i 正在补第二轮：03:18:46 起写盘中硬复位真的在跑（`pre: fd4b7a57…`、1940 行写入中复位），跑完接着 `tooling/native/overnight-suite.ps1 -Prefix ul48i -Legs switches` 补 sw2-macos 与第二轮往返，表再 `acceptance-summary.ps1 -Prefix ul48i`（cold 那三行仍引 ul47i）。平板不用人碰：02:53 复位后 03:04 自己回来了。
1. 网络那条腿的元凶已排掉一半：`hard-reset-round.ps1` 用错 known-hosts 已修（`1de43038`）；剩下的用 `tooling/native/lan-inbound-probe.ps1` 判，四种结果已命名，活着时量到 `answered`。下一次板子安静到 ping 不通时立刻跑一发，重点看 config 里 `netstat -rn -f inet` 有没有 en0 的 192.168.31 on-link 路由行 —— 没有就是 xnu 拒绝回 ARP 的原因（对端 ARP 请求 tcpdump 抓得到、但一条 Reply 都没有），修法落在装机脚本怎么配这个地址上，不是换 AP。
1. 触摸门已绑 boot args（`58e32928`、`145d504d`）：判据记着量它时的 `piano-touch-flip`/`piano-dpu-flip`/stage/inject，ud、lr 各一份 live 判据；`esp-write-round` 在镜像挪 knob 而最近 measured-good 判据不支持时直接 FAIL-0c 拒绝写盘（`-AllowTouchFlip` 才放行）。**要手指**：`touch-axis-probe.ps1 -Judge -Axis ud`、`-Axis lr` 各一发，没这两发校验表轴向行就是 `missing`。
2. 节拍行的 WindowServer CPU 一直是空读（PowerShell 双引号把 awk 的 `$1` 吞了），已修；修完重测两组：停掉 Safari/WebKit 的静置基线，和连续全屏内容下的一次采样。这两组差值就是待办里"每帧 swap 代价"，先测清再谈改驱动。
3. 闪烁/循环的新线索：装机集串口里 `PianoVideoVT V5a: invalidate ... surfaces-released 1` 在持续刷（自动登录恢复的 B 站标签页反复重建解码面）。用 `display-watch.ps1` 在杀 Safari 前后各采一段，把"合成端停更"和"面板还在扫旧 surface"分开；`piano-frametime` 的 `display_link_target` 已经能给 120/58 的分界。
4. 睡眠仍缺七个 secondary 的 freeze ack（`0xfe`）：下一步是只读 per-CPU sysctl 的证据，不引入新 kernel 版本；abort 后 radio 不 restart 记在 `docs/drivers/wifi-toggle-rejoin.md`。
5. 机主四项（触摸手感、连续播放听感、喇叭音量、ABL 选条目）无机主窗口，不进验收结论；音频只在 09:00-22:00 出声。
6. Class A：`AppSSODaemon` 两份报告停在 12-01 02:12/02:17，今天 02:20 之后仍无新增就盖章。
7. 上游已重查：`upstream/main` = `5ba8df86`，完全在树里；PR #2-#5 全 closed 且早已处置。下次再查之前不必重复。

## 今晚改了什么（供压缩后核对）
`tooling/native/touch-axis-probe.ps1`、`daily-checks.ps1`、`acceptance-summary.ps1`、`esp-write-round.ps1` + `docs/drivers/touch.md` §19 + `docs/results-2026-12-02-the-touch-axis-became-a-gate-on-both-sides-of-the-flash.md` + HANDOFF 两条。提交：`58e32928`、`145d504d`（已 push `origin/main`）。装机集未动：`ul47-backlight.img` `42f09c84…` + `boot_a` `df6d5a18…`，HyperOS `OS3.0.309.0.WPYCNXM` 原样。

## 速查
- 平板 ssh：`ssh -p 2222 -i retained\backups\usb-dev-key\dev2 -o StrictHostKeyChecking=no -o UserKnownHostsFile=$env:TEMP\piano-known-hosts root@192.168.31.98`
- 串口：COM5=内核 console（`capture-com.ps1 -OutFile … -Seconds N`），COM6=用户管道 root shell（`piano-shell.ps1 -Port COM6`）。
- Mac=192.168.31.183（`ssh mac-lan`），`:8000` 发 `out/userland/live-ul47h`，`:8001` 发 `out/native-tools`。
- build-k273-esp.py 一定要带 `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json`：不带会用参考机的 DATA_LAST，把 data-store-lba 判成 117998394 而不是本机的 117735999。esp-write-round.ps1 走的 maint-session 需要 out/persistent 里同名 .json 构建记录，只搬 .img 会在 esp-final 前 STOPPED。
- maint-session 中途 STOPPED 会把板子留在维护 Linux：只有 NCM（192.168.88.2，能 ping、sshd 拒连、Windows 侧无 COM）。接着跑 maint-exit 回 ABL，再 `fastboot -s 7ccdd855 reboot`；COM5/6/7 随 macOS 一起回来，不是驱动问题。
- 刷版 `esp-write-round.ps1 -ESP <img> -Expect <sha> -Tag <tag>`；一键验收 `overnight-suite.ps1 -Prefix <p>`；日用 `daily-checks.ps1 -Tag <t> [-Audio]`。
- 板上跑多行 shell：写成 LF 的 .sh 用 `cmd /c "ssh … sh -s < file"`（PowerShell 管道会塞 CRLF，双引号会被剥）。
- 坑：PowerShell 里 `数字 + 字符串` 会当加法；拼串用 `-f`。`git status` 要带路径，仓库里未跟踪垃圾很多。别用 `rg <dir>/*.md`（rg 不展开通配符，用 `-g`）。

