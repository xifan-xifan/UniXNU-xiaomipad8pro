# TASK.md - 2026-12-12 21:5x 两条线（压缩后先读这个）

所有者决定：**旧平板 `7ccdd855` 执行 B（拆成只有安卓）**，**换一块新平板继续 A（原生 macOS 目标）**。

## B 线 · pad1 `7ccdd855` 拆除，一步就绪，只等 USB

计划与校验：`WRITE-PLAN-android-teardown.md`（备份哈希已实测一致，GPT 从未改动，userdata 项目从没碰过）。
回滚三元组（当前 macOS 状态）：`out/persistent/teardown-rollback-macoset/` boot `a3dd49b0` / init_boot `56197797` / vendor_boot `7f766f1d`。

    set PATH=E:\project\UniXNU-xiaomipad8pro\out\pt33\platform-tools;%PATH%
    adb -s 7ccdd855 reboot bootloader
    python out\tmp-upstream-mainline\tools\piano-switch.py --serial 7ccdd855 --images retained\backups\android-set --rollback out\persistent\teardown-rollback-macoset
    fastboot -s 7ccdd855 reboot
    # 验收 adb：ro.build.version.incremental=OS3.0.309.0.WPYCNXM, sys.boot_completed=1
    adb -s 7ccdd855 reboot bootloader
    fastboot -s 7ccdd855 erase userdata && fastboot -s 7ccdd855 erase metadata
    fastboot -s 7ccdd855 reboot

卡点：平板 21:2x 起不在本机 USB 上（PnP 只有 PIANODBG `1209:0001`，无小米 VID）。需要解锁屏幕并在 USB 通知里选「传输文件」或重插线。
door-loop 保持停止，拆除期间别启动。

## A 线 · 新平板上板清单（新单元，几何自己探，别照抄 pad1 的 LBA/seed）

1. 前置：新平板必须已解 BL（`fastboot getvar unlocked` = yes，`is-userspace` = no，`current-slot` = a）。小米解锁要绑 Mi 账号，通常有等待期，
   这是唯一必须由所有者做的长周期步骤。
2. 先做本机的只读盘点：`fastboot devices` 拿序列号；**任何写入前**用 `retained/backups/android-set` 的办法先把这块板的
   boot/init_boot/vendor_boot 原生三元组备份出来（后面 piano-switch 的 `--rollback` 要用它自己的，不能用 pad1 的）。
3. 维护镜像 RAM 启动取几何：`out/persistent/maint/prepared.img`（`fastboot boot`，不落盘）里跑 `tablet.sh map`，存成 MAP.txt。
4. 生成单元档案：`python tooling/persist/unit_probe.py --from-map-file MAP.txt --serial <新序列号> --out out/unit-profile/piano-<serial>.json`。
   带序列号的档案不进仓库（private/ 或 ~/.config/piano/<serial>/）。档案类型见 `tooling/persist/unit_profile.py` 三种 kind，
   可安装的是 pad1 与 pad2-triple-os，`pad2-size-rule` 不可安装。
5. 之后按 `docs/INSTALL.md` 与 `skills/install-piano-macos/SKILL.zh-CN.md` 的装机流程走；`--expect-seed`、`--expect-store-part`、
   `--expect-store-lba`、`PIANO_UNIT_PROFILE` 全部换成新档案的值（pad1 的 `piano-7ccdd855-shim.json` 只用于 pad1）。
6. 新平板若 HyperOS 版本不同，先只读确认版本再决定用哪条 macOS 基线，不要边装边换版本。

## A 线 · pad1 上留下的未完成（若日后回做）

- `ul259-pixelalpha2` 正在 Mac 上编（像素 alpha 默认 + 分片 BO 视图计数），`ul258` 已编好留档，sha256 `04cced305356b6dd80dbfdf4cfc4dca6d7098b23bec1d2d75dcead37196b2067`。
- 光标默认值改了但没人看屏判决；`sysctl -w machdep.native_gop_cursor_probe=1024` 实时退回常量混合。
- WindowServer 野地址族 A 复现未跑；读数入口 `sysctl machdep.piano_gpu_paged`（第 0 行 `views=N late=N`）。
- 触摸轴同 boot 复验、widget/玻璃控件、硬复位与板内启动菜单两条腿、door-loop 的真实 round。
