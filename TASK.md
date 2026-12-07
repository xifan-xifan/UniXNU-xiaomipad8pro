## TASK (2026-12-06 03:4x)

?????piano ?? macOS 27.3?26C5035r???????? HyperOS OS3.0.309.0.WPYCNXM?Android<->macOS ??????????????
??????**???? `ul130-failoverdiag`**?ESP `9b57254e...`???? `out\persistent\ul133-failoverreset.img` `ab6df823...`
?ul130 ? `piano-reset-to` ? `piano-restart-failover-panic`????? `ul132-normalreset.img` `7f747c18...`?

???? parked restart?03:04 ?? `shutdown -r +1`??ssh ???adb ??fastboot ??ICMP ??????????`help` ?????
??????????`park-exit.ps1 -Send` ? 03:13:39 ???? door?????????????????????????+????
?? ul133 ??????`flash-on-arrival.ps1 -Esp out\persistent\ul133-failoverreset.img -Expect ab6df823... -Tag ul133`??
?????????

??????? `docs/results-2026-12-06-reboot-kernel-is-reached-panics-before-its-first-halt-stage-and-the-parked-boot-keeps-printing.md`??
1. `piano-restart: reboot_kernel entered, howto 0` ???? `Nested panic string:`????????? `piano-halt: begin` ???
   ??? 0084 ? arm/decline ??restart ?? `reboot_kernel` ?????????????????
2. ????????????retained pstore ?????????7 340 032 B ??? DBG3/DBGR??????????????
   ?PMIC ?? DSP?`WD_CFG 0000 ... pets 0`?????? 32 s bite ????????????????
3. `piano-restart-failover-panic=1` ???? panic?????????????????? `piano_psci_reset()` ??????????????????

?????????`live-args-match.py` -> `restart-timeline-round.ps1 -Name ul133rst1`??????????????????->
? `/var/db/system/*shutdownStall*`?71 s ???? teardown ???????????-> `cold-boot-round -Mode detached`?
???????????Data ?? -> ??????????b ??????????????GPU/CPU ?? ul131 ??????

?? `origin/main`?`0266a058`?capture ? live on ??????????? results ???ARTIFACTS?HANDOFF?TASK?`restart-timeline-round.ps1`?
????? `git add -A`??? `unixnu.lock`/`feeds.toml`???? commit+push ???? hash???? `mac-lan:~/Codex/upstream-tip`?

## TASK (2026-12-06 03:2x)

目标：piano 原生 macOS 27.3（26C5035r）日用可用，保留 HyperOS OS3.0.309.0.WPYCNXM，Android<->macOS 双向切换与恢复全程无人值守。
装机集：`ul129-dailytimer`（ESP img `67719ea2...`，实写 span `9b9d3385...`）；回退件 `ul127-noinject-espspan.img` `41f397d4...`。
下一发：`out/persistent/ul130-failoverdiag.img` `9b57254ef17ad8b373434a9c1882631168ae5031f1a056f4f403f0f225118ef8`（ul129 + `piano-restart-failover-panic=1`，两道门 PASS/CARRIED）。

验收（`tooling/native/acceptance-summary.ps1 -Prefix ul129acc -Set ul129-dailytimer`）：三次冷启动、两轮 Android<->macOS、Data 重启读回、
正常重启 + 硬复位恢复、v2 日用（触摸上下轴、GPU、b 站全屏动画与声音、白色控件可见性、音频）。全部实机通过才算完成。

当前阻塞：板子停在 parked restart（内核活着、无用户态、ssh 拒连、fastboot/adb 都没有），串口命令线程也被 `reset` 卡死
（`logs/_c129-reset.log` 之后 `help`/`uptime` 全无回应）。主机无任何通道能结束它，只能机主长按电源（+音量下）一次。
判断与证据：`docs/results-2026-12-06-the-daily-set-carries-the-restart-clock-and-a-parked-restart-still-outlived-it.md`。

无人值守链（已启动，勿重复启动）：
- 串口常驻抓取：`tooling/native/capture-com.ps1 -Resident`（pid 32176），文件在 `logs/usb-console/resident/com-MMdd-HHmm.log`（-OutFile 对 resident 无效，别按参数名找文件）。
- 恢复链：`logs/_wait-abl-and-write130.ps1`（pid 102248，日志 `logs/ul130-recover.log`）：等到 fastboot 或 macOS 出现 -> 若在 macOS 就先串口 `reset fastboot` -> `esp-write-round.ps1 -ESP ul130-failoverdiag.img -Expect 9b57254e... -Tag ul130 -FromAbl -ViaFastboot`。
- 机主只需做一次动作：长按电源+音量下到 fastboot 画面。之后不需要人。

板子回来之后要做的（按顺序）：
1. `python tooling/k273/live-args-match.py`（唯一能证明跑的是哪枚 ESP 的见证），确认 `piano-restart-failover-panic=1` 在实机参数里。
2. 冷启动腿：`tooling/native/acceptance-rounds.ps1 -Prefix ul130acc -Set ul130-failoverdiag`（cold 腿已默认 `-ColdMode detached`）。
   panic 版语义：正常重启若再停摆，120 s 到点 panic 打印所有线程并自动重启 -> 这就是 0082/0083 的第一次真机验证。
3. 两轮双向切换 + 硬复位腿；Data 读回那行重算。
4. 手指上下轴 `tooling/native/touch-axis-probe.ps1`（方向机主判，写 `logs/touch-axis-*.json`）；b 站全屏动画/白色控件（`overlay-controls-check.ps1`、`fullscreen-audio-round.ps1`）；GPU 仍是最卡的日常项。

已推 `origin/main`：`6a99342a`（cold 腿走 launchctl submit）、`030ca2a7`（park 记录 + ul130 登记）。
构建机：`mac-lan:~/Codex/upstream-tip`（HEAD `0e5c9bbd`，105 个脏文件，比对用 `git diff --ignore-cr-at-eol fork/main`）；
ESP 组装需要 mtools，只在 Mac 上跑，产物 scp 回 Windows 刷机（`out/pt33/platform-tools/fastboot.exe`，设备 `7ccdd855`）。
纪律：不用 `git add -A`；不碰 `unixnu.lock`/`feeds.toml`；改完就 commit+push 并回报短 hash。

# TASK (2026-12-05 01:2x)

目标：piano 原生 macOS 27.3（26C5035r）日用可接受，保留 HyperOS OS3.0.309.0.WPYCNXM，全程无人值守（不再要求机主按键/确认/新备份）。
装机集现状：**已装 `out/persistent/ul102-rootuuid.img`（`fbd8683f353d893f...`，k27 到 0081 + 本机 ADT）**；`ul104-restartpanic.img`（`b3a75cc5...`，只多 `piano-restart-failover-panic=1`）被 0082 取代，不必再刷；新候选 `out/persistent/ul105-restartwdt.img`（`1536c2cce9ba4d98...`，唯一变量 kernel.macho `935c0ea8...` = k27 0082）已构建、未刷。
Data：seed b2583ea517732505、store LBA 117735999（linux_data）未动；userdata 出厂重置过，无备份需求。

