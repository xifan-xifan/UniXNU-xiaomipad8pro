# 写计划：把 selector 装进 `boot_a`、把切换菜单装进 ESP（2026-11-29）

范围只有两个分区，都是本机已有备份、可逐字节回滚的：

| 写什么 | 目标 | 新内容 | 回滚件（已在校验过的备份里） |
| --- | --- | --- | --- |
| `boot_a`（LUN4 第 12 分区，512B 起 618800 长 196608） | macOS/Android 合图 | `out\persistent\boot-a-combined-ul18-sealed.img` 100,663,296 B `624535ffcbb689403b296dffe7866f5834d41364040feb0a069bc329ae6e9cd2` | `retained\backups\persistent-boot-20261128-092655-v3k3hmv5\boot_a.img` `7c444a2d...`（Android）与 `out\persistent\boot-piano-macos-persistent-v6-sealed.img` `df6d5a18...`（macOS） |
| ESP（LUN0 第 37 分区，first_lba 124289792，1 GiB） | 菜单与启动参数 | `out\persistent\esp-7ccdd855-k273-ul19.img` 1,073,741,824 B `5cde1759b34bbbfe117d0a455b15df6ba6a3cd7b9719bef917c1dfd13940b6d9` | `out\persistent\esp-mac-trial.img` `42eae0f9893f50ad5839e6cedc4fb58930cc617549240b05e69743acfb74e5e5` |

别的都不动：`xbl`/`abl`/`tz`/`hyp`/`vbmeta`/`dtbo`/`persist`/`super`/`metadata`/`userdata`、所有 `_b` 分区，
以及 `init_boot_a`/`vendor_boot_a`（只读）。ADB 口只 `flash boot_a`，不 `erase`、不 `--set-active`、不 `oem`。

## 一、写之前必须成立的前提（不成立就停手，不写）

1. ABL `getvar`：`product=piano`、`current-slot=a`、`is-userspace=no`、`slot-successful:a=yes`、
   `slot-unbootable:a=no`、`slot-retry-count:a` 记原值；任何一项与上表回滚件不配套就停。
2. 两块回滚件都在本机，SHA-256 与上表逐字相符（写完还要从介质读回再算一次，等于镜像哈希才算过）。
3. `boot_a` 新图的签名检查已经过：`PASS signed image matches the stock footer`；
   ESP 新图的读回检查已经过（打包器自带 FAT+mtools 双读，且 `--switcher` 会核对三个动作条目）。
4. 装机 FD `cd43d327...` 就是 `boot_a` 里那颗（`boot-v6-sealed.json` 与 ul18 记录一致），
   否则菜单动作在运行时不存在，写了 ESP 也没有派发。

## 二、顺序（一次会话里做完，中间不掺别的改动）

1. 进 ABL fastboot（本机唯一的一次实体动作：电源+音量下）。
2. 备份：从 ABL 读 `boot_a` 与 ESP 到本机，逐字节比对哈希；ESP 用 `dd` 读整块 1 GiB（`skip=485507 bs=1M count=1024`）。
3. 写 `boot_a`：`fastboot flash boot_a out\persistent\boot-a-combined-ul18-sealed.img`，写完 `fastboot boot` 不再使用；
   直接从 ABL 重启，看默认（SDAM flag = `0x00`）是否交给 UEFI 载荷并起 macOS。
4. 起 macOS 后：SSH 上来读 `sysctl machdep.piano_bootflag`（应仍是 0）、`kern.bootargs`、Data 里的老标记。
5. 写 ESP：`fastboot` 回 ABL 后 `dd` 整块（或维护会话的 `esp-final`），读回比对 `5cde1759...`。
6. 验收：
   - 菜单里出现 `Boot Android once` / `... by default`；选 `Boot Android once` → 重启 → 起 HyperOS；
     下一次重启自动回 macOS（one-shot 消费）。
   - macOS 里 `sysctl -w machdep.piano_bootflag=1` 这次要**能写进去**（`piano-bootflag-write=1` 生效后），
     重启进 Android，再重启回 macOS —— 这一段就是设备内/软件侧的往返，不需要 PC。
   - PC 侧切换照旧 `tooling\native\switch-round.ps1`，两边 Data 标记读回。
7. 任一步失败：立刻用回滚件写回（`boot_a` → `df6d5a18...`；ESP → `42eae0f9...`），读回校验，再排查；
   同一个失败没有新证据不重复写。

## 三、失败模式与出路

- **selector 交接失败，板子停在 pre-UEFI**：ABL 的电源+音量下恢复路在 selector 之前跑（`docs/uefi-switch-y12t-rebase.md`
  的兼容性一节），进 ABL 后把 `df6d5a18...` 写回去即可，ESP 与 Data 都没动。
- **菜单写了 flag 但选择器不认**：`sysctl machdep.piano_bootflag` 与 SDAM 读数会指出是没写进去还是没消费；
  `bootflag.sh once-clear` 能把一次性位清掉，默认位仍在 macOS。
- **ESP 写坏**：ESP 不在任何挂载点上，dd 整块回 `42eae0f9...` 就恢复原菜单与原参数（含 `data-store-lba`、seed）。
- **A/B 重试预算**：macOS 启动会烧 Android 的重试位，每轮都记 `slot-retry-count:a`，必要时按
  `docs/results-2026-11-28-ul8-audio-level-8-and-the-retry-recovery.md` 的流程复位。
