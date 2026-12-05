# 2026-12-05 17:1x 门装上了：`piano-reset-after=1200` 接管看门狗与重启原因，ul125 从 17:08:55 起在板上

## 免按键的这一次到站是怎么来的

- 16:57 用 `restart-door.ps1` 的形状发了一条 detached 的重启（`launchctl submit ... /sbin/shutdown -r +1 round-doorarr1`），16:57:47 该作业跑完（`launchctl list` 给 `- 0`），16:58:16 `7ccdd855 fastboot` 出现在线上：**没有按任何键**，板子经 iBoot 进了 ABL fastboot。同一发在 15:59 只回到 macOS，差别没有单独隔离出来，只把现象记下来；能确定的是这条腿能把板子交到 ABL，看守与写手能接手。
- 看守先试了一次就报 `MissingArgument`：`Write-Set` 传下去的 `-Expect` 是空（`Select-DoorAction` 的 sha 字段在这次判定里没带上），到站因此被烧掉一次。手工补写时又撞上 `FAIL-0c touch-flip`——原因不是方向被改，而是 **ul125/ul126 的构建记录 .json 没跟镜像一起回本机**，`esp-write-round.ps1` 只在 `$rec` 里读 `piano-touch-flip=`，记录缺失就当 `absent`，于是把逐字节继承自 ul113 的 `piano-touch-flip=2` 误判成改旋钮。从 Mac 把两份记录补回本机（`rg -o piano-touch-flip=` 各命中 `=2`）后，重跑一次通过。

## 装机与开机自证

- 写入：`tooling/native/esp-write-round.ps1 -ESP ul125-adcwatch-door.img -Expect 9eaef12ede85cfcf681d5c7fed1251a6b659750744eaec8d70a7cd01ef2834e8 -Tag manual-arr2 -FromAbl`，`logs/manual-arr2-flash.log` 17:10:05 `done`；七枚 carrier 全 CARRIED，GPT 两份与 `PIANO_UNIT_PROFILE` 一致，`boot_a` 读回 `df6d5a18…`，`esp=sda37 994318336 2097152`。
- 开机（板上钟 01:08:55，即本机 17:08:55）三条自证：`machdep.piano_boot_guard` = **`deferred: piano-reset-after=1200 owns the watchdog and the restart reason`**（装机的 ul113 从头到尾没有这行 arm，所以那一晚的停车没有尽头），`machdep.piano_bootflag` = 161，GPU `at_us=88804176 lvl=10 mhz=832 cap=13 cap_mhz=1050 why=demand bind=skinband skin_ok=1`——皮温通道正常，频率没有钉在地板上。
- 因此从现在起每 1200 s（下一次约 17:28）板子自己回 ABL 一次，重启超过 120 s 会被 0083 的预算摘掉喂狗、由 32 s bite 收口；`piano-touch-inject=1` 在，`hid-tap.ps1` 能按页面自己的全屏按钮。

## 验收清单上今天新增的一条证据

- Data 重启读回：16:24 在旧启动集写的 `/Users/piano/rt-marker.txt`（`TOKEN_UL113_RT1` 加一行日期，SHA-256 `633dafb0970aa7b06ed0b23565f71bd6fe35961c37053a239e922e13a9a0ceb9`）在 16:48 那次重启之后逐字读回，SHA 一致。这条只算 Data 存活的证据：那次重启本身走的是 `shutdown -r now`，先在 `lock_mtx.c:184` 上炸了一次、17 分钟后才完成，所以"正常重启恢复"仍然未过。

## 交接与下一步

- `chain-after-write.ps1 -Tag manual-arr2 -Prefix manual-arr2acc -WrittenByRound`（pid 129208）已在 17:09:19 认下这一发的 `done`，等 ssh 一通就跑 `overnight-suite`（三条冷启动腿、两轮双向切换、硬复位、`-Fullscreen`/`-Controls -Ramp`/`-FlipAB`/`-GlassAB -Backdrop`）与 `daytime-audio-legs`（现在在 09:00-22:00 窗内）。
- 看守 58720 已停：`-Minutes` 期间它和验收链会抢同一块板子（旧代码没有交接与避让，那条避让在 `e634f7fa`，跑的是新代码的看守才生效）。`logs/door-pending.txt` 现在只剩 `ul126-trustlayer.img 1bcd1255…`，等验收链空下来由人（或新看守）在一次到站时装它。
- `esp-write-round.ps1` 的 touch-flip 判定该在构建记录缺失时明说"记录不在，flip 未知"并停下，而不是当成 `absent` 去指控改旋钮：这一发差点把两次正确的检查变成一次 `-AllowTouchFlip`。

## 未做

三次冷启动、两轮 Android→macOS→Android、硬复位恢复、以及 v2 计划的其余日用项仍未过；ul126（长大一档的 trust cache）与 live layer（`d2a1aaf2` 的 ssh 耐久修复）都还没上机。