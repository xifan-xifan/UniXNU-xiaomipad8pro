## 2026-12-06 23:2x three cold boots and two PC-side switch rounds pass on ul141; the tablet-decided switch fails for a reason that is already documented

- ul141-gpuview acceptance so far: `cold1/2/3` PASS (marker MD5 read back, boot time advanced), and both PC-side round trips PASS in all
  four legs (`logs/switch-rounds/1206-2254*`..`1206-2305*`, HyperOS still `OS3.0.309.0.WPYCNXM`, `slot a: successful=yes retry=6`).
- `device-switch-ul141acc2dv1-android` FAILed at 23:14 (`HyperOS did not come up, the flag did not reach the selector`): the flag was
  written and read back as `0xa1: default macOS, next boot once: Android`, and the board came back into macOS eight minutes later. This is
  the condition recorded in `docs/results-2026-12-05-the-installed-boot_a-carries-no-selector-so-the-one-shot-flag-has-no-reader-and-the-switch-goes-through-the-pc-side-boot_a-swap.md`:
  the installed `boot_a` (`df6d5a18...`) is the v6 persistent loader with BootShim + FD only, so the one-shot SDAM flag has no reader on the
  device side. Making the tablet decide for itself means packing the selector into `boot_a`'s kernel field (`tooling/switch/pack-selector.py`)
  plus the FD patch its menu actions need, and flashing that - a persistent write on the previously attempted `--selector-r1` gate, not a
  leg that can be re-run.
- Three bugs in the acceptance record itself, all fixed and host-tested: PowerShell names are case-insensitive, so the tablet-menu loop's
  `$d` wiped the repo root in `$D` and the skin-feed row claimed there were no console captures while four were on disk (it reads PASS now);
  a pass with any ssh refusal crashed on `$chHits.Count + ' ssh refusals'` (int + string converts the string); and `ReadAllText` threw on a
  log the runner still holds open, which is why the record died mid-write at 23:1x.
- A queue is wired to the acceptance runner and starts the moment the board is free: `daily-checks -Tag ul141daily2 -Fullscreen -FlipAB -Ramp`,
  the real-page white-control verdict with the `@file` harness, the widget supply experiment (`seserviced` + chronod restart), the churn audio
  arm, the GPU thermal feed, the carrier ledger, the touch flip, element fullscreen with both flip arms, the backdrop arm, and one more cold
  boot so the restart-budget row quotes `kern.bootargs`.

## 2026-12-06 22:5x two translucent complaints, two different problems: the widget plate is missing supply, and the cold round stops waiting for a bite that cannot come

- Panel shot taken without a hand on the tablet (`/usr/local/bin/gop-shot` over ssh, `out/shots/glass-desk1.png`, 3200x2136). The calendar plate is not a lost repaint: it carries ChronoCore's own placeholder art (dashed grid, circle with a minus), which is what the desktop
  shows when a timeline never arrived.
- Corrected a wrong conclusion of ours with a stock Mac: macOS 27.2.1 / 26B131 on `mac-lan` has the same `CoreServices` widget inventory
  (`WidgetKit Simulator.app`, `WidgetRenderer_Activities.app`), no `CoreServices/Widgets`, and the same nine `chrono|fuse|widget`
  PrivateFrameworks including `FuseBoardServices` and no `FuseBoard`. Apple ships no Default-domain `WidgetRenderer` on macOS either, so
  "our system volume lacks the content host" was wrong: on macOS the widget's own `.appex` process is the host, and the tablet runs
  eighteen of them but never `CalendarWidgetExtension`.
- Where the chain stops: chronod waits 30 s on `LNFetchOptionsDefaultValueConnectionOperation` (`INCWidgetIntentProvider ... Failed to load
  default values`, `LNConnectionErrorDomain Code=1014`) and then parks the widget with `Lazy refresh timer fired - no pending work`. On the
  Mac that connection is answered by `/usr/libexec/seserviced`; on the tablet the binary, the LaunchAgent and the `gui/501` job are all
  there with `active count = 0, state = not running`, and `launchctl kickstart gui/501/com.apple.seserviced` brings it up and keeps it up.
  `tooling/native/widget-host-check.ps1` now reports that supply state and takes `-Fix` to start the job, restart chronod and ask again.
  Written up in `docs/results-2026-12-06-the-widget-content-host-is-the-extension-itself-and-the-calendar-is-stuck-on-app-intents-defaults.md`.
  Built, to be run: whether a live `seserviced` actually gets content onto the plate.
