# 写计划：`ul145-selector` 一发 `boot_a`（2026-12-07，只改 boot_a，ESP 不动）

装机集 `ul141-gpuview.img`（`26069e64...`）与装机 ESP 保持不变；这一发改的是 LUN4 第 12 分区 `boot_a`，
把设备内菜单缺的那个读者（pre-UEFI selector）放上板子。

| 项 | 值 |
| --- | --- |
| 写入 | `out/persistent/ul145-selector-sealed.img` 100,663,296 B `a3dd49b06cefa8e9b78c478735baf7a459ddfec7f44d5171b38925b930102d3d` |
| 容器（未封签） | `out/persistent/ul145-selector.img` 40,853,504 B `565e78607feffdb51209a4c2a4d55d34e68322af588f005e7850efea90cc6a05` |
| selector | `out/selector/selector-ul145.bin` 12,528 B `63909e8c438acd61829bbdb5519987d620cff44b210783c47b838e31f0069822`（`make` + `make test` 全 PASS：无 FP/SIMD、全 PC 相对、版本标签在 80 字节元数据之后） |
| Android 半边 | `retained/backups/persistent-boot-20261128-092655-v3k3hmv5/boot_a.img` `7c444a2d6aa930cd...`（HyperOS OS3.0.309.0.WPYCNXM，boot patch level 2026-09-01 走 `--props-from` 原样进 AVB） |
| UEFI 半边 | kernel field `03d82afa8c877210...`，FD `cd43d32783abd865...`，与装机 v6 loader 逐字节相同（`tooling/switch/record-selector-boot.py` 六项 ok 才算出记录） |
| 回滚 | macOS loader `out/persistent/boot-piano-macos-persistent-v6-sealed.img` `df6d5a18...`；HyperOS `7c444a2d...`；两者哈希刚在本机复验 |
| 封签 | 本机自洽 key sha1 `aae7ce67628a4ef3252be20bc507be682ae98750`（与装机 v6 同一把），rollback 1788220800，salt `7c25631a...`，`pack-selector.py --check-signed` PASS |

## 与 12-05 那版的差别

1. selector 换成本机今天从 `firmware/selector`（main `5d958d97`）重建的那枚。11-29 的 `a93b1fa8` 早于
   `bootflag.h` 的 v2 编码：v1 读者看见 v2 字节按 foreign 处理（永远起 macOS），设备内菜单就还是切不动。
2. **ESP 不写**。`device-switch-round.ps1` 走的是 `bootflag.sh` + `PIANO_BOOTFLAG_BACKEND=sysctl`，
   装机 ESP 尾巴里已有 `piano-bootflag-write=1`，所以只需要读者；`--android-entry` 那一发（`ul128-switcher.img`）
   base 是 ul127，写它会顺带把 ul141 之后的启动参数倒回去，这一轮不碰。
3. R1 那道"不写盘先 `fastboot boot` 一次"的门重定为不可信判据：`fastboot boot` 把镜像送进 RAM，
   selector 与 BootShim 的落点和从分区起不一致，12-07 00:31 那次落到"三通道同时消失"既不说明 selector 对不对，
   又要人长按电源才能恢复（`docs/results-2026-12-07-the-selector-image-booted-from-ram-took-no-partition-and-left-no-channel-to-recover-through.md`）。
   这一发改用 `maint-session.py ... --dry-run` 做写前静态对齐（FD、槽位、vendor/init_boot 配对、ESP 配对），
   真正的判据放在持久写之后：默认条目必须仍起 macOS，`machdep.piano_bootflag` 读回 0，桌面 marker 读回。

## 前提（逐条对过）

- 装机 FD 就是 `cd43d327`，FD 里三条菜单派发在（`action: android` / `android-default` / `macos-default`）；不重打 FD。
- `machdep.piano_bootflag: 0`、`machdep.piano_boot_guard: healthy`（06:3x 实机读），首启应当仍是 macOS。
- ABL getvar 在 ABL 里现取：`product=piano`、`current-slot=a`、`slot-successful:a=yes`、`slot-unbootable:a=no`，`slot-retry-count:a` 记原值。
- `init_boot_a` / `vendor_boot_a` 只读只备份（`backup` 步会自己要求这两个的校验备份在 state 里）。
- 不 `erase`、不 `--set-active`、不 `oem`、不碰 `super`/`userdata`/`metadata`/`vbmeta`/所有 `_b`。

## 顺序

1. macOS 侧写 marker 并 flush Data（`store_rd` 计数继续走）。
2. 进 ABL：COM5 `reset fastboot`（装机集也带 `piano-reset-after=1200 piano-reset-to=bootloader` 那道门做后备）。
3. `python tooling/persist/maint-session.py s maint-boot map backup boot-a check maint-exit --boot-image out/persistent/ul145-selector-sealed.img --dry-run`
   看它认不认这枚 selector、FD/槽位/配对是否逐条对上；不认就停手，不写。
4. 同一串去掉 `--dry-run`，补 `--selector-r1 a3dd49b0... <写前从介质读回的整块 ESP sha256>`。
5. `fastboot reboot`：默认条目起 macOS -> `sysctl machdep.piano_bootflag machdep.piano_boot_guard`、marker 读回、
   `machdep.piano_data_io` 仍是 `seed=b2583ea517732505` / `store=117735999`。
6. 设备内菜单两腿：`device-switch-round.ps1 -Direction android`（写 marker + 翻 flag + 重启，应当起 HyperOS，adb 读回 marker）、
   `-Direction macos`（回到 macOS 读回同一 marker）。之后 `-Prefix "ul141,ul141acc2,ul144,ul145"` 重生成验收表，
   设备内菜单那两行才允许从 FAIL 变成引用。

## 恢复设计（这一发不会把门焊死）

- `boot_a` 里那颗 FD 与装机那颗逐字节相同，ABL 与 fastboot 通道不换；写坏的判据是"起不了 macOS 也起不了 HyperOS"，
  那种情况下板子要么停在 ABL（fastboot 在，直接 `fastboot flash boot_a df6d5a18` 那枚回滚），要么黑屏（需要机主长按电源一次，
  落 ABL 后 `logs/ul145-recover.log` 那条监听链会自动写回滚件）。
- 写前的整块 ESP 与 `boot_a` 原样读回留在 `retained/backups/persistent-boot-*`，逐字节比过哈希才继续。
- 若 selector 起 HyperOS 而不是 macOS：`adb reboot bootloader` 回 ABL 写回滚件即可，HyperOS 侧不需要按键。
