# 2026-12-05 19:4x ul127 装机起来并把触摸判词解锁；cold1 用 `shutdown` 那一档自己把板子停住（这一档从此不是默认）

## 装上去的是什么，验到哪一步

`out/persistent/ul127-noinject.img` `bee2a5f2…` 由 door130 在 19:30:17 自己到站时写入（`esp-write-round exit=0`，19:39:28），19:38 的新启动就在跑它：`out/persistent/installed.json` 记的是它，`machdep.piano_boot_guard` 报 `deferred: piano-reset-after=1200 owns the watchdog and the restart reason`，桌面标记 `ul127acc-cold1.txt`（`de216f46291a27524d7558c395e5f947`）写进去又读回来了。**日常线第一次不带 TEST-ONLY 注入**，所以 `daily-checks` / `acceptance-summary` 的触摸轴向判词不再自作废。ul127 与装机前那发 ul125 只差两条继承来的启动词（配方与两道门的结果在 `artifacts/ARTIFACTS.md` 末节）。

## 这一轮的代价：`shutdown` 档就是 12-04 那个 park

`ul127acc-cold1` 用 `-Mode shutdown`（19:42:40 下令，`Shutdown at 03:43:40`、`System shutdown time has arrived`），之后：ping 7 ms 通、2222 不开、`fastboot devices` 空、adb 空——和 `docs/results-2026-12-04-a-shutdown-restart-left-the-kernel-alive-with-no-userspace-and-the-monitor-will-not-rea.md` 记的 parked 形状逐字一致。`cold-boot-round.ps1` 早就把这条写进注释（107-110 行：ssh 直接下的 `/sbin/shutdown -r +1` 两次停在 `WAITING_ON_COALITIONS`，而停住的 teardown 就是那个 opts-0 的 reboot(2)），能用的是 `detached`（`launchctl submit`）。判 `-Mode shutdown` 为 NOT-STARTED 是工具如实报的假阴性里最贵的一种：板子真被停住了。

顺带清掉一个疑点：`logs/usb-console/resident/` 里 19:40 之后只有 `standing down: no port opened`，那是**抓取打不开 COM5**（好几个抓取进程在抢端口），不是板子不出字；parked 的判定要靠 ping/2222/fastboot 三件一起看。

## 改了什么

- `tooling/native/overnight-suite.ps1`：`-ColdModes` 默认从 `shutdown,console,abl` 改成 `detached,door,door`，并写明为什么另两档在带 deferred 门的集上根本不能用（`console` 的 `reset` 与 `abl` 的 `reset fastboot` 都会被 k27 0081 的 mark 抢先清零并 claim normal）。
- 观察哨 `logs/ul127-park-watch.log`（pid 42908）：每 20 s 记一行 fastboot / ssh 的存在位，任何一种回来就停。装机集自己那把 1200 s 的门按 uptime 计时，最后一次能自愈的机会是这次启动的 uptime 1200 s；到点不回来就只有机主长按电源 15-20 s 再短按一次，这是这一版唯一的软件门之外缺口（0082 的自持看门狗与 deferred 门在 restart 入口上谁拿着狗，是下一刀要判的东西）。