## 板子状态（唯一人工步骤）
parked：一次 shutdown 重启把内核留在「活着但没有用户态」的状态，console 只回显、fastboot 空、无软件门（判决 `docs/results-2026-12-04-a-shutdown-restart-left-the-kernel-alive-with-no-userspace-and-the-monitor-will-not-rea.md`）。恢复只能机主长按电源 15-20 s 再短按开机。回来后一条命令：`tooling/native/esp-write-round.ps1 -ESP out/persistent/ul105-restartwdt.img -Expect 1536c2cce9ba4d98d2fceb4bf7504fc5d85e5cea05d19a09bcd84362418a079f -Tag ul105wdt -FromAbl`，随后 `tooling/native/overnight-suite.ps1 -Prefix ul105acc -Note <set>`。

## 本轮已完成（未刷、未上板的部分都写了「待跑」）
1. k27 **0082**：`patches/k27/0082-*.patch`。重启自己拿看门狗（arm 时 hold+freeze），喂狗搬到 stage 边界与三个合法慢点；`piano-restart-wdt=0` 可退。`docs/results-2026-12-05-k27-0082-*.md`、`docs/halt.md` 新节、`patches/k27/README.md` 补 0079-0082 行。主机测试 `test-piano-halt/guard/pm` 全绿。
2. ul105 ESP 已出并回传校验（`artifacts/ARTIFACTS.md` 末节）。
3b. 全屏动画的量法与一条硬事实：`piano-fs-loop.m` 加 `-P`（每次标记后 20×100 ms 的 display-link 分桶，与本机的众数比）、`-F`（每 250 ms 问页面自己的 `fullscreenElement`）、`-T`+可重复 `-E`（把某个控件的 computed style 读成数字），新行 `fs: transition <kind> <ms> frames <n> of <owed>`；`fullscreen-leg.ps1` 会分桶判分（某桶为 0 = 面板有一整个 100 ms 没东西 = 机主说的「卡」），`-GlassAB` 把毛玻璃当成一个对照臂而不是猜测。`fs: profile` 的分桶必须用新的 `dlTotal`（`beat:` 会 `atomic_exchange` 清零 `dlFrames`，早期读数因此是 -54）。构建 `out/fs-loop/piano-fs-loop` `c8708fd5eba146df...`，在 mac-lan 上跑通：分桶 `min 5 med 6`@60 Hz，`-C` 的点击确实进了页面的 handler。
3c. 硬事实：这套 WebKit 的 `div` 根本没有 `requestFullscreen`/`webkitRequestFullscreen`/`webkitEnterFullscreen`（页面自己报 `no requestFullscreen on DIV`），所以「页面自己吃掉整个 Space」这条路径在我们自己的窗口里不可能出现，之前把它读成「没手势被拒」其实是方法不存在。要无人值守地按 Safari 里 B 站那个全屏键，只有面板自己的帧注入 `machdep.piano_touch_inject`（`package/PianoTouch/TouchInject.h`，脚本形如 `80:<x>,<y> 60:`，单位是面板像素），而它只在带 TEST-ONLY `piano-touch-inject=1` 的诊断集上有 OID。见 `docs/results-2026-12-04-a-wkwebview-hands-out-no-requestfullscreen-for-a-div-so-element-fullscreen-needs-the-glass.md`。
3. 白色控件的可量化量法：`?ramp=1` 六格 alpha 阶梯 + `pulse-controls.py --ramp` + `pulse-controls-check.ps1 -Ramp`；`RampTest` 三条合成图自测（7 条全过）。这直接检验「alpha 被乘两次」这一条对 0.6 白图标的解释，毛玻璃那条此前已排除。

3d. 面板实测量（ul102pl11，真全屏播放中）：不透明白、alpha .55、alpha .55+blur 三种控件 6/6 同相帧全部上屏；alpha .55 的品红填充实测 (146,11,157)，正是一次 alpha（alpha^2 会是 ~86），blur 与不加 blur 逐像素相同，所以 backdrop-filter 层没被丢。低段（页面把控件压在 0.15 那一类）仍等 `-Ramp` 上板。判决见 `docs/results-2026-12-04-a-page-toggled-control-reaches-the-panel-at-the-alpha-it-asked-for-and-a-stop-before-the-harness-was-no-evidence.md`。

3e. 掉声判据本身修好了（`56a217bd`、`20757636`）：`AudioGrade` 把「这次 stop 算不算这一轮」变成带 fixture 的函数（`test-fsleg-grader.ps1` 含变异自测）；leg 先打 `proof of life`，结束打一行 `sound: PASS|FAIL|PENDING`，daily-checks 抬成 `fullscreen leg sound:`，验收表把「sound survives the real fullscreen churn」改成读这一行；功放/coreaudiod/进程三组证据从 `break` 之后挪到之前。`ul96fsglass` 那句 FAIL 是 t+4s 的算术，不是耳朵。

## 未完成任务（按能独立验收排）
1. 板子回来 → 刷 ul105 → `overnight-suite`（三次冷启动 / 两轮往返 / 写盘中硬复位 / 正常重启自愈）。停住时应看到 `piano-halt: begin <stage>` 后 32 s 自动复位回到装机系统；这就是 0082 的验收。
2. 掉声回归：`fullscreen-audio-round.ps1` + `fullscreen-leg.ps1` 在真 B 站页复现「切几次全屏后没声」，读 `machdep.piano_audio_ledger`（事件 1 Refill、2 Start、3 Stop、4 Park、5 Rearm、6 Prime、7 Lead）。读法：`park`/`rearm` 只在系统睡眠那条路上发生（`audio_live_sleep` → `parked`），所以播放中变静音而账本没有新的 3，就是我们这侧的功放/mute 卡住；有 3 没有第二个 2，是 CoreAudio/页面侧自己停了没重开。判决进 `acceptance-summary`（新腿 `tooling/native/element-fullscreen-round.ps1`：在 Safari 里用注入按页面自己的全屏键，逐秒读 DPU 的 `clean: shown` 计数，掉声那一刻顺手读 `piano_audio_spk_state/_spk_live/_age`，带 `-GlassAB` 两臂）。
3. `-Ramp` 一轮：若覆盖率≈alpha（斜率 1）→ 白色控件不是合成问题，转去查页面状态/事件；若斜率≈2 → 合成端 alpha 被乘两次，改 NativeGopDisplay/WindowServer 那条混合路径。
4. GPU 池「会涨只还一部分」归因（`logs/gpu-leak-ratchet.log`）。
5. 真人项：触摸上下/左右、ABL 菜单条目、听感（音频只在 09:00-22:00）。
6. 诊断集 `ul106-touchinject` 已构建（`4024e9077b92ae94…`；与 ul105 逐字段只差 `kernel.macho.adt` `ece24fd1…`→`8043b44e…`，启动词尾 962→983 B；见 `artifacts/ARTIFACTS.md` 末节），未刷。装完后用新工具 `tooling/native/hid-tap.ps1`（把屏幕分数换成面板像素、带 -FlipY、没有 OID 就 REFUSE、`-Probe` 可离板验算数）写 `machdep.piano_touch_inject`，在 Safari 里按 B 站自己的全屏键，把「切几次全屏后没声」与「白控件不悬停不显示」变成机器腿。注意 daily-checks 见到注入活着会把触摸判据作废，所以这一集只做诊断，日常集仍不带 `piano-touch-inject`。
7. `-GlassAB` 一轮（同一轮改动只有 reduceTransparency）：两臂的 `fs: profile` 分桶直接对比，把毛玻璃这条猜测关在数字里。

