# WRITE-PLAN - 清空数据、把平板恢复成只有安卓

板 `7ccdd855`，装机集 `ul257-blendalpha.img`，HyperOS `OS3.0.309.0.WPYCNXM`（adb 在线，`sys.boot_completed=1`）。
所有者 2026-12-12 21:2x 指示：数据清空，恢复只有安卓的状态。

## 本机被持久改写过什么（盘点，全部只读核过）

| 位置 | 状态 | 证据 |
| --- | --- | --- |
| GPT（LUN0/LUN4，主备） | **从未改动**：145 次写入前备份里 `lun0-gpt-primary` 全同 `12710135635beee2...` | `retained/backups/persistent-boot-*/` |
| `userdata` / `super` / `metadata` | 项目从不触碰（docs/INSTALL.md 恢复节、docs/persistent-boot.md:411） | 文档 + 备份清单只含 boot 三元组与 ESP 尾部 |
| `boot_a` / `init_boot_a` / `vendor_boot_a` | **被改过**（启动选择器 + loader）：`a3dd49b0` / `56197797` / `7f766f1d` | `persistent-boot-20261212-181430-s1wpf5i_/SHA256SUMS` |
| `linux_rootfs` 尾部 ESP + `linux_data` 里的 Data 存储 | 被写入 macOS 启动集与用户态；Android 自身的启动不读它 | 同上（`linux_rootfs-tail-esp.img`、`linux_rootfs-store-header.img`） |

结论：要回到"只有安卓"只需把 A 槽 boot 三元组换回原生 Android。ESP 里的 macOS 启动集不会被原生 `boot_a` 读到，留着不生效；
Deep 清理（把 ESP/存储区清零）列为可选项，不在本计划内，因为它要写 1 GiB 而收益只是省磁盘。

## 备份校验（执行前）

- 目标三元组 `retained/backups/android-set/`：`boot.img ec345e82...`、`init_boot.img 15b8ea5d...`、`vendor_boot.img 26d3269b...`，
  实测哈希与 `SHA256SUMS` 一致；三者同时等于 2026-11-16 原始转储里 **B 槽** 的 `boot_b`/`init_boot_b`/`vendor_boot_b`
  （B 槽从未被我方写入），所以这是未经改动的原生 Android 镜像。
- 回滚三元组 `out/persistent/teardown-rollback-macoset/`：从今日 18:14 备份复制，boot/init_boot/vendor_boot
  实测哈希分别 `a3dd49b0` / `56197797` / `7f766f1d`，与备份清单一致，尺寸与分区大小逐字节相等（100663296 / 8388608 / 100663296）。
- 兜底：ABL 下任意 RAM 镜像仍可启动（docs/persistent-boot.md 恢复节）；`stock-dump-20261116/` 另存 2026-11-16 的
  boot/init_boot/vendor_boot/dtbo/vbmeta/recovery 原图，全部 `verified: true`。

## 步骤

1. `adb reboot bootloader` 进 fastboot；核对 `product piano`、`unlocked yes`、`current-slot a`、`is-userspace no`（工具自带这四项检查，不符即中止）。
2. `tools/piano-switch.py --serial 7ccdd855 --images retained/backups/android-set --rollback out/persistent/teardown-rollback-macoset`
   写 A 槽三元组；写失败时工具自己回写回滚三元组后报错（docs/persistent-boot.md:411 的 Android 一行）。
3. `fastboot reboot`，等 adb；验收：`7ccdd855 device`、`ro.build.version.incremental=OS3.0.309.0.WPYCNXM`、`sys.boot_completed=1`，
   且不再出现我方 kext 的串口输出。
4. 数据清空：再进 fastboot，`fastboot erase userdata` + `fastboot erase metadata`（不用 `flash_all_lock`，不用 recovery 按键），重启。
5. 验收首次开机：Android 正常进引导页，`sys.boot_completed=1`；串口无 PianoA830/PianoPower 行。
6. 收尾：door-loop 保持停止，`out/persistent/installed.json` 标记为已拆除；写 `docs/results-2026-12-12-...md` 记全部读数。

## 恢复设计

- 想再回 macOS：把 `teardown-rollback-macoset` 三元组写回 A 槽（同一工具，方向互换），ESP 里的 `ul257`/`ul258` 原样还在盘上，
  按 `maint-session.py ... slot-success-crc` 修槽位标记即可，参照 persistent-boot.md:411 的"切回 macOS"一行。
- 唯一不可逆的是第 4 步的 userdata 清空；所有者已说明执行任务前就是出厂状态、上面没有数据。
