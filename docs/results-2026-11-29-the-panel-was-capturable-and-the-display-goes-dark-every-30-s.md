# 2026-11-29 下午(4)：面板第一次截到真图，"循环"对应的是内屏每 30 s 自己关 + DPU 目标回到 boot 帧缓冲

装机集这轮换成 ESP `out/persistent/ul26-shot.img`（`17fa24a1ae…`）+ `boot_a` 不变（`df6d5a18…`）。HyperOS `OS3.0.309.0.WPYCNXM` 原样保留。

## 一、为什么要出 ul26：`screencapture` 这条路在这台机上根本不存在

机主报"会在一段画面不断地循环"。要判这是扫描带、局部重绘还是内容本身在动，必须拿到面板像素。先试常规路，四条都失败：
`root` 直跑、`launchctl asuser 501 screencapture`、`launchctl asuser 501 sudo -g -u 501`、以及从 GUI 会话里 `osascript -e 'do shell script "..."'`，
全部 `could not create image from display`。这不是 TCC/SIP 的问题：显示是 NativeGopDisplay 往 DPU/GOP 拷贝，CoreGraphics 这边没有可取的 surface。
`sysctl kern.piano_bootargs` 也是 `unknown oid`——当前 `boot_a`（v6-sealed）里没有 0076，启动参数在用户态读不回来。

唯一能拿到像素的是驱动自带的抓取口：boot arg `native-gop-display-shot=1` 注册 `machdep.native_gop_display_shot`，
板上的 `/usr/local/bin/gop-shot`（`usage: gop-shot [--bga8|--10bit] {OUTPUT.png|--stdout}`）直接读扫描输出的 backing，不需要屏幕录制授权。
ul25 没带这条参数，所以 sysctl 是 unknown oid。

## 二、ul26-shot / ul27-snap：参数进 ADT 尾，macos 条目一行没变

在 mac 的 `~/Codex/piano-esp` 出图（Windows 只负责刷）：

```
python3 tooling/k273/build-k273-esp.py --base out/persistent/ul25-quiet.json --entry macos --name ul26-shot \
  --out out/persistent --arg native-gop-display-shot=1 --root-part linux_rootfs \
  --expect-store-part linux_data --expect-store-lba 117735999          # PIANO_UNIT_PROFILE 见 ul25 那篇
python3 tooling/k273/build-k273-esp.py --base out/persistent/ul26-shot.json --entry macos --name ul27-snap \
  --out out/persistent --arg piano-dpu-snapshot=1 --root-part linux_rootfs \
  --expect-store-part linux_data --expect-store-lba 117735999
```

两条都记 `macos (694 bytes, byte for byte)`、`the split base reassembled ... and split again`，新参数进 ADT 尾（`boot_args_split.tail`），
1000 字节预算没被顶；`docs/boot-args-length.md` 的放置表本来就把 `native-gop-display-{builtin,flip-lossless,shot,night-shift}` 归到 ADT 尾。
seed 仍是 `b2583ea517732505`，store 仍绑 `linux_data` LBA 117735999-124027647。

只写 ESP：`maint-session.py --new-backup maint-boot map backup esp-final check maint-exit --esp <img> --esp-final <img>`，
`PIANO_SERIAL=7ccdd855` 必须设。备份集 `persistent-boot-20261129-153347-cgjkazeq`，写完 `slot-retry-count:a` 仍是 6、`slot-successful:a` 仍是 yes，
15:40:31 起来后桌面上 58 个历史标记逐个 md5 读回一致（Data 没换 seed、没重建）。刷 ESP 的整套流程已经落成
`tooling/native/esp-write-round.ps1`（校验 SHA → 写前标记 → COM5 进 ABL → maint-session → 抓串口首启 → 读回标记 → 跑诊断）。

## 三、抓取口通了两条源，而"哪条源"本身就是判据

`caffeinate -u -t 6` 把内屏唤醒后立刻抓：

```
source=flip format=&BGA layout=8-bit     ->  8584805 B PNG   # DPU 正在扫的那个 flip 窗口，真图
source=boot format=BGRA layout=8-bit     ->    89711 B PNG   # 回落到 boot 帧缓冲：全黑 + 底部中间一个启动进度点
```

真图是锁屏：航拍海湾壁纸、`11月29日周日 15:53`、`piano` / `输入密码`。也就是说 `source=flip` 才是面板在显示的东西，
`source=boot` 是 DPU 软件目标回到 `flip::Target{}`（`DpuFlip.cpp:scanoutRead` 里 `boot` 为真时不带 cookie 回调，格式写 BGRA）。
静止时连拍 6 张间隔 2 s，PNG 逐字节相同——合成器没有任何重复重绘，所以"循环"不在 WindowServer 的画面里。

## 四、真正的故障：内屏每 30 s 被 WindowServer 关掉，而且常规断言拦不住

`pmset -g log` 两次实测，都是点亮后 30 s 关：

```
2026-11-29 15:53:41  Display is turned on      2026-11-29 15:54:12  Display is turned off   (31 s)
2026-11-29 15:58:11  Display is turned on      2026-11-29 15:58:41  Display is turned off   (30 s)
```

