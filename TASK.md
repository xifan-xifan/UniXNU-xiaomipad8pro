# TASK.md — 当前目标与状态（2026-12-02 11:55，供压缩后第一轮读回）

## 目标（external goal，勿降级）
piano（SM8750，序列 7ccdd855）原生 macOS 27.3（26C5035r）装到日用可接受，保留 HyperOS OS3.0.309.0.WPYCNXM。
验收=三次冷启动、两轮双向切换、Data 写盘重启读回、正常重启、写盘中硬复位、v2 日用检查全部实机通过。
机主已授权全部刷写、不用备份、不用他按任何键；需要手指/耳朵的项目只能在人在平板跟前时做，音频只在 09:00-22:00 出声。

## 装机集现状（ul68-cadence 正在写盘）
链：ul47-backlight → ul54h/ul57b → ul64-touchfw → ul65net `4e169f45…`（kc `kc-ul65-net.bin` `e268101e…`，含 inject 诊断词）→ **ul66-mode1 `5d1c96cc…`**（+`piano-touch-mode=1`）→ **ul68-cadence `21bc8871…`**（+`piano-dpu-cadence=5`，写盘轮 `logs/ul68-cadence-flash.log`）。
seed `b2583ea517732505` / store `linux_data` LBA 117735999 / `boot_a` `df6d5a18…` 全程未动；密码 123456（`dscl -authonly` 通过，autoLogin=piano）。
ESP 只能在 mac 组装（Windows 无 mtools）：干净工作树 `mac-lan:~/Codex/native-main` = `fork/main`，`out` 软链到 `upstream-tip/out`。`upstream-tip` 停在 `codex-ul48` 带未提交改动，别当构建来源。

## 触摸：现在的判决与下一发（这是主线）
- 控制器侧：静止态和维护机一致（type 3、checksum 全 ok、peak 9-12），`ul66-mode1` 强制 active 后 `decoded` ~1200 帧/分钟连续可读；从开机到现在 `max peak 10`，即**控制器从未报出手指**。`types {3:N}` 单一类型，参考帧锁定 type 3（40x60），和文档里维护机一致。
- 解码器之后：注入幻灯片能把指针带走（+1505/+451 px）→ 那段是通的。
- 判据工具：`tooling/native/touch-glass-peak.ps1`（`9137b0a8`、`10c4d0a9`）——一次性判决 + `-Watch` 无人值守跟随，peak≥200 或 active>0 才算手指。
- **手指已经试过，玻璃没应答**（12-02 判决见 `docs/results-2026-12-02-a-finger-on-the-glass-never-reaches-the-matrix-and-what-that-rules-out.md`）：17,477 帧 peak 最高 10、contacts 0。固件字节、矩阵 offset、mp_ blob 三条都排除了。
- **下一发（在编）**：ul69 = HEAD 的 kc + `piano-touch-raw=20`，先按默认 BOE 看 raw 行的量级；平面活着却没手指就再起 `piano-touch-panel=0` 问 CSOT 镜像。
- 装机集没有 selector（`ul68-cadence.json` 的 switcher = null，boot_a 是 df6d5a18），"设备内菜单"这条验收现在不可能过；切换用电脑端 `switch-round.ps1`（今天用它把 HyperOS 起来了，PASS）。

## 其他待办
1. 58 Hz：`cadence N:` 数字在 ul48 已量过一次（latch p50 4.75 ms、work 0.25 ms、下一请求 13.5 ms）；ul68 是在当前链上重取。**四跳拆分（`01827bf3`）不在 ul65net 的 kc 里**，HEAD 的 kc 正在 Mac 上重建（`ssh mac-lan` 会话，`PIANO_KC_ONLY=1 bash tooling/k273/build-k273-image.sh`，日志 `/tmp/kc-ul69.log`，产物 `out/k27/kc-k27-native.bin` → 复制成 `kc-ul69-head.bin`），完成后 ul69 才能量四跳。
2. 节拍行的 WindowServer CPU 两组对照（停 Safari/WebKit 的静置基线 vs 连续全屏）还没测。
3. 网络那条腿：下次板子 ping 不通时立刻跑 `tooling/native/lan-inbound-probe.ps1`，看 `netstat -rn -f inet` 有没有 en0 的 192.168.31 on-link 路由行。
4. 装机集变了 ⇒ 三次冷启动、两轮往返、Data 读回、正常重启、硬复位要在最终装机集上重跑（`overnight-suite.ps1 -Prefix <tag>`，`acceptance-summary.ps1 -Prefix <tag>`）。