8. 上游三条 open PR（FairPlay 0x899 / 软件 AppleKeyStore / 逗号分隔 NativeSandboxGrantProcess，后者要占 0078 槽，而我们 0078 是 restart-word，系列已到 0082）不并入装机集，ul105 验收出来以后再评。见 `docs/results-2026-12-04-upstream-main-is-ours-and-three-open-prs-are-not-for-this-set.md`。

9. 卡顿归因量法已就位（`a02ffff5`）：NativeGopDisplay 每 10 s 打的 four hops（take / fence / flip latched / jobDoneAction 的均值与 max）以前没人读；leg 收尾会从 `logs/usb-console` 取最近几份、算出吃掉周期的是哪一跳并给出归属结论（fixture 直接照 GOPLOG 原格式写，措辞一改先在主机红）。前提是会话期间 `capture-com.ps1 -Resident` 在跑，否则那一行会直说没有 console。2026-12-02 的实测摆在那儿：latch p50 5.75-7.0 ms，一个周期才 8.33 ms，flip 队列只有一格深。

10. 验收表自己下结论了（本轮）：`acceptance-summary.ps1` 生成一行 `ACCEPTANCE: PASS` 或 `ACCEPTANCE: OPEN (k/N 行没绿：点名前 8 条)`，写进 .md 表头也打到 stdout；状态列才算数（旧扫描看整行，PASS 行的证据里带个 missing 字样的会被误报成未绿）；`-RequireGreen` 时不绿就 exit 4，默认仍退 0 免得打断链子；`tooling/native/tests/test-acceptance-verdict.ps1` 钉住这些语义。ul102acc 现在的真实读数：32 行里 31 行未绿（cold boot 1 FAIL、hard reset FAIL、触摸轴 FAIL，其余 missing），ul105 那趟就是去补这些。

## 2026-12-04 16:2x 增补：主机套件重新有判据力，白色控件拿到页面侧的数字，掉声多一条读法

- Windows 主机测试从 `FAILED (failures=12, errors=32)` 变成 `OK (skipped=28)`：新增 `tooling/native/tests/hostgate.py`，把「这台机器没有 /bin/sh、/bin/bash、xcrun/c++ 或 fcntl」写成带名字的 skip，而不是整片红。判据力恢复了——本轮动的正是显示/音频代码，红要能看出是红。提交 `02d099a7`。
- 白色控件在**真页面**里的要求已经量出来（build Mac，同一 WebKit、合成器无争议；探针 `tooling/native/assets/toolbar-style-probe.js` 走 `piano-fs-loop -w <bilibili> -E <js>`）：`bpx-player-ctrl-btn` 全是 `opacity:1`、`color: rgba(255,255,255,0.8)`、SVG `fill: rgb(255,255,255)`、`backdrop-filter: none`、无 mask、`mix-blend-mode: normal`，11 s 与 25 s 两次一致。所以 reduceTransparency 改不了页面自己那层（页面里根本没有玻璃），剩下两个分叉：覆盖率（`-Ramp` 的指数）或层序（元素全屏里视频那层盖住 bar）。0.8 被乘成 0.64 还看得见，要接近立方才「看不见」，所以指数说了算。见 `docs/results-2026-12-04-the-page-asks-for-0-8-white-with-no-backdrop-filter-and-our-own-mute-latch-never-lets-go.md`。
- 掉声还有第三种读法（源码里读出来的，不是猜）：`audio_live_sleep_fail`（package/PianoAudio/AudioLive.c:2152）置位后全树没有一处清 `sleep_failed`，worker 的 wake 分支（AudioDsp.cpp:681）和 `piano_audio_power_request`（AudioDsp.cpp:750）从此都拒绝再 arm，静音锁到重启，顺带 macOS 再也睡不成（readiness gate 常举、每次睡眠都被取消）。两条 leg 在掉声那一刻现在多打一行 `the driver at the stop:`（ioreg 的 `piano-audio-*`）。如果这一轮的掉声能在同一个 boot 内自己恢复，那就不是这把锁，而是瞬时的页面/CoreAudio 侧或渲染饿死。提交 `569e4696`。
- 上游 `upstream/main` 到 `5ba8df86`，`HEAD..upstream/main` 为空——没有需要并入的新东西（最后两条是 README 收款码，`751a0a12` 是作者自己那条 v13.1y12u 的文档）。
- WSL 没了（`wsl -l -v` 无发行版）。REPRODUCIBILITY 里指向 `UbuntuPiano` 的旧构建与旧 k27 worktree 随之消失，但那些 worktree 当时就判定不匹配锁定 pin（`REPRODUCIBILITY.md:73`），所以现在唯一构建主机是 `mac-lan`；`/Users/zhangqi/Codex/UniXNU-xiaomipad8pro` 是 2438556c 的旧检出，`/Users/zhangqi/Codex/upstream-tip` 才是当前源。
- 板子仍 parked（16:07 当场核实：fastboot 空、192.0.2.1 无 ICMP）。看守 103712/135624 与链子 91612 活着，回来即自动刷 ul105 → `overnight-suite`（含 `-Audio -Pulse -Fullscreen -Ramp`）→ ul106 元素轮 → 刷回 ul105，不需要人再碰。

- ??????????????`tooling/native/control-on-panel-check.ps1` ?????????? B ?????????bar ??????????????`control-box.py` ????????????????????????????`daily-checks -Controls` ?????????????????????? `the page raises its own bar on the panel (...)`?harness ?????`a8a833d8?`?? `fs: view backing` ??? `epoch=`??`out/fs-loop/piano-fs-loop.sha256` ???????? 109 tests `OK (skipped=28)`??? PS ????**?? parked?????**?? `artifacts/ARTIFACTS.md` ??? `docs/host-checklist.md`?


## 2026-12-04 20:4x 增补（本轮，纯主机侧，没上机）

- 掉声：先证伪再动手 —— 所有已捕获开机里没有 `live: speaker: STOPPED:` 也没有 `guard OFF:`，加上机主 `声音好了`，锁存类解释出局；改成量"多久自己好"：`fullscreen-audio-round.ps1 -HealS 25` 打 `heal:` 行，验收表新增 `a silence after a fullscreen stop does not hold for the boot`。判决细节见 `docs/results-2026-12-04-a-glass-arm-must-say-it-moved-the-panel-and-a-silence-must-say-whether-it-heals.md`。
- 白色控件：玻璃没被排除，是被读反（blur 与不加 blur 逐像素相同 = blur 无效）。玻璃臂从此必须自证落地：`tooling/native/glass-arm.ps1`（读/写/放回 + 面板像素落地判决 `glass arm landed|did not land`），`fullscreen-leg -GlassAB` 与 `overlay-controls-check -GlassOff` 改用它，`acceptance-summary` 把哑臂记 missing。
- 主机测试：`tooling/native/tests/test-glass-arm.ps1` 新增并绿（含自画两帧的正反用例）；`test-flip-arm`、`test-acceptance-verdict` 绿；`acceptance-summary -Prefix ul102acc` 出 39 行表。
- 待办不变：板子 parked，等人长按电源；回来后看守自动刷 ul105 跑全腿（含 `-GlassAB`、heal、damage 臂、触摸轴校验），三条机主白天项照旧。