排除掉常规原因：`pmset -g custom` 电池和 AC 都是 `displaysleep 0`、`sleep 0`、`disksleep 0`；`defaults read com.apple.screensaver` 是空域、
`-currentHost` 域不存在；`caffeinate -d -t 150`（`kIOPMAssertPreventUserIdleDisplaySleep`）在场时照样 30 s 关，
`pmset -g assertions` 里 `PreventUserIdleDisplaySleep 0`。所以这不是空闲熄屏，也不是屏保。

关屏动作在串口上有完整一条链，发起方是 IOMobileFramebuffer 家族（`request_power_change` 不在本仓库里）：

```
request_power_change fId 17 second_external 0 powerstate 0 fdisplaytype 1
NativeGopDisplay: display off
PianoBacklight: display power: system 1, WindowServer 0: off
PianoBacklight: write secondary: BL_EN 0x08 = 0x3f (was 0x7f): backlight OFF, sinks 0x3f kept; read back ok
PianoTouch: display off: touch muted (nothing reported), the latch looked at once per 200 ms
```

`system 1 / WindowServer 0` 说明系统电源没变，是 WindowServer 自己要 0。最可疑的上游原因是
[presented-time.md](drivers/presented-time.md) 那条 HOLD：y12l 的 `presentedTime` 全零、SupportedFrameInfo 与绝对 latch-time 都没传，
家族把这块显示当成不合格/无进展，就会下电。这条现在可以直接验证——`source=flip` 的抓取口能给出同一时刻的像素与目标状态。

顺带两个从属事实：内屏灭的时候 `PianoTouch` 静默（`piano-touch-display` 默认跟随显示电源），所以灭屏期间触摸没反应是设计而不是新故障；
`GopPanelPower` 这边 DPMS 仍是 `docs/drivers/display.md` 的 Later 项，本机不会主动做面板睡眠。

## 五、还欠

1. 30 s 关屏的根因。先从 `presentedTime` / latch-time 这条查，其次才是家族的空闲判定。
2. `ul27-snap.img`（`d192ae7a80…`）还没刷。刷了以后 `gop-shot` 被拒时才会打 `EBUSY reason=` 带 DPU 前后目标样本，`machdep.piano_dpu_snapshot` 也才有。
3. 三轮冷启动 + 两轮双向切换仍要在装机集上跑（`tooling/native/acceptance-rounds.ps1`，走 Wi-Fi 那条腿）。
4. 串口遥测仍约 4 KB/s（`PianoPower` 每 seq 十行上下 + `PianoA830` 一整组），COM5 缓冲落后 3–4 分钟；`live off` 只是关这条口的转发。

## 六、根因就是屏保的空闲计时器，一行用户态设置修掉（16:06 实测）

上面写"屏保域是空的"没有说全：空域等于**没有覆盖默认值**，而登录窗用的是屏保的默认空闲时间。把空闲时间显式设成 0 之后，同一条锁屏路径不再关屏：

```
defaults -currentHost write com.apple.screensaver idleTime -int 0        # 登录窗看的是 host 域
defaults write /Library/Preferences/com.apple.screensaver idleTime -int 0
defaults write /Users/piano/Library/Preferences/com.apple.screensaver idleTime -int 0; launchctl asuser 501 killall -u piano cfprefsd
```

改完之后 `CGSession -suspend` 锁屏，从 16:06:18 起连拍五张全 `source=flip`；再补用户域之后 16:08:16 到 16:10:01 又连拍六张仍全 `source=flip`，
`pmset -g log` 里 16:03:38 `Display is turned on` 之后没有再出现 `turned off`（对比改之前 15:53:41→15:54:12、15:58:11→15:58:41 两次 30 s 关）。
同一时段 `load averages 1.79`，也就是这不靠持续喂帧维持。这条要落到 userland 里，别让下一次出图又变回去。

顺带第一次看到真·桌面像素（`logs/shots/desktop-k1.png`，`source=flip`）：菜单栏、Dock 全套图标、Finder 侧栏、桌面上的标记文件都正常，
**没有**机主先前报的左上角绿紫块，也没有扫描带或撕裂。唯一看出来的一处不对：Safari 两个标签标题都在（`UL24 SAFARI OK`、`Example Domain`），
正文区域整块空白——WebContent 那块 surface 没画出来，和 `docs/drivers/soft-metal.md` 里"非 Metal 合成器下 detached / flattened layer 会走
`TODO: software compositor support.` 跳过"那条对得上，单独记一笔。

隔离实验（16:13）：把 root 的 host 域那份 ``/var/root/Library/Preferences/ByHost/com.apple.screensaver.<UUID>.plist`` 移走（现在在 ``/Users/Shared/byhost-screensaver.bak.plist``），
只剩系统域 ``/Library/Preferences/com.apple.screensaver`` 的 ``idleTime=0``，锁屏后 16:13:45→16:15:00 连拍四张仍全 ``source=flip``，没有再关屏。
所以起作用的是**系统域那一条**：``defaults write /Library/Preferences/com.apple.screensaver idleTime -int 0``。
piano 自己用户域里的 ``idleTime=0`` 从 11-27 就在（``docs/results-2026-11-27-touch-serves-frames-and-no-password-change.md:41-42`` 那次写的），单独它不够——
登录窗不吃用户域。这条得进 userland 落盘，出图时带上；写进镜像之前，本机这行是持久生效的（系统域 plist 就在根卷上，重启不丢）。
