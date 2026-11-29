# 2026-11-29 上午：idle-quiet 上了板，正常重启 + 一轮双向切换在 ul20-flip 上重跑

装机集不变：`boot_a` selector `624535ff...` + ESP `esp-7ccdd855-k273-ul20-flip.img` `4388d97a...`（DPU 零拷贝翻面）。
这一篇记的是这台当前配置上跑出来的验收数据，以及两条新的拦路证据。

## 一、idle-quiet 装到板上（`8a79a9a8` 那一组，另加两条）

先补了两条名字：07:52 那一发开机的前两名 `com.apple.ReportMemoryException`（25.3 %CPU）和
`com.apple.fairplaydeviceidentityd`（19.2 %CPU）都是真的 LaunchDaemon（在板上 `grep -l` 过 `/System/Library/LaunchDaemons`），
提交 `ced525c3`。装的时候按 `configs/userland.toml` 的落点：

```
/usr/local/libexec/piano-classa-policy                          0755 root:wheel  （新版脚本，带 LABELS_FILE/STATE/TAG）
/usr/local/share/piano/idle-quiet-labels                        0644 root:wheel
/Library/LaunchDaemons/com.unixnu.piano-idle-quiet-policy.plist 0644 root:wheel
```

```
--apply  PASS disabled=on still-loaded=0 newly-disabled=2 labels=17 policy=idlequiet1
--check  PASS disabled=on still-loaded=0 labels=17 policy=idlequiet1     # 重启后、切换后各读一次，都是这句
--check  PASS disabled=on still-loaded=0 labels=9  policy=classa1        # class A 不受影响
launchctl bootstrap system ...  ->  state = running
```

`newly-disabled=2` 是说另外 15 条在装之前就已经是 disabled（这台机器上它们本来就没被启用），真正被我们按下的是那两名新名字。
脚本从 Windows 拷过去之前统一换行成 LF，否则 `/bin/sh` 不吃 CRLF。

## 二、开机风暴的 CPU 那一半没了，load 那一半还在

同一块板、同一份装机集，装 idle-quiet 前后各一发开机：

| | 07:52 那发（装之前） | 08:09 那发（装之后） |
| --- | --- | --- |
| boot+5~6 min 的 %CPU 前几名 | `ReportMemoryException 25.3`、`fairplaydeviceidentityd 19.2`、`promotedcontentd 9.7`、`siriinferenced 5.2`、`dasd 4.6` | `logd 0.8`、`launchd 0.8`、`notifyd 0.4`（再往后只有我自己的 `sshd`/`top`） |
| boot+5 min `load1` | —— | 62.9，08:16:38 已降到 12.7 |
| boot+3 min `load1` | 502.7 | 502.9（08:23 那一发） |

也就是说风暴里"烧 CPU"的那部分被这组策略收掉了：开机五分钟后整机最热的是 `logd` 的 0.8 %。
但 `load1` 的峰值一点没动，而且衰减得很慢 —— 装完之后 boot+5 min 还是 118，此时 `ps` 只有 2 个 `U` 态进程、7 个 `R`，
说明这个数是线程级的（`ps` 报的是进程），和 `docs/results-2026-11-29-the-full-curve-and-the-introspection-wall-is-scheduling.md`
"这堵墙只是调度"那条结论一致。要再往下就得按线程取数，那是另一条活，不在今天这一发里。

## 三、正常重启 + 一轮双向切换，都在 ul20-flip 上重跑过

08:07:52 写 `/Users/piano/Desktop/ul20-reboot.txt`（`20261129-080752`，md5 `8c08bc73a39eed9e9c0b6f570d814c79`）→ `shutdown -r now`
→ 08:09:03 回 macOS，三个标记全部一致：`8c08bc73`（本次）、`c659733f`（下面切换那发）、`578aeb1f`（round3）。