- The bilibili controls are not that problem (WebKit content, no App Intents in the path). The blocker for grading them was the harness
  losing its probe script through ssh + a nested `sh -c`: `-E` now also takes `@path`, new binary `21374b07e05265fa20889928a9689c4b8d2171751e37e9a017ea77f07d272215`
  recorded in `artifacts/ARTIFACTS.md`, pushed as `e2cd995f`. The real-page verdict is the first leg to run when the board is free.
- `ul141acc-cold2` in `door` mode spent its whole 1500 s waiting for a boot-guard bite that cannot come on a boot that reached healthy
  (`sysctl machdep.piano_boot_guard` answers `healthy ... holders guard; 118 pings, longest gap 10.0 s`). The leg now reads that line and
  closes in about 2 s with it as the reason (`607892cf`, verified on the tablet at 22:43). The suite is resumed with `detached` for cold2
  and cold3 (`logs/ul141acc-resume.log`): cold2 PASS 22:47 (marker `d13746c5...`, boot 1796568385 after 1796568209), cold3 running, then
  the two switch rounds, the device-side menu rounds and the dirty hard reset.

## 2026-12-06 22:1x the GPU sandbox was the door: one boot argument and the hidden seed copy, and Safari paints all 15 primitives

- Installed set is now `ul141-gpuview.img` (`26069e64...`), `ul140-failover600.img` plus `sheng-gpu-addon=1` and nothing else: the k27
  kernel shows `/private/var/ngpu/addons` as a read-only bindfs union view over `/System/Library/Extensions`, the one plugin directory
  GPUProcess.sb may map, and `/Library/GPUBundles` (searched first by IOGPU) is hidden on the store, so sandboxed helpers load the very
  same plugin bytes (`630786a49a455274...`).
- Proof on this boot and after a normal restart (202 s down): `ink-ladder-check.ps1` = `all 15 primitives reach the panel`, was
  `4 of 15`; `tooling/native/gpu-view-check.ps1` = five legs green; bilibili's white header icons show with no pointer on them.
- Found on the way: `check_store_size` refuses the installed store (117735999) because `common.DATA_LAST` predates this tablet's ESP
  being appended at LBA 124289792 (linux_data then ends at 124289791). `build-k273-esp.py --carried-store` keeps the recorded window
  (24b63d0d, test added); `c0310e23` reads the flip counters from the resident console capture.
- Still open, unchanged by this fix: desktop widgets have no content host at all (`FuseBoard.framework` and `WidgetRenderer` are not on
  this system volume, `chronod` logs `[com.apple.chrono:placeholder]`), the owed rows listed below (touch ud/lr, the shutdown stall, the
  fullscreen audio arm, flip A/B, `acceptance-summary -Prefix ul141`), and the harness `-E` leg that has to take its JS from a file.
- Written up: `docs/results-2026-12-06-the-gpu-sandbox-was-the-one-door-between-safari-and-the-adreno.md`.

## 2026-12-06 21:0x native apps reach the glass, the whole native chain paints every group, and the four web primitives are now WebKit's own problem