## 2026-12-04 21:0x ??????????

- ?????????????`?thin=1` ???????????????? blur(16px)?+ `?bars=0` ????`tooling/native/backdrop-pixels.py` ?"?????? / ????"?????????`overlay-controls-check.ps1 -Backdrop` ?????? `backdrop-filter changes the pixels behind what asks for it`?
- ??? `tooling/native/tests/test-backdrop-pixels.py`???????? + ???????? `test-glass-arm`?`test-flip-arm`?`test-acceptance-verdict` ?????????


## 2026-12-04 21:2x the checklist had rows nothing ran

Owner report again: the fullscreen churn still loses the sound after a few toggles, and the white bar still needs the
pointer to appear. Both had acceptance rows already, and both rows could only ever print `missing`: the table said
`run overlay-controls-check.ps1 -Backdrop` and looked for `logs/*-glass*-fsleg.log`, while nothing in
`overnight-suite` asked `daily-checks` for either leg. A row nobody runs is how a mute comes back as something only the
owner notices.

- `daily-checks.ps1` grows `-GlassAB` (runs `fullscreen-leg -GlassAB` inside the `-Fullscreen` block, so it inherits the
  09:00-22:00 audio gate) and `-Backdrop` (runs `overlay-controls-check -Backdrop`; paused clip, silent, ungated).
- `overnight-suite.ps1` now asks for both, beside `-Controls` and `-FlipAB`.
- New host test `tooling/native/tests/test-checklist-wired.ps1`: every daily switch must be asked for by the suite
  (`NowAudio` excluded by design - a suite that asked for it would make noise outside the window), each owner arm must be
  reached by a real invocation, and the four rows must still be in the table. Mutation-checked: dropping `-GlassAB`
  `-Backdrop` from the suite turns it red; restored after.
- Host side: 118 tests `OK (skipped=28)`, `test-glass-arm`, `test-acceptance-verdict` green. Nothing on the panel this
  round: the board is still parked and the resume pass (PID 118812) is waiting for it.

## 2026-12-04 21:4x the monitor door, measured instead of assumed

- Re-polled the parked boot: COM5 replays the retained log and the live counter threads (31398 s), `reset fastboot` and a
  deliberate unknown-command token both get no reply, uptime keeps counting. Output path alive, command path gone.
- New `tooling/native/monitor-door.ps1` (token probe + line-anchored tail + three verdicts) and
  `tooling/native/tests/test-monitor-door.ps1` (fixtures cover the replay trap and the "reply starts with the command" trap).
- `resume-and-accept.ps1` tries the door once in the branch where nothing answers, and a `landed` verdict takes
  `fastboot reboot` (no partition touched) and continues. k27 0082 / ul105 stays the real fix for the park.
- Verdict on this board: `silent` / probe `dead`. Chain state verified alive: watch-and-resume 71412, resume-and-accept
  118812, chain-ul106 91612, chain-damage-ab 131968, daytime-audio-legs 128140, resident capture 105256. ul105 SHA verified
  against ARTIFACTS (1536c2cc...). Board still needs one hand on the power key.

## 2026-12-04 21:3x two runtime knobs checked for the choppiness, and what each one costs

- `machdep.native_gop_fence_deadline` is the runtime half of the 120 Hz fence wait (`NativeGopDisplay.cpp:1162`, registered only
  when `deadlineControlAvailable(fDpuModeHz, fRefreshHz, fFlipMode, fGpuFences && fGpuFenceSymbol)`), and `docs/drivers/m120-throughput.md:176`
  already lists 0-vs-1 as a test arm. It cannot be run as a runtime A/B on the installed set: `out/adt/piano-k27-ul96identity.adt`
  carries `native-gop-display-flip-lossless=1`, `native-gop-display-hz=120`, `native-gop-display-shot=1` and no
  `native-gop-display-gpu-fence`, so fences are off and the OID is never registered. A fence arm therefore needs its own ESP
  (`--arg native-gop-display-gpu-fence=1`), i.e. a set, not a sysctl - and it changes the whole fence path, not one sleep, so it
  goes after the panel has read the 2-of-3 shape on the locked set, not before.
- Nothing under `tooling/` reads that OID today, so no leg is quietly grading against a knob that does not exist.
- The late-completion mechanism (`DpuFlip` `waitLatch()` blocking the swap thread, `package/PianoDpu/DpuFlip.cpp:382`) is a code
  change, and `docs/results-2026-12-04-the-flip-path-latches-two-thirds-of-the-vsyncs-and-the-copy-path-halves-again.md` says so
  itself: the flicker has to be caught while it is on the panel before a code change is worth a flash. Left as-is on purpose.

## 2026-12-04 21:4x correction: the fence knob exists on this unit, and the arm is built

The note above ("two runtime knobs checked") got the fence control wrong: fences default to **on** (`NativeGopDisplay.cpp:920`),
the boot line does carry `piano-dpu=2 piano-dpu-flip=4`, and captured boots print `120 Hz GPU fence poll:
machdep.native_gop_fence_deadline=0 (root writes 0/1)`. The ADT grep that "showed" the opposite was reading a place that does
not hold the whole boot line, so its silence proved nothing. Consequence: the choppiness has a runtime single-variable arm, and it
is now wired - `fullscreen-leg -FenceAB` (refuses when the OID is missing or the write does not read back, puts the value back),
`daily-checks -FenceAB`, asked for by `overnight-suite`, rowed in `acceptance-summary`, pinned by
`tooling/native/tests/test-fence-arm.ps1`. Full write-up:
`docs/results-2026-12-04-the-installed-set-does-register-the-fence-deadline-oid-so-the-choppiness-has-a-runtime-arm.md`.

## 2026-12-04 21:5x in-process calls that splatted an array were binding positionally