08:20 前后在 ul20-flip 上重跑双向切换：`machdep.piano_bootflag: 0 -> 161` → `shutdown -r now` →
Android `OS3.0.309.0.WPYCNXM`、`sys.boot_completed=1` → `adb reboot bootloader` → 11 s 后 ABL → `fastboot reboot` →
08:23:44 回 macOS，`machdep.piano_bootflag` 读回 `0`。
写前写后 `getvar all` 都是 `current-slot:a`、`slot-successful:a:yes`、`slot-retry-count:a:2`，A/B 元数据一个字没动。
flip 模式跨过重启和切换都还在：`machdep.native_gop_flip_lossless=1`、`machdep.piano_dpu_clean_threads=1`。

## 四、"自己动的画面"这条被 TCC 挡住了，证据记死

想给显示路径找一个持续运动的画面（dpu.md 那条欠的实测），两条路都撞墙：

- `osascript` 走 System Events 的辅助访问被拒：`"System Events"遇到一个错误："osascript"不允许辅助访问。(-25211 / -1719)`。
  纯 `osascript -e 'return 1+1'` 正常返回 `2`，`tell application "System Events" to return 1` 也正常，
  所以是 accessibility 这一项授权缺，不是 AppleScript 本身坏了。
- 走 App 自己的 Apple 事件更糟：`tell application "Finder" to open folder ...` 永远不返回（跑满 2 分钟无输出，只能 kill），
  所以这条路连"打开一个窗口"都做不到。

顺带这一发的日志里有用的两条：`PianoA830: R3a RES ... windows=8121 busy=0 ceiling=13 l2=984 l3=8` ——
桌面用着的时候 GPU `busy=0`，合成根本没走 Adreno（下一步得看 `NativeSoftMetal` 那条把 Metal 交给合成器的路）；
`WallpaperAerialsExtension` 和 `VTDecoderXPCService` 在这发里都是活着的，所以真要动画面，解掉 accessibility 授权是最短的路。

## 五、备而未发

`esp-7ccdd855-k273-ul21-reset.img` `3bf80f9c9d261656ed798636039ea6432aaf1f7a94547ca53df2e65d95a21577`：
ul20-flip 再加 `piano-reset-after=900`（装载行 694→716 B，和 11-28 那次"无人值守硬复位走通"用的同一个开关），
用来在当前装机集上复测硬复位恢复。没刷，因为日常镜像每 15 min 自复位不适合长期装机；要跑验收窗口时再刷。

## 六、第二轮双向切换也过了（08:31-08:36，同一份 ul20-flip）

08:31:28 写 `ul20-switch2.txt`（`switch2-20261129-083128`，md5 `25f555fc05fc186b24bb559df7b6559e`）→ `machdep.piano_bootflag: 0 -> 161`。
这里踩到一个自己的坑：把 `shutdown -r now` 用 `nohup ... &` 挂在 ssh 上，ssh 一断它就没跑，板子原地不动
（`sysctl machdep.piano_bootflag` 仍是 161、标记还在、uptime 连续）——请求位是持久在 SDAM 里的，所以补一条
同步的 `sync; shutdown -r now` 就照常切过去了。这一点值得记住：**bootflag 是先落盘的动作，重启是后一步，两者分开可恢复**。

`shutdown -r now` → +75 s adb 见到 `OS3.0.309.0.WPYCNXM`、`sys.boot_completed=1`、`ro.boot.slot_suffix=_a` →
`adb reboot bootloader` → 14 s 后 ABL（`current-slot:a`、`slot-successful:a:yes`、`slot-retry-count:a:2`）→ `fastboot reboot` →
08:36:09 回 macOS，`machdep.piano_bootflag` 读回 `0`，四个标记全部一致：
`25f555fc`（本轮）、`c659733f`（上一轮）、`8c08bc73`（正常重启那发）、`578aeb1f`（round3）。
两套策略仍 PASS（`labels=9 policy=classa1` / `labels=17 policy=idlequiet1`），flip 模式仍在（`native_gop_flip_lossless=1`、`piano_dpu_clean_threads=1`）。
验收口径：两轮 macOS→HyperOS→macOS 软件切换在当前装机集 `624535ff + 4388d97a` 上成立，Data 跨这两轮和一次正常重启读回全部一致。
