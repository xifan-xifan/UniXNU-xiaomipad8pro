# 2026-11-29 晚上(5)：开机风暴第一次被"当场"量到：CPU 饱和只持续约一分钟，load1 的高读数全是衰减尾巴

## 量到了什么

装机集 `ul28-gpu` 上跑一轮普通重启（`tooling/native/cold-boot-round.ps1 -Marker ul28-fast2`，`logs/usb-console/ul28-fast2-com.log`），
census 的 FAST 窗口第一次完整跑完（`/private/var/tmp/piano-storm-census.txt`，`### census start pid=250`）：

```
fast e=0s   load= 536.14 210.82 84.90  proc=408 run=316 stuck=1  threads=2132 us=50 sy=50 id=0
fast e=25s  load= 404.91 227.82 98.52  proc=456 run=103 stuck=2 threads=1822 us=48 sy=52 id=0
fast e=55s  load= 248.82 208.66 96.76  proc=496 run=11  stuck=7 threads=1640 us=71 sy=29 id=0
fast e=60s  load= 229.13 205.25 96.21  proc=494 run=5   stuck=7 threads=1534 us=26 sy=22 id=51
fast e=80s  load= 171.73 193.65 94.58  proc=505 run=10  stuck=7 threads=1620 us=4  sy=22 id=74
fast e=120s load= 88.13  169.39 90.24  proc=500 run=8   stuck=6 threads=1547 us=3  sy=21 id=76
fast e=175s load= 34.87  139.26 84.36  proc=499 run=8   stuck=5 threads=1537 us=5  sy=21 id=74
```

三条结论：

1. **饱和是真的，不是记账口径问题。** census 起来的第一秒到 e=55s 全是 `id=0`，`us` 44–71%、`sy` 29–59%，
   同时 `run` 有 316 个可运行线程（`load1 536`）——数字对得上，负载不是虚的。
2. **饱和只有约一分钟。** e=60s 起 `id` 跳到 51→74，`run` 掉到 5–10，之后到 e=175s 一直是这个水平。
   census 本身在开机后约 3 分钟才起来（launchd 的 RunAtLoad 排队），所以真正的全速阶段大约是开机后 3–4 分钟那一段。
3. **之后看到的 `load1` 大数字只是指数衰减。** e=120s 时机器已经 `id=76`、`run=8`，`load1` 还写着 88；
   早先"load1 345 而 `ps` 只有 17 个 R"的矛盾不是取样 bug，而是两次取样根本不在同一个阶段——
   旧采样器 15 s 一轮、`top`/`ps` 又慢，全部落在饱和段结束之后。

## 顺带修掉的三个采样器 bug（`tooling/native/piano-storm-census/piano-storm-census.sh`）

- `iostat` 的 `us sy id` 在第 10–12 列，不是 1–3（前一版把第一组设备的 KB/t、tps、MB/s 当成了 CPU，于是"us=13 sy=34 id=0.45"这种行其实是磁盘行）。
- `timeout` 必须比采样窗口长：`timeout 4 top -l 1 -n 0` 在 `id=0` 的时候根本跑不完，所以 e=10s 那一行的 `proc/run/stuck/threads` 是空的；
  现在 `top` 与 `iostat` 并发跑在同一个 5 s 间隔里，`timeout` 给 `FAST_EVERY+20`。
- FAST 窗口原来按墙上时钟算 `e=`，而 RTC 校时正好落在这个窗口里（ul28-fast1 读到 `load1 526/496/453` 后时钟前跳 3 天 11 小时，36 个刻度的窗口三个刻度就结束）；
  现在按刻度计数，时钟怎么跳都不影响窗口长度。

装机实测：改动后同一台机器 e=0/5/10s 三行都带 `proc/run/stuck/threads` 与 `us/sy/id`（`id=75–78`，`load 3.8`）。
`fast-owners`（e=1 刻度上一次 `top -l 2 -n 24 -o cpu`，落在 `piano-storm-census/heavy/fast-owners.txt`）是本轮之后加的，
用来回答"那 316 个可运行线程是谁的"——`ul28-fast3` 一轮在跑，结果另记。

## 没做的

- 不知道这 316 个线程属于谁（`fast-owners.txt` 是这一条的下一步），所以还谈不上"该静音哪些单元"。
- 板上现存 `idle-quiet` 清单只覆盖 LaunchDaemon；`mediaanalysisd`/`duetexpertd`/`siriinferenced` 这些核实过不是 LaunchDaemon，要动得做用户域单元。

## 更正（同日晚上(7)追加）

这份文件里"us 44–71%、sy 29–59%、`id=0`，所以饱和是真的"要加限定：**这台机器只有一个 CPU 在执行**
（`hw.activecpu=1`，八份并行循环不比一份快，见
[results-2026-11-29-one-cpu-runs-everything-while-sheng-smp-asks-for-eight.md](results-2026-11-29-one-cpu-runs-everything-while-sheng-smp-asks-for-eight.md)）。
`run=316` 与 `load1 536` 对得上、饱和约一分钟——这两条不变；变的是它们描述的是**一个核**上的排队，
所有 `us/sy/id` 百分比也是按一个核算的。因此"该静音哪些单元"在这台机器上不是性能的第一杠杆。

## 谁在烧这唯一的一颗 CPU（`ul28-fast4`，第一个刻度）

`owners.1.txt`（`ps -o time` 两刻度之差，单位 CPU 秒）：`dasd 2.66`、`notifyd 2.03`、`WindowServer 1.82`、
`launchd 1.23`、`Safari 0.94`、`networkserviceproxy 0.89`、`analyticsd 0.84`；第二个刻度往后就散成每人 0.2–0.6 秒的长尾
（`com.apple.WebKit`、`appstoreagent`、`corepersonalizationd`、`spotlightknowledge`、`routined`……）。
`dasd`/`analyticsd`/`spotlightknowledge` 这几路正是 `idle-quiet` 那类单元覆盖的对象，所以静音清单不是没用，
但**它排 second**：先解决只有一个核在跑活这件事。

同一轮里 `portcpu`（`iostat`）在 `run=7` 的刻度上仍报 `us=67 sy=33 id=0`，而 `pssec` 只有 4.0 CPU 秒——
这台机器的 CPU 百分比读数不可信这一点，被独立复现了一次（见同日晚上(7) 那份单核结果文件）。
