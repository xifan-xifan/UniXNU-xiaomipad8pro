# 2026-12-01 连续播放的 `rate=0.93` 是 30 s 预算的假象；VBL tick 查下来是跟随客户端节拍，不是 60 Hz 的原因

## 一、`rate=0.93` 从不是掉速：探针的 `-t` 和 30.00 s 片子刚好撞在一起

`tooling/native/piano-play-probe.m` 的 `-t` 是墙钟预算，`highest` 只记录 2 s 媒体时间观察器最后看到的值，循环退出条件是 `highest + 0.5 >= duration`（95-115 行）。30.00 s 的片子配 `-t 30`：观察器最后一次在 28.00 s 报数，下一次要等到墙钟约 30.05 s，而预算先到 30 s，于是这腿永远打印 `played=28.00 s of 30.00 s ... rate=0.93`（`logs/ul55-daily.log` 18:36 就是这一行），连续几轮被当成“播放器每秒慢 7 %”。

同一块板子、同一次开机（`ul47-backlight.img` `42f09c84…`）把预算放宽到 40 s：

| 怎么跑 | 结果 |
| --- | --- |
| 手动 `-t 40`（19:57，`/tmp/play-ul57.txt`，rc=0） | `play 18.00 … 30.00 s`，`end played=30.00 s of 30.00 s wall=30.27 s stalls=0 rate=0.99` |
| daily `-Audio -Tag ul57`（20:01:50，预算仍是 30） | `played=28.00 … rate=0.93`（旧假象）+ 新断言按空 rate 误报一次 FAIL |
| daily `-Audio -Tag ul57b`（20:07:04，`-t 40`） | `end played=30.00 s of 30.00 s wall=30.27 s stalls=0 rate=0.99`，整轮 `FAIL -` 计数 0 |

也就是说这台机器上的连续硬解+音频是实时的：30.00 s 内容走 30.24/30.27 s 墙钟（慢 0.8 %），`AVPlayerItemPlaybackStalled` 通知 0 次。腿现在给预算留出余量，并把真正有含义的两个量变成断言：`stalls>0` 或 `rate<0.95` 判 FAIL，取不到 `end played=` 行也判 FAIL（缺输入、解码被拒都会走到这行）。同一行仍带 `NativeAdreno: BO clear early (under the retire lock)`，它既没推高 stalls 也没让墙钟多落，仍属未追清的线索，不作本轮门槛。

顺带把 Class A 的时间戳钉住：`AppSSODaemon-2026-12-01-021213.ips`、`AppSSODaemon-2026-12-01-021733.ips` 之后再无新增（目录共 20 份），两次都在用户态重装（约 02:20）之前；一天观察期到明天 02:20 之后再盖章。

## 二、把“flip 模式强制停表 ⇒ 卡在 60 Hz”这条假设排除掉

19 点 40 分那档用 `capture-com.ps1 -OutFile logs/vbl-120-com.log -Seconds 150` 抓串口，同时跑 `piano-frametime --fps 120 --seconds 60 --load 16`。驱动每 ~10 s 一行：`period 10008 ms: 597 VBL ticks, 597 times the tick stopped while nothing moved`，另有 `scheduling: 0 copy wakeups over 20 ms …, 0 VBL ticks over 20 ms late`（同一份日志 3963、3969 行等）。也就是 tick 约 59.7/s，每次都停表，但没有一次迟到。

代码侧对得上：起表用 `goprefresh::nextDeadline` + `wakeAtTime`，周期 `1/fRefreshHz`（`NativeGopDisplay.cpp` 1544-1551 行），`fRefreshHz` 只在契约开时等于 120（831-837 行），装机参数里 `native-gop-display-120=1` 在（`out/persistent/ul47-backlight.json` 六处，12-01 02:43 的 spindump `Boot args:` 里也有），registry `IOMFBDisplayRefresh` 的 `displayMin/MaxRefreshInterval=35791394`（=2^32/120）与 `...MachTime=199999`（24 MHz 下的 1/120 s）说明这一半确实发布了。但停表条件传的是 `fFlipMode || fVblIdleStop`（1521 行），`fFlipMode` 在 `piano-dpu-flip=4` 时为真（993 行），`vblIdleStops` 在队列空时停表（`GopCompose.h:690`）——所以 `native-gop-display-vbl=0` 在 flip 模式下压不住停表，tick 次数就等于客户端 swap 次数。

**这条不成立**：`ul37-no-ns`（那轮量到 118.78 Hz）和 `ul39-120`（112.10 Hz）同样带 `piano-dpu-flip=4`（`out/persistent/ul37-no-ns.json`、`out/persistent/ul39-120.json` 各一处）。既然同样停表却能跑到 112-119 Hz，tick 只是跟着客户端节拍走，不是把机器钉在 60 的那个原因。60/120 两种状态的分界仍未定，`MTLDrawable.presentedTime` 依旧是 `docs/drivers/presented-time.md` 的 HOLD，本轮不动驱动；本轮量到的仍是 59.51 Hz（`logs/ul57b-daily.log` 20:08:11，3,539/3,570 个间隔不在 vsync 网格）。

## 三、改了什么

- `tooling/native/daily-checks.ps1` 播放腿：预算 `-t 30` → `-t 40`，命名捕获组解析 `end played=`，`stalls>0`、`rate<0.95`、取不到 end 行三种情况判 FAIL（ul57 那次误报正是因为用了不存在的第 6 个捕获组）。
- `HANDOFF.md` 顶部 20:12 条目；`TASK.md`（未入库）。
- 证据：板上 `/tmp/play-ul57.txt`（手动那轮，含 14 行 `probe: play N.00 s`）、`logs/ul57-daily.log`、`logs/ul57b-daily.log`、`logs/vbl-120-com.log`。