- The wall that closed off layer-tree work is retired: a binary exec'd over ssh never draws, but `launchctl asuser 501 open <bundle>.app` does. Instruments added: `tooling/native/ink-host{.ps1,/main.m,/build-on-mac.sh}` (16 graded cells: eight CoreGraphics primitives into the window's own surface, eight CoreAnimation groups), `tooling/native/cg-alpha-headless.m`, `tooling/native/cg-surface-alpha.m`.
- On `ul140-failover600.img`, minutes apart on one boot: `ink-host-check.ps1` says `verdict: all 16 primitives reach the panel` (153 for a .6 group, 163 for nested .8x.8, masks and blend isolation exact) while `ink-ladder-check.ps1` still says `4 of 15 ... 2 opacity .6, 3 parent .6, 10 mask-image, 15 blend screen`. Also ruled out this turn: the flip-vs-copy display choice (`machdep.native_gop_flip_lossless=0`, verdict unchanged, value restored), CoreGraphics' rasteriser on this board (byte-identical to the build Mac, both in malloc and in IOSurface memory).
- Written up: `docs/results-2026-12-06-a-native-app-reaches-the-glass-and-every-coreanimation-group-arrives.md` and `docs/results-2026-12-06-the-cpu-paints-every-group-on-this-board-into-malloc-and-into-a-surface.md`. Pushed as `365a34b7` and `75c76e33`.
- Open defect, unfixed and unproven as the cause: the sandbox denies `com.apple.WebKit.GPU` the `file-map-executable` of `/Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/...`, so Safari's GPU process never loads our Metal driver while any uid-501 process does (`piano-metal-devices` answers Adreno 830 + acceleratorPort). IOGPU's second search path is `/System/Library/Extensions` and `/System` is a read-only snapshot; the GPU xpc carries no `.sb`, so the profile is compiled in. Fixing it means a system-volume change, not a file copy.
- Desktop widgets are a content-host gap, not a paint gap: `widget-host-check.ps1` reports `NO CONTENT HOST`, chronod is alive with `widgets 3` and finds the Calendar extension, but nothing ever launches WidgetRenderer; `FuseBoard` is absent from the image (only `FuseBoardServices`) and chronod repeats `AppleKeyStore ... 256`.
- Rows still owed on this set: touch ud/lr re-measure (stale boot), the `>60 s` shutdown stall, the fullscreen-churn audio arm that fed 0 periods, the flip A/B counters that print `UNKNOWN flips=? cursor-copies=?`, `acceptance-summary.ps1 -Prefix ul140`, and `control-on-panel-check.ps1` on a real page.

## 2026-12-06 20:0x installed set ul140 passes the whole round list: cold1/2/3, sw1/sw2 both directions, dirty hard reset back in 61 s, restarts 99 and 146 s



- `logs/ul140acc-rounds.log` ends `rounds done, failures=0`: three cold boots each wrote a marker on Data before the restart and read the same MD5 back with the boot number advanced, and both switch legs went macOS -> HyperOS -> macOS through `boot_a` (sw1 marker a70ed0ee..., sw2 marker 42bd4f09...), ending with `slot a: successful=yes unbootable=no retry=6`.

- `logs/ul140acchard1-hard.log`: writer at 2000 lines, console `reset` (no sync, no unmount), board gone in 5 s, same macOS back in 61 s, writer file 2117 lines, every ul140 marker readable. Silicon-level case still needs a boot with `piano-boot-guard-ping=0`, which no published image has.

- Restart on the same set: 146 s and 99 s, `pass=2 fail=0`, no failover used (`logs/ul140nr2-normal-restart.log`).

- Running now: `daily-checks -Tag ul140daily1 -Fullscreen -FlipAB -Ramp`. Then `gpu-device-probe`, `widget-host-check`, the touch legs (injected, so unattended), the audio graph in the daytime window, and `acceptance-summary -Prefix ul140`.

- Details: `docs/results-2026-12-06-the-installed-set-ul140-passes-three-cold-boots-two-switch-rounds-a-dirty-hard-reset-and-two-restarts.md`.



## 2026-12-06 19:3x installed set is ul140-failover600 (279a3619...): a normal restart self-heals in 99-146 s, and the round that said FAIL-4 had never waited for the board to go down







- Control experiment settled the restart question: with `piano-restart-failover=600` the board still came back at 146 s and 99 s (`logs/ul140nr2-normal-restart.log`, `tally: pass=2 ... fail=0 of 2`), so 100-150 s is this board's own restart time and the two FAIL-4 readings were the fixed 100 s floor, not 0079 saving the board. 0089's swapfile wait was patching the wrong hole.



- Harness fix, hardware-verified: `normal-restart-round.ps1` now grades the edges (`Wait-Down` then `Wait-Back`, span measured from the command, PASS still needs `kern.boottime` to move), because `Wait-Back` returns `macos` the instant ssh answers and the old boot is alive right after `shutdown -r now`. That single-sample bug produced one bogus `PASS self-healed in 0s` and one bogus `FAIL-2`. A board still answering 150 s after the command is now its own grade, FAIL-6. Tests: `test-restart-edges.ps1`.



- The tablet was unbootable for a while through no fault of its own: ABL's retry budget hit 0 (`unbootable no / retry 0 / successful no`), every write round died at maint-session's door, and `slot-rearm.ps1` only reached for `--set-active=a` when unbootable read yes. It refills at retry 0 or 1 now, verified: 0 to 7, unbootable cleared, macOS back by itself. Test: `test-slot-rearm-door.ps1`.