Found while running the new fence arm against a dead board: `& some.ps1 @('-Board', $Board, '-SshPort', $SshPort)` does **not**
bind by name - array splatting is positional, so the child's first parameter took the string `-Board` and its second took the
board address. Four sites were built that way and all four are legs the owner's two reports depend on:
`fullscreen-leg -GlassAB`, `element-fullscreen-round -GlassAB`, `daily-checks -Pulse` and `daily-checks -Controls` (the two
"controls invisible until hover" legs). `switch-round`'s python calls are fine - a native command really does take argv - and
`switch-round`'s wifi-verify call already used a hashtable, with a comment recording the earlier accident where a round read
PASS because the marker never reached the verifier. All four now splat hashtables; `test-splat-binding.ps1` scans every leg for
an in-process `.ps1` call that splats an array (mutation-checked on two of the four), and the fence summary line now carries a
refusal instead of a blank. The `logs\` prefix lost in the fence summary by the same patch is back.

## 2026-12-04 21:4x the two controls legs run for the first time, against a dead board

`pulse-controls-check.ps1` and `control-on-panel-check.ps1` were driven through the same hashtable splat daily-checks now uses,
with `-Board 127.0.0.1 -SshPort 2`: each printed its own header (its own Tag, the panel address, its own defaults - the controls
leg names the control it grades as "volume" and the real page URL), then failed cleanly with exit 1 on the refused ssh. Before
the splat fix these two could only have bound positionally, so their first real run would have been their first run ever; now
the only thing they are waiting on is the panel.

## 2026-12-04 22:2x 状态（压缩后先读这段）

- 目标不变：piano 原生 macOS 27.3 日用可接受 + HyperOS 3.0.309 保留；验收一项都没盖章（三次冷启动、两轮往返、写盘中硬复位、
  正常重启自愈、GPU/动画、触摸轴、音频、Data 读回全部仍缺面板证据）。
- 板子现在活着：`192.168.31.98:2222` ssh 可读（`ioreg -l -n PianoAudio` 有整行）。之前"park、只能长按电源"的判断对这台机器
  当前状态不成立。
- 装机集 ul102 实测：`piano-audio-live` 停在 `0 live reads)`，没有 `; guard ` → 64ff6576/6c0536d0 都不在板上；
  `piano-audio-guard-recover` 不在 `kern.bootargs`。掉声不是复发，是从来没刷进去。见
  `docs/results-2026-12-04-the-sound-fix-was-never-on-the-unit-and-every-live-driver-read-was-reading-nothing.md`。
- 别照抄我一句话：`sysctl kern.bootargs` 看不到 `piano-touch-flip=2 piano-dpu-flip=4 piano-touch-stage=7`，因为
  `piano-long-boot-args=1` 把尾巴另放；镜像里在（`rg -a` 直接搜 .img 可证），`check-daily-args.py` 读构建记录也判 PASS。
- 正在跑：`logs\ul110-flash.log`（esp-write-round，ul110-audioguard `d1532bc6838af196d30df33b24912d8b711b4ca03519372614832618fa50a51b`，
  kc `c29500e6…`，主机 `PASS dsplink: 431 checks`，比 ul105 只差 kernel.macho/.adt/unixnu.toml 三个文件，preset `placed: true`）。
  起来第一件事：`tooling/native/set-carriers.ps1 -Tag ul110` 要看到 `audio-charger-hold: PRESENT`；在此之前任何掉声都不算判据。
- 被我杀掉的等待链（要重启请自己决定顺序，别和我的 ul110 撞车）：chain-ul106.ps1、chain-damage-ab.ps1（ul109 damage 臂）、
  daytime-audio-legs.ps1。capture-com -Resident 还在跑。
- 机主两件事仍未判：全屏切换动画卡 + 切几次掉声；白色控件不悬停不显示（ul109 的 `native-gop-display-damage=0` 才是能看见
  "整块区域根本没重算"的那条臂）。音频实机只在 09:00-22:00。

## 2026-12-04 22:5x 补：三扇进 fastboot 的门都实测关着
见 docs/results-2026-12-04-three-software-doors-into-abl-fastboot-all-came-back-as-the-installed-system.md。ul110 已就绪未刷；唯一缺口是一次物理断电进 fastboot，之后 esp-write-round -FromAbl 接手。

TASK.md - 2026-12-04 23:55 快照（压缩后先读这段）
目标不变：piano 原生 macOS 27.3 日用可接受 + HyperOS OS3.0.309.0.WPYCNXM 保留 + 无人值守双向切换；判据 tooling/native/acceptance-summary.ps1，全部条目仍未盖章。
已达成（本轮）：ul110-audioguard（音频保护，ESP d1532bc6...）第一次真正上板并开机，串口与校验台账都读到 guard；校验台账四类"读空"修完（12 个主机测试全绿，提交 48c5e437..c25bdce2）；ul112-damage0（白控件臂，sha 0507920d...）已构建并 scp 回 out/persistent。
下一步（按序）：1) 板子若又停在半重启，先等它自己回；2) 早上窗口跑 tooling/native/fullscreen-leg.ps1 -GlassAB -FenceAB 与 overnight-suite -Legs all（09:00-22:00 才允许出声）；3) 白控件 A/B：fastboot 一出现就 flash-on-arrival/esp-write-round -FromAbl 刷 ul112-damage0，然后 set-carriers -ConsoleLog <本轮抓取>；4) 写 k27 0083（重启喂狗总预算 = piano-restart-failover 秒数，超了就停止喂狗让 32 s 咬）：见 docs/results-2026-12-04-midnight-a-restart-asked-for-on-ul110-parks-the-board-twice-and-no-watchdog-bites.md 最后一节，Mac 上 K27_DIR/PIANO_K27_TREE 树 + tooling/k273/prepare-k27-tree.sh 重编，内核约 1.5-2 h。
不要做：不要重复证明"音频修复没上板"（已上板）；不要用不带 -ConsoleLog 的 bootlog 判决；不要在 fastboot 之外重写 GPT/Data。

TASK.md - 2026-12-05 00:5x 快照（压缩后先读这段）
目标不变：piano 原生 macOS 27.3 日用可接受 + HyperOS OS3.0.309.0.WPYCNXM 保留 + 无人值守双向切换；acceptance-summary 全部条目仍未盖章。
本轮新增（已 push，提交 1f475012）：k27 0083 补丁 piano-restart-budget（重启超过 piano-restart-failover 预算就停止喂狗，32 s 咬；piano-restart-wdt-budget=0 保留 0082 行为）；kernel-k273-0083-s0001-native.macho sha 05ddcf72654683361ee0c952ba4693bdfe953fa422fa0103a0692318a07e8312；主机测试 test-piano-halt/guard/pm 在 Mac 全绿；docs/halt.md 与 patches/k27/README.md 加行；docs/results-2026-12-05-k27-0083-...park.md 记录设计与证据。
Mac 构建机已对齐：~/Codex/upstream-tip 现在 checkout 到 piano-tip = 1f475012（原来 detached 在 85b25742 且工作区靠手工拷贝；13 个 tracked 修改与 tip 逐字节相同，tag pre-align-20261205 保留旧 HEAD）。Mac 到 github.com 443 不通，只能用 Windows 生成的 git bundle 同步（logs\align-tip.bundle）。
构建产物：ul112-damage0.img（sha 0507920d...）仍未上板；ul113-budget（0083 kc + ul112 payload）在 Mac 用对齐后的 tooling 重建 kc 中（logs/build-ul113b-kc.log，会跑 audio 主机测试），完成后 build-k273-esp.py --base out/persistent/ul112-damage0.json --entry macos --kc out/k27/kc-k27-native.bin --adt out/adt/piano-k27.adt --name ul113-budget --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data。
板子状态（重要）：00:30:10 由 android-door-chain 的一次误触发（我给脚本传了 -?，它当参数跑了）在 macOS 里发出 shutdown -r now；结果是又一次 park：内核继续打 PianoPower/PianoA830，userspace 全死，ssh TCP 开但 banner 超时，console 没有任何 piano-halt / piano-restart-failover 行，fastboot/adb 都不出现。0082 的无界喂狗正是 0083 要治的形状，这次是本机第一手复现。park 预计自己结束（23:41 那次以新 kern.boottime 结束）。
门：本轮再次确认没有软件门进 ABL。piano_set_restart_reason 是 static，只有启动参数 piano-reset-to、guard、PianoDwc3 reset 三个调用点，没有 sysctl OID；machdep.piano_bootflag=161 写了也没把下次启动送到 HyperOS。上游 SKILL.md §97 自己写的逃生口就是长按 power+音量下 15-20 s（ABL 永不被写）。所以：镜像备好，flash-on-arrival.ps1 盯 fastboot，一次按键就能全自动刷完并回读。
下一步：1) ul113 出来后 scp 回 Windows，记 ARTIFACTS.md，起 flash-on-arrival -Esp out\persistent\ul113-budget.img -Expect <sha> -Tag ul113 -Minutes 720；2) 板子回到 macOS 后把 park 证据写进 docs/results-*；3) 白天窗口（09:00-22:00）跑全屏/音频/白控件/触摸四臂。
不要做：不要再给有副作用的脚本传 -?；不要用不带 -ConsoleLog 的 bootlog 判决；不要再重复证明"音频修复没上板"。

00:5x 更正与进展（同一夜）：park 自己结束并落在 ABL fastboot，因为 ABL 把 slot a 的 retry 花光并标成 unbootable（retry 0、unbootable yes、successful no）- 这就是无人值守能用的门，代价是槽预算，用完必须修（fastboot --set-active=a 把 unbootable 清掉、retry 回到 7；successful 交给 maint-session 的 slot-success-crc）。ul113-budget.img 已在 Mac 建成并 scp 回 Windows，sha256 9f0af4137cecd1c25956804a42829524fb5340caa82db09bbdbaeaac757b3a1a（0083 kc + ul112 payload，store 仍是 linux_data LBA 117735999-124027647、seed b2583ea517732505）；建 ul113 需要 PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json 与 --root-part linux_rootfs，否则 check_store_size 会按参考机几何报 117998394。maint-session 正在同一个 maintenance shell 里跑 maint-boot map backup slot-success-crc esp-final check maint-exit（--esp/--esp-final ul113-budget.img，日志 logs\ul113-maint.out）。

## 2026-12-05 01:3x 快照（压缩后先读这段）
目标不变：piano 原生 macOS 27.3 日用可接受 + HyperOS OS3.0.309.0.WPYCNXM 保留 + 无人值守双向切换；acceptance-summary 仍未盖章。
本轮（主机侧，纯静态，已 push）：镜像级回归门。`configs/image-carriers.json` + `tooling/k273/check-image-carriers.py`（流式扫 ESP 字节，
required 缺一条退 3）；`esp-write-round.ps1` phase 0 加 FAIL-0b（丢批准参数）/FAIL-0d（代码不在镜像里）与 `-AllowCarrier`；
`configs/daily-boot-args.json` required 加 `piano-audio-guard-recover=3`；`acceptance-summary.ps1` 多两行；
`tooling/native/tests/test-image-carriers.py` 九条全绿（含逐条 mutation、跨块计数、两个目录的 id 漂移、writer 是否真调用）。
判决与证据见 `docs/results-2026-12-05-the-image-is-what-carries-a-fix-so-the-bytes-are-now-checked-before-the-cable-is.md`：
ul102 两枚 needle 全缺，ul103/105/106/109 也缺 charger-hold，ul110/112/113 全 CARRIED —— 掉声是「镜像从来没带过 guard」，
不是 guard 被改坏；而全屏腿一直在 ul102 上判分，所以那批 FAIL 读的是没有 guard 的驱动。
板子：00:51 ul113 的 maint-session 停在 esp-final 预检之后，ESP 未写（备份/槽 CRC/store 三项 ok，LUN4 GPT bit54 已写并回读）；
01:3x ssh 2222 超时、fastboot 空。`ul113-budget.img` `9f0af4137cecd1c25956804a42829524fb5340caa82db09bbdbaeaac757b3a1a` 两道新门都过，
`flash-on-arrival -Esp out\persistent\ul113-budget.img -Expect <该 sha> -Tag ul113` 盯 fastboot，一出现就全自动写完并跑 set-carriers。
白天窗口（09:00-22:00）四臂照旧：`-GlassAB`（玻璃那条现在有 `glass-arm.ps1` 的落地判决，两帧全同记 missing 而不是记结论）、
`-FenceAB`、damage=0 臂（就在 ul113 的 payload 里）、触摸轴；掉声那条腿读 `machdep.piano_audio_ledger` 与 `; guard ` 尾巴。
不要做：不要把「镜像里没有这条代码」再当成代码回归来查；不要在 esp-write-round 上随手加 `-AllowCarrier`。

## 2026-12-05 01:5x 快照（压缩后先读这段）
板子仍不在线（ssh 2222 超时、fastboot 空、console resident 0 端口）。`flash-on-arrival -Tag ul113 -Minutes 720` 在跑（PID 见 logs\ul113-arrival.log），
`chain-after-write -Tag ul113 -Prefix ul113acc` 排在它后面：写完 → overnight-suite(legs all) → acceptance-summary → daytime-audio-legs。
本轮新增（主机侧，已 push）：`tooling/native/board-up.ps1` 修掉 18 个脚本共用的「板子回答了」假判据（PowerShell 的 ErrorRecord 会回显出错那行，
里面就有 `echo UP`，`-match` 不分大小写 → 超时=有回答；esp-write-round 的 FAIL-4 与 set-carriers 的 UNREACHABLE 因此从来没有生效）；
`tooling/native/tests/test-board-up.ps1` 用真实失败原文判分并钉住漂移；`tooling/native/chain-after-write.ps1` 补上「写完之后没人跑验收」这一段。
证据：`docs/results-2026-12-05-a-board-that-timed-out-read-as-answering-because-powershell-quotes-the-line-that-failed.md`。
新发现的顺序问题：`ul106-touchinject.img` 缺 audio guard（ul105 payload），所以注入轮 `chain-ul106.ps1` 现在不许跑；
要先在 ul113 的 payload 上重建带 `piano-touch-inject=1` 的 ADT（Mac：PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json、
--root-part linux_rootfs，ADT 尾巴那条参数看 ul106 的 ARTIFACTS 记录）。
下一步：1) 盯 ul113 的 fastboot 窗口，写完成败看 logs\ul113-flash.log（新的 FAIL-0b/FAIL-0d 门 ul113 都过）；
2) 白天窗口看 -GlassAB 是否 `glass arm landed`、damage=0 臂的白控件、`fs: transition` 的空桶、`sound:` 那一行；
3) Mac 上把注入 ADT 做出来（只在注入轮用），再谈 chain-ul106。
不要做：不要给 chain-ul106 直接传 ul113（它要的是带注入 OID 的 ADT）；不要把 `-AllowCarrier` 当默认值。

## 2026-12-05 01:45x 快照（压缩后先读这段）
板子仍不在线（用 board-up 的判据实测 answering=False；fastboot 空；resident 抓取 0 端口）。
无人值守链路现状：`flash-on-arrival`(pid 113156) → `chain-after-write -Tag ul113 -Prefix ul113acc`(pid 124756) →
overnight-suite(legs all) → acceptance-summary → daytime-audio-legs；串口常驻抓取改由带看门狗的 supervisor 跑
（pid 105940 父，子进程每 30 s 一跳，`logs/usb-console/resident/supervisor.log`）。
本轮新增：`capture-com.ps1` 的 resident 看护（父进程不碰串口，子进程 `-Supervised`；`Test-ResidentStall` 四态；
`SupLog` 不再撞 `sl` 别名；段文件按 CreationTime 认）+ `tooling/native/tests/test-capture-watchdog.ps1` 十条全绿
+ 实跑杀掉并续上任沉默子进程两次。证据 `docs/results-2026-12-05-the-resident-capture-went-silent-for-thirteen-minutes-and-nothing-was-watching-it.md`。
下一步不变：1) ul113 的 fastboot 窗口（新的 FAIL-0b/FAIL-0d 门它都过）；2) 白天看 glass 臂是否 landed、damage=0 白控件、
`fs: transition` 空桶、`sound:`；3) 注入集要在 ul113 payload 上重建带 `piano-touch-inject=1` 的 ADT 才能跑 chain-ul106。
不要做：不要在早上把常驻抓取再开一份（两轮会抢 COM5）；不要把 `SL` 这种两字母函数名当安全名字。

## 2026-12-05 02:0x 快照（压缩后先读这段）
板子仍不在线（answering=False、fastboot 空、抓取 0 端口）；无人值守三段都在跑：flash-on-arrival(113156) →
chain-after-write -Tag ul113 -Prefix ul113acc(124756) → 常驻抓取 supervisor(105940 + 子进程，supervisor.log 记着)。
本轮新增（主机与构建机侧，已 push）：ARTIFACTS 补 ul113-budget（sha 9f0af4137cecd1c2...，三道门都过）与新构建的
`out/persistent/ul114-touchinject.img`（sha 7cc00e8af2e1d9e3...，基 ul113 + `--arg piano-touch-inject=1`，与 ul113 只差
kernel.macho.adt 与 unixnu.toml，尾巴 1039 B 里 inject/damage=0/audio-guard-recover 三条都在，daily PASS、carriers 三条 CARRIED）；
`chain-ul106.ps1` 默认集与写回集都换掉（注入集 ul106 缺音频保护，判分无效；写回集改成日常集 ul113）。
下一步：1) 等 ul113 的 fastboot 窗口；2) 早上看 glass 臂是否 landed、damage=0 白控件、`fs: transition` 空桶、`sound:`；
3) 验收绿之后再跑 chain-ul106（它现在会刷 ul114 并在结束后把 ul113 写回）。

## 2026-12-05 02:20 快照（压缩后先读这段）
ul113-budget（sha 9f0af413...）已写入并读回校验通过，板子在 macOS。arrival 轮之后卡住不是板子的错：共享探测 ask 里的
`printf "PO%s\n"` 被 Windows PowerShell 5.1 重拼成 PO%sn，板子答 PONGn，全树 Up/Wait-Board 同时失明（FAIL-4，见
docs/results-2026-12-05-the-board-answered-and-the-capture-was-unreadable-two-instruments-that-read-nothing.md）。已修并钉住
（9b18ce38）。set-carriers 读实时常驻抓取时被自己的写者挡在门外（ReadAllText 要 share=Read），carrier 全记 NOT ARMED；已按写者声明的
share 打开并加重试（f13d5716），实测读到 1,579,219 字符。
验收链已手动重启：logs\ul113acc-manual.log → set-carriers（带本轮抓取）→ overnight-suite -Prefix ul113acc -Legs all（02:15 已在
cold1）→ acceptance-summary → daytime-audio-legs（09:00-22:00 才出声，含 -GlassAB/-Backdrop/-FenceAB）。主机测试 15/15 绿。
本轮另外新增（9a229f20）：fullscreen-leg 用驱动自己的 piano-audio-live 括住整轮，打印 `audio feed:`，验收表新增
`the driver keeps feeding the speaker through the churn`；第二班次补齐 10 个 daily 开关，owner 提的玻璃特效第一次真正被 A/B。
下一步：1) 早上看 ul113acc-acceptance.md 里 damage-copies-off、glass arm landed、`fs: transition` 空桶、`audio feed:`、`sound:`；
2) 之后再跑 chain-ul106（注入集 ul114，元素全屏那一轮才是报障页面本身），不要和日常轮并行；3) 若 glass 与 damage 两臂都不改变白控件，
下一个候选是元素全屏的层序（569e4696），不是 alpha。
不要做：不要再给有副作用的脚本传 -?；不要在链路跑的时候另开第二份 COM 抓取；不要把 -AllowCarrier 当默认值。

## The next round can already be run quiet

`cold-boot-round.ps1 -Quiet` asks the user session to leave (`pkill -TERM -u piano`) before the restart is asked of the
board, so the teardown has nothing left to wait on; `overnight-suite.ps1 -QuietColds` forwards it to all three cold legs
and `resume-and-accept.ps1 -QuietColds` forwards it again, so the morning run is one command:

```
tooling/native/resume-and-accept.ps1 -Tag ul115resume -Legs all -SkipFlash -QuietColds
```

It waits for the board, takes it to macOS, checks the command channel, then runs the legs and builds
`logs/ul115resume-acceptance.md`. The comparison to judge the fix by is the `Userspace teardown took:` line against the
71007 ms above: anything inside launchd's stall window ends in `piano-psci-halt: PE_halt_restart(1)`, and anything that
still times out is a stalled driver rather than a busy desktop - the first candidate being the audio guard this image is
the first to carry.

## 2026-12-05 03:5x ???????????
03:4x ??????????? ul113 ????? `piano-restart-failover=120`?0066 ?????? boot-args?PE ?????????
?? `boot_args.py` ? LEGACY_READERS ??? `ul115-failover.img` ????/???????? `ul113-budget.img`?9f0af413...??
???????opts-0 ? `reboot(2)` ?? `reboot_kernel`??????? arm() ????????arm ????????
`piano_restart_failover_at != 0` ????????? boot ? 02:15 ???? arm ?????????? patches/k27/0084 ???
?arm ???????? + reboot_kernel ??????? Mac ??? KC????? `Armed`/`BITTEN`/`restart budget:` ???
?????? MISSING??????????`ul114-touchinject` ???PE ???????B ?????????????
???? park????? 15-20 s ???????????????? ul113-budget.img?

## 2026-12-05 03:4x ???????????
????????`piano-restart-failover=120` ??? ADT ???????? 1194??? k27 0066 ? 1023 B ??????? 0082 ?
`arm` ?????? 0????????????02:15 ? park ????????????????? `LEGACY_READERS`?boot_args.py???
`test-boot-args-length.py` ?????? `out/persistent/ul115-failover.img` sha `dd60b0af88e1710f...`?? ul113?payload ??????
? 727/? 991?failover ???? 618?daily PASS?carriers ?? CARRIED?????????????? `BITTEN`/`Armed`
?restart-evidence.ps1???? `restart budget:` ????????`tests/test-restart-evidence.ps1` ????????supervisor 136108??
????1) ??????? 15-20 s ????2) `flash-on-arrival -Esp out\persistent\ul115-failover.img -Expect dd60b0af...`?
3) ?????? `piano-restart-failover: a restart that is still here 120 s later`?4) ?? `shell ? detached`??? `RESET` +
teardown ??? 71007 ms?5) ?? 09:00-22:00 ? daytime-audio-legs??????? chain-ul106???? ul114??????

- 2026-12-05 04:5x 本轮做完：玻璃臂实测（面板 `changed=6`，只有时钟，证明这一臂没落地，且机制上管不到网页像素）、`Take-Shot` 丢返回值导致所有 grading 变用法错误（已修）、新增 `-Mse` 流式 clip 臂并接进 `daily-checks 13d`/`overnight-suite`/验收表。下一步：1) 板子回来后由 `flash-on-arrival`（PID 70488）把 ul114 注入集写进去；2) 注入活了就跑 `-Mse` 与真页面两臂（window / element fullscreen）；3) 09:00 后才跑掉声腿（`fullscreen-audio-round -HealS`）；4) park 的读数等 0084 那发内核。
- 2026-12-05 05:2x: 掉声那一轮加了两条判决（驱动原话 + 停声后能否再起流）并接进验收表；重启一律走 launchd 定时门（restart-door.ps1 + test-restart-door.ps1 绿）；suite-on-board 已挂，板子一进 macOS 自动跑 overnight-suite。板子仍是 04:14 停车态，等人长按电源 15-20 s 后短按。提交 9133e677 e31f6b56 d09f4a00 19726052。
- 2026-12-05 05:5x: 控制台 reset 现在自带兜底（ResetDoor.h + host test 绿，322a3c95）；ul120 仍先上，door 是下一发 ul121。
- 2026-12-05 06:0x: ul121-resetdoor.img `39984e1a…` 建好并回传（kc `8413ac8a…`，door 链接成功）；装机顺序改为 ul121 先上、ul120 回退；park-exit + carrier needle + suite 接线落地，两个 watcher 已重挂（到 ~11:15/~11:25）。
- 2026-12-05 06:4x: 掉声真因写死=AudioLive 的 late-stop 一生计数（`e10d8197`，host 两轮 exit=0/17 PASS/`PASS live: 1030388 checks`）；开机自证声明 + `set-carriers` 第 4 枚机上 carrier `late-stop-run`（`-SelfTest` 四枚绿）；ul122-audiolarun.img 最终 `c5a62359…`（kc `1326043a…`，check-daily-args PASS、六枚 image carrier 全 CARRIED、Windows 回传同 sha）；arrival(`-Tag ul122b`, ~11:3x) 与 suite-on-board(`-Prefix ul122`, ~11:4x) 各一只在等；park-exit 证明这发带 door（下次停车可主机结束）。板子仍是 04:14 停车态，等的还是长按电源 15-20 s 后短按。
- 2026-12-05 07:2x: parked-alive 出不来（uptime 11153→12231 s，机上那发早于 door），只剩长按电源；常驻抓取 supervisor 自我复制已修（`b40b3f16`+`4c1e3f40`，测试 14 ok），三枚 watcher 重新武装到 22:2x。

## 2026-12-06 08:1x ritual state (post-compaction read this first)
- Goal: native macOS 27.3 on piano, HyperOS 3.0.309 kept, unattended dual-boot acceptance (3 cold boots, 2 round trips, Data read-back, normal-restart + hard-reset recovery, v2 daily rows). Nothing may require owner buttons.
- Installed: ul133-failoverreset (ESP ab6df823..., kernel 0084). Ready to flash: out\persistent\ul134-stackshot.img eef05ab8... (kernel 0085 stackshot fix; one command: tooling\native\esp-write-round.ps1 -ESP ul134-stackshot.img -Expect eef05ab8f825d5223a32cb2e144945226b706c3c85273db68e41caf54a267b23 -Tag ul134 -ViaFastboot).
- Blocker now: board unreachable since 07:49:35 console reset (no USB/COM/net at all, 08:0x). Hypotheses: off-state, ABL pre-USB hang, or a queued console line (the 07:41:24 reset fastboot written 3 s after reset) executing on the next boot. Watcher logs\ul134-awake.log (4 h) + resident capture + flash-on-arrival NOT armed (arm only when the board is seen).
- Facts learned today: reset fastboot from a healthy installed boot lands in macOS twice (boot-guard row 92 wrong); piano-bootflag-write=1 IS on the line; SDAM 0x7100 byte 0x48 restart-reason path exists in PianoDwc3 (line ~599/876) and says so on failure - capture the door output (fixed a5b3493c, -OutFile logs\<Tag>-door-com.log).
- Next kernel/kext round after ul134: flush the console RX FIFO at command-thread start (queued lines must not run on the next boot); fix the 71 s userspace teardown stall; then the skinband clamp that pins the GPU to 222 MHz (owner lag).


## 2026-12-07 evening: upstream read finished, one pull request taken

- Upstream main is still `f51637c9` (v0.2.2) and already merged; openarmboot pin is their tip. The rest of upstream is the pull
  queue plus the Metal lane. Triage and evidence:
  `docs/results-2026-12-07-the-rest-of-upstream-is-the-pull-queue-and-the-metal-lane-and-only-one-item-was-takeable.md`.
- Taken: pull/14 -> `patches/armcpu/0008-serialize-spi-ipi-configure.patch` + the 8-thread case in
  `tooling/k27/test-armcpu-idle.py` (commit `0879316c`; test green on the desk Mac, 5/6 with the 6th needing K27_RECIPE_DIR).
  It cannot reach this tablet yet: `patches/armcpu` enters the plan only with `standalone=True`.
- Not taken: pull/12 (our 0090/0094 already; only their test is new), pull/11 (superseded by our AppleKeyStoreState work),
  pull/10 (already in via `kext/PianoFairPlayStack.json`).
- Metal lane is overdue per tracking rule 3: translator `624bab39` is 10,194 behind `steelbrain/metal2vulkan master`, adapter
  `c68f9a1d` is 243 behind `UniXNU/AdrenoMetal main`. The bridge carries 76 patches over 82 files: a rebase project.
- Correction: the GPU sits at 222 MHz because the demand table says level 2 (`cap_mhz=1050`, `skin_ok=1`), not because of the
  skin band. Next round: the R3b demand ladder, then the rebase plan, then the kernel route (blocked at k27 0058 /
  `serial_console.c:534`, which needs the private-tree pstore block).
