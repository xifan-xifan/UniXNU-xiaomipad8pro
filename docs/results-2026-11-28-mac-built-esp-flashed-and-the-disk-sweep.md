# 2026-11-28 Mac 出的第一块 ESP 真刷上板并跑到 healthy；顺带把这台 Windows 的盘清了 89 GiB

分工改了：**编译和打包一律在 `mac-lan`，这台 Windows 只跑 agent、fastboot 刷机、COM5 串口**。这台机器上的 ESP 打包口昨天已经搬过去
（`docs/results-2026-11-28-esp-packaging-moved-to-the-mac.md`），今天用 Mac 出的第一块镜像走完一次真刷机验证它。

## 刷进去的就是 Mac 构的那 1 GiB

`esp-mac-trial.img` 1,073,741,824 B `42eae0f9893f50ad5839e6cedc4fb58930cc617549240b05e69743acfb74e5e5`：Mac 上构（mtools 4.0.50、
Python 3.15.2）→ `scp mac-lan:... out\persistent\` 拉回 Windows（方向也验通，落地 SHA-256 不变）→ `maint-session.py` 的 `esp-final`
写 LUN 0 分区 37 → 设备侧读回逐字节等于它。`out/persistent/installed.json` 现在记的是这块（`written 2026-11-28 20:52:42`），
`boot_a` 仍是 `boot-piano-macos-persistent-v6-sealed.img` `df6d5a18…`，没动过。

写入前的关口全过：`linux_rootfs-tail-esp` 备份（ul7 `a106ed51…`）覆盖整个写区、`manifest.json`/`SHA256SUMS` 与收据相符、
`sgdisk -v` 干净、store 仍是 seed `b2583ea517732505` generation 4 绑 LBA 117735999 的那一份、配对检查
`esp-mac-trial.img asks for 13310 MiB: boot_a … (df6d5a18f27054e6) takes the RAM window`。会话日志
`logs/session-flash-macesp-20261128-204919.log`（`done`），20:54:32 `fastboot reboot`。

## 起来了（`logs/usb-console/macesp-boot1-com.log`）

| 判据 | 原文 |
| --- | --- |
| 记账开始 | `piano-boot-guard: armed: restart reason bootloader until healthy, Gunyah watchdog armed (32 s bite), pinged every 10 s, CPU check on; health at 180 s:` |
| Data store | `NativeRamBlock: Data store state 2 (1 blank, 2 resumed, …), header 0, first LBA 117735999, 6291456 pages, direct 1, seed b2583…` |
| ADT 尾巴落地 | `PianoPower: [0s] rtc: 19353880 (2026-11-28 12:54:58 UTC, offset 1776516618 from piano-rtc-offset), enabled 1` |
| 里程碑 | `piano-boot-guard: exec of launchd at 2 s (the milestone)` |
| 健康判定 | `piano-boot-guard: healthy after 180 s, restart reason normal`；`18 pings, longest gap 10.0 s` |

这发的 Wi-Fi 是真关联上的：`PianoWifi: level 8 while associated (1785256 ms after the association)`，而上一发（ul14）全程
`deauthentication reason 15`。NCM 回程照旧冻着（`PianoDwc3: net: … drops: receive 201 (queue)`、SSH `Connection timed out`），
所以这轮的读回只能靠串口。

## 两个流程坑，下次直接照这个开

1. `maint-session.py` 必须带 `--session out\persistent\session-k273-ul1-20261128` **并且** `PIANO_BACKUP_DIR=E:\piano-backup`
   （不是 `E:\piano-backups`，那是个空目录）。默认的 `out\persistent\session\state.json` 还是 11-27 那次的旧态，`backups` 是 null，
   第一次跑就会停在 `no verified NAS backup of linux_rootfs-tail-esp with sha256 252d2569…: run step backup first`——写盘前的关口，
   不是错误，换个 session 就没了。
2. `tooling/native/usb-console.py` `import fcntl`，只能在 Linux 跑；Windows 侧发线用 `tooling/native/piano-console.ps1 -Port COM5
   -Line 'reset fastboot'`（6 秒到 `7ccdd855 fastboot`，不用按键），抓开机日志用 `tooling/native/capture-com.ps1 -OutFile … -Seconds 700`。
   别把串口原始输出直接打印到会话里，一发开机日志四万 tokens。

## 清盘（清单 `logs/cleanup-20261128-round1.md`、`round2.md`）

判据只有两条：文件名在 1113 个被跟踪的文本文件里出现过就留；当前 session 引用的备份集留着。

| 轮 | 删了什么 | 数量 | 回收 |
| --- | --- | --- | --- |
| 1 | `out/no-demura-control` 里没被文档提到的 `boot-piano-ufs*.img` 189 个 + 被取代的 ESP 镜像 16 个（留 `esp-mac-trial`、`ul11` 回滚位、`ul14` 上一版） | 205 | 48.69 GiB |
| 2 | 同目录里其余没被提到的 >100 MB 产物（`.img` 167、`.kc` 104 等）+ 被取代的 8 个备份集（留 `persistent-boot-20261128-092655-v3k3hmv5`） | 199 + 8 | 29.99 + 10.41 GiB |

E: 可用从 22.6 GB 到 **109.7 GB**。删掉的全是派生产物：它们的 SHA-256 和身份记在 `artifacts/ARTIFACTS.md`，构建记录 `*.json` 一个没删，
所以内容口径还在，只是那些已经换掉的实验字节没了。删完跑了一遍 `--dry-run esp-final`，备份收据和配对检查照样过（`done (dry run: nothing was
sent)`），说明留下的这套资产自洽。没动的三块需要单独定：`E:\codex\2026-11-01\ni` 276 GB（上一个深度任务的 `outputs` 156.6 + `work` 112.9）、
`out/root-shim` 39.3 GB 加 `out/piano-stock-root-26C5035r.img` 16.3 GB（装机 root 的来源）、`E:\piano-android-backup-3.0.309-20261119\userdata-files.tar`
3.9 GB（恢复出厂之前 Android 用户数据的唯一一份）。

NCM 那条不只在开机几分钟后冻：这发从 boot+7.7 min 到 boot+14.7 min（21:02-21:07 之后）每 20 秒试一次 root SSH，12 次全是
`Connection timed out`（不是 refused），所以 sshd 起来了也读不到，标记文件这一发没法读回。连着两发开机都是这个形状
（上一发 ul14 是 `receive 198 (queue)`，这发 `receive 201 (queue)`），设备→主机方向整条冻住这条现在 2/2 复现。