- Owed on this set (they PASS on ul138, `logs/ul138acc-rounds.log` ends `rounds done, failures=0`, and the hard reset reads `DONE-HARDRESET` / back in 61 s): three cold boots, two Android-macOS-Android switch rounds, one hard reset. Then `gpu-device-probe`, `widget-host-check` (its scp pull only just got fixed), `daily-checks -Fullscreen -FlipAB -Ramp`, the two touch legs, `acceptance-summary`, and `control-on-panel-check` on the real bilibili page for the group-alpha symptom.







## 2026-12-06 19:1x asking the same question at CoreGraphics is blocked by two named things, not by the panel







- The PDF probe is built (tooling/native/assets/make-ink-group-pdf.py writes ink-group.pdf: plain rect, fill alpha .6, a form xobject with a /S /Transparency group at ca .6, and the same form without the group at ca .6, on a black plate with two corner marks). Preview renders PDF through CoreGraphics and its window does reach the panel, so this is the right instrument for "is the group buffer lost under CG on this bridge, or only in WebKit's tiles".



- Blocker one: a tool built on mac-lan and launched over ssh never puts a window on the panel, even though it runs to completion, reports the Adreno device, and survives every variation tried (launchctl asuser 501, sudo -u piano, bare binary, .app bundle with Info.plist, an NSApp run loop instead of a main-thread sleep, setActivationPolicy:Regular). open -a Preview on the same ssh session does show, so it is app registration, not the panel. ink-group-probe.m carries this in its header.



- Blocker two: Preview restores its own zoom and scroll, so the far corner mark leaves the frame and the probe box cannot be sized. Pin the view first next time.



- ink-ladder.py now finds corner marks as squarish blobs sitting on black (a global bbox is fooled by the sunset wallpaper) and takes --spec/--cols/--rows so any two-mark probe reuses it. The web ladder verdict is unchanged by the stricter detector: 2 opacity .6, 3 parent .6, 10 mask-image, 15 blend isolation are still nothing on the panel.



## 2026-12-06 18:3x 隐形白按钮有了判决：不是玻璃，是需要中间缓冲的那批画法整块丢失（opacity<1 / mask-image / blend isolation 到面板上就是零）







- 新仪器 `tooling/native/ink-ladder-check.ps1`：一页 15 格，每格一种画法，两枚角标（红=视口左上、蓝=右下）让 `ink-ladder.py` 自己在面板图上定位网格，不信页面给的坐标。首跑 `ladder02`：`opacity:.6` 的叶子格 max=0 ink=0、父层 `.6` 格 0、`mask-image` 格 0、blend isolation 格 0；而 `translateZ(0)`+`.6` 与 `will-change`+`.6` 都是 153（=255x.6，正确），`rgba(255,255,255,.6)` 也是 153，`backdrop-filter` 255，svg/text/gradient 全部 255。



- 结论的骨架：丢的是"要先做一层组缓冲再合成"的那些画法，而且是整块丢（0），不是 alpha 被乘两次；像素自己带 alpha 的和走合成器自带 opacity 的都完好。这正好是 B 站那条现象的形状：图标常驻 opacity<1 所以看不见，`:hover` 把它们提到 1 所以鼠标一到就出现。



- 还没做：真正的 B 站页面自己的 bar 要用 `control-on-panel-check.ps1` 量（`-FlipAB` 那条腿今天才第一次能跑）；日历那块的板级证据继续加：没有 WidgetRenderer、没有 `WidgetArchives`、没有 `~/Library/Caches/com.apple.chronod`，60 分钟日志里没有任何一次 renderer 拉起尝试，chronod 自己报 `unable to load FuseBoard` 与连不上 AppleKeyStore；`WidgetRenderer.framework/WidgetRenderer` 是断链（`Versions/A` 只有 Resources/_CodeSignature），`launchctl asuser 501` 那个路径回 `posix_spawn(): 2`。



- 又抓到一根同族的坏仪器：`widget-host-check.ps1` 的 scp 写成 `-o UserKnownHostsFile=($env:TEMP + ...)`，PowerShell 在参数模式下把它拆成 `-o`、`UserKnownHostsFile=`、`D:\Temp\piano-known-hosts` 三个参数，所以拉图必然失败、只能报 no panel shot。已改成预先算好的 `-oUserKnownHostsFile=$KH`，`tests/test-leg-paths.ps1` 现在把这种参数形状一起扫。



- 详见 `docs/results-2026-12-06-group-alpha-is-what-disappears-element-opacity-masks-and-blend-isolation-reach-the-panel-as-nothing.md`。







