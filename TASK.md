# TASK.md - 2026-12-12 21:3x 现场（压缩后先读这个）

## 现在唯一在跑的事

所有者指示：数据清空、把平板恢复成只有安卓。计划、备份校验与恢复设计在 `WRITE-PLAN-android-teardown.md`（已写完，备份已实测哈希一致）。
下一步动作：平板进 fastboot 后执行

    set PATH=E:\project\UniXNU-xiaomipad8pro\out\pt33\platform-tools;%PATH%
    python out\tmp-upstream-mainline\tools\piano-switch.py --serial 7ccdd855 --images retained\backups\android-set --rollback out\persistent\teardown-rollback-macoset
    fastboot -s 7ccdd885 reboot      # 注意：serial 用 7ccdd855

然后 `fastboot erase userdata` + `fastboot erase metadata`，重启验收。回滚三元组已就位：boot `a3dd49b0`、init_boot `56197797`、
vendor_boot `7f766f1d`（`out/persistent/teardown-rollback-macoset/`）。

## 卡在哪

21:2x 起平板在 USB 上完全消失（`adb devices`、`fastboot devices` 空，PnP 里没有 VID_2717，只剩 PIANODBG 调试器）。
HyperOS 默认会在锁屏/一段时间后退回"仅充电"。需要有人解锁屏幕并在 USB 通知里选"传输文件"（或重新插一次线），之后上面两条命令就能跑完。

## 已完成、别重做

- 光标花：根因是 stage 常量满值，默认已改成像素 alpha（`ededcf9b`），`sysctl -w machdep.native_gop_cursor_probe=1024` 可实时退回。
- 分片 BO 的视图计数漏 `multi_`，已修（`04e6382f`）；p0b 行读数入口是 `sysctl machdep.piano_gpu_paged`。
- 回安卓的正确路径：macOS 里 `sysctl -w machdep.piano_bootflag=1` + 普通重启；`--set-active` + `fastboot reboot` 无效（ABL 认 ESP 项）。
  证据 `docs/results-2026-12-12-the-esp-default-entry-wins-over-the-active-slot-so-only-the-boot-flag-lands-in-hyperos.md`。
- `ul258-pixelalpha.img` 已在 Mac 上编好（sha256 `04cced305356b6dd80dbfdf4cfc4dca6d7098b23bec1d2d75dcead37196b2067`），
  scp 回本机的结果没来得及确认；拆除完成后它只是一份留档，不需要再刷。
- door-loop（原 pid 47264）已停止，拆除期间不要启动它。

## 验收（只有安卓）

1. `fastboot devices` 里核对四项身份后写入原生三元组；2. adb 在线且 `ro.build.version.incremental=OS3.0.309.0.WPYCNXM`；
3. userdata/metadata 清空后首次开机进引导页；4. 串口不再出现 PianoA830/PianoPower 行；5. 结果写进 `docs/results-2026-12-12-*.md` 并 push。
