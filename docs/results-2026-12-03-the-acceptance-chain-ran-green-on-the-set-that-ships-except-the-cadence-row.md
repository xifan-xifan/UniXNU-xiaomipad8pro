# 2026-12-03 16:23-17:13 装机集 ul87-nocensus 的验收链跑完：除 cadence 一行全绿

对象：ESP `out/persistent/ul87-nocensus.img`（`eeadc5c5…`）+ Metal 插件 CDHash `11b97fe9…`，
种子 `b2583ea517732505`、Data store `linux_data` 起始 LBA 117735999、`boot_a` `df6d5a18…` 全程未动。
HyperOS 侧 `ro.build.version.incremental = OS3.0.309.0.WPYCNXM` 两轮往返后原样。

`tooling/native/overnight-suite.ps1 -Prefix ul87acc -Legs all`（16:23:39 起，17:00:55 收，failures=0）：

- 冷启动三次 PASS：marker `4507564c…`/`6ee1137c…`/`30d72370…` 逐一读回，boot epoch 1796286453 → 1796286686 → 1796286925 严格递增，
  三种触发各自独立（`shutdown`、串口 `reset`、串口 `reset fastboot` 后 `fastboot reboot`），健康判决来自板上 `piano-boot-guard`（`healthy after 180 s, restart reason normal`）。
- 往返两轮 PASS：sw1、sw2 的 android/macos 四腿 exit=0，HyperOS 起来时 `boot_completed=1` 且版本号没变。
- 写盘途中硬复位 PASS：`hard exit=0`，板子自己回来并读回标记。
- 槽位重新武装 PASS：16:52-17:00:55 走维护会话，先在维护环境把 ESP 哈希回读对上（`ok ESP = ul87-nocensus.img as this backup set read it`），
  再把 boot_a 的 slot-success 位（bit 54，两份 GPT 都写）补回，退出维护会话后 `up 85 secs` 回到 macOS。

`tooling/native/daily-checks.ps1 -Tag ul87acc -Audio`（17:04 与 17:10 两轮，均在 09:00-22:00 出声窗内）：
Data store `state=2`（resumed）、`lba=117735999`、`seed=b2583ea5`、`errors=0`；触摸 stage 7；单帧硬解 `frame0 1920x1080 BGRA iosurface=yes`；
连续播放 `played=30.00 s of 30.00 s wall=30.27 s stalls=0 rate=0.99`；音频环 27 s、`speaker-ledger1 written=17`、档位 231；
class A 与 passd 策略 PASS。**唯一 FAIL 仍是 `display-link target cadence`：59.96 Hz（3597 个间隔，p50/p99 17.36/19.32 ms）**。

轴向判决改挂在装机集上：`logs/touch-axis-ul87-finger.json`（ud）与 `-lr.json`（lr），16:34 机主手测「光标跟、方向对」，
并同步到 `logs/touch-axis-{ud,lr}-live.json`，`daily-checks` 两条轴都按 `flip 2 / dpu 4 / inject off` 判 PASS。
两份记录一开始用 `Set-Content -Encoding utf8` 写出带 BOM 的 JSON，`ConvertFrom-Json` 与 python `json.load` 都读不进去，
`daily-checks` 于是退回 05:58 那份旧判决；改成无 BOM 后两条轴才认这一套。写这类记录必须用 `[IO.File]::WriteAllText` 加无 BOM UTF-8。

验收表 `logs/ul87acc-acceptance.md`（24 行）：除 `presented cadence while animating` FAIL 外，
PASS/evidence 之外没有 missing；`legs that ended non-zero = none`。

仍未闭的两条：cadence 需要从 CA 侧或双帧并发解决（驱动侧杠杆已逐一 A/B 排除，见
`docs/results-2026-12-03-a-positive-presentation-time-did-not-move-the-glass-and-never-reached-the-client.md`）；
设备内菜单那一行还被实体键门挡住，见 `docs/write-plan-2026-11-29-selector-boot-a-and-switcher-esp.md` 第 4 节 R1。