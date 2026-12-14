# TASK.md - 2026-12-12 深夜（压缩后先读这个）

## 结论先说

pad1 `7ccdd855` 已经按所有者要求**只剩安卓**：A 槽三元组换回未改动的原生集（`retained/backups/android-set`，与 11-16 转储的 B 槽逐字节相同），
启动 `OS3.0.309.0.WPYCNXM` / slot `_a`；`esp`、`linux_data`、`linux_rootfs` 已擦（macOS 内容与 24.0 GiB Data 存储都不在盘上了）；
`/data` 用"写零打头 + 重启重建"真正清空（`fastboot erase userdata` 在这块板上是假 OKAY，详见结果文档第 2 节）。
剩下的只有所有者自己走一遍引导页。全过程与读数：
`docs/results-2026-12-12-erase-userdata-answers-okay-and-leaves-the-data-intact-so-the-head-has-to-be-written.md`。

想再回 macOS：`out/persistent/teardown-rollback-macoset`（boot `a3dd49b0` / init_boot `56197797` / vendor_boot `7f766f1d`，哈希已核）
+ 重新写一份 ESP（`ul257-blendalpha.img`、`ul258-pixelalpha.img` `04cced30...` 都在本机）。

分区恢复：**已完成**（2026-12-12 深夜，所有者确认"没有数据，直接正"）。GPT 写回出厂一对，先备后主、两次回读哈希都等于
`9c096761…`/`f8b53b45…`；Android 正常启动、槽位 `_a`、写前数据未动。随后按 12-12 验证过的路线把 64 MiB 零写入 `userdata` 头部并重启。
16 G 占用经只读核查确认无用户内容（`/data/local/tmp` 已空、41 个三方包全是预装、`device_provisioned=1`）。
读数与步骤：`docs/results-2026-12-12-pad1-gpt-restored-to-factory-and-userdata-is-being-rebuilt-at-the-full-size.md`。
**已验证**：重建后 `df -h /data` = 461G 总 / 12G 用 / 449G 余，`sys.boot.reason=reboot,factory_reset`，引导页已走完。
所有者看到的"无限重启"是擦除后的重建重启，系统已稳定。唯一剩的核对：下次进 fastboot 时
`getvar partition-size:userdata` 应为 `0x73517FB000`。

## 现在的主线：新平板（A 目标，`9bcdfed5`，24 GiB / 1 TB CSOT 档）

只读基线已完成，读数、GPT 转储与档案全在 `docs/results-2026-12-12-the-second-unit-measured-24-gib-1-tb-and-a-stock-table-of-its-own.md`。
要点：BL 已解、构建与 pad1 同为 `OS3.0.309.0.WPYCNXM`；分区表出厂原样（`esp`/`linux_*`/`macos_*` 全无）；
GPT 主备已转储并在设备上回读校验；A 槽 `boot_a` `7c444a2d`、`vendor_boot_a` `7f766f1d` 与 pad1 相同，
`init_boot_a` `156400bb` 是出厂包那份（pad1 的 `56197797` 不是），所以两台不可互刷。
档案：`out/profiles/9bcdfed5.json`（`detect-unit.py` verdict OK，1TB 默认 triple-os）、`out/profiles/9bcdfed5-probe.json`。

按顺序还缺：

1. 平板状态：维护镜像里 `reboot` 之后 USB 上消失了四分钟（无 adb、无 fastboot、无 PnP 条目），需要看一眼屏幕；
   没写盘，长按电源或 power+音量下进 ABL 都安全。
2. 装机的字节级回滚：`boot_a`/`init_boot_a` 只有哈希没有字节。Windows 入站被挡（平板 wget 到不了主机 8000，
   ping 与 2323 正常），所以 `tablet.sh send`（9000）也用不了。补一条维护 /30 的入站放行规则需要管理员权限，这是装机前必做。
3. 尺寸与数据：1TB triple-os 的默认值（userdata 128 GiB / esp 2 GiB / macos_data 513 GiB / linux_rootfs 128 GiB / shared_data 196 GiB）
   只是档默认，要所有者定；`/data` 上 29 GB 真实数据在改 GPT 切分区时保不住（f2fs 不能缩），只能他决定。
4. CSOT `42-02-0a` 的 on-command 与 PPS 仓库里没带（`data/panel/README.md:30`），面板厂商在这台上也没读出来
   （维护镜像无 debugfs/gpio，ABL 无该 getvar）。这是这台机器显示的第一个真前置，来源是 pin 住的 Linux 驱动。

## Mac 上的编译

`ul259-pixelalpha2` 正在重跑（HEAD `16831597`：光标像素 alpha 默认 `ededcf9b` + 分片 BO 视图计数 `04e6382f`/`16831597`）。
上一轮 red 是我把 `multi_->getRetainCount()` 写进了主机编译，`16831597` 按 `descriptor_` 那边的老规矩加了 `#ifndef ADRENO830_HOST_TEST`。
`macos.log`/`upstream.log` 里 `test_a830gmu`、`test_a830gmufw` 报 build，另有 `adreno-firmware.log` 的 git RPC 超时——本轮重跑要看清是不是网络。
脚本：`mac-lan:~/Codex/ul259-pixelalpha2-all.sh`（在 ul257 基础上加了 PianoA830 重建与 .o 新旧闸门）。

## pad1 上未完成的 macOS 事项（若回做）

- 光标默认值改了但没人看屏判决；`sysctl -w machdep.native_gop_cursor_probe=1024` 实时退回常量混合。
- WindowServer 野地址族 A：`sysctl machdep.piano_gpu_paged` 第 0 行 `views=N late=N` 才是读数口；ul257 不带计数。
- 触摸轴同 boot 复验、widget/玻璃控件、硬复位与板内启动菜单、door-loop 的真实 round。


## 新平板 `9bcdfed5` 的只读快照（2026-12-12 深夜，全部未写盘）

`ro.product.model=25091RP04C`、`ro.product.marketname=Xiaomi Pad 8 Pro`、`ro.soc.model=SM8750P`、`ro.boot.hardware=qcom`。
HyperOS `OS3.0.309.0.WPYCNXM` / `BP2A.250605.031.A3`，与 pad1 同一份构建；`slot=_a`；
`verifiedbootstate=orange`、`vbmeta.device_state=unlocked`、`flash.locked=0` → **已经解 BL，不用等等待期**。
`MemTotal 23852152 kB`（22.7 GiB 可见，24 GB 档）；`df /data` 显示 **969 G**、已用 27 G。

**关键读数：这台的分区名里没有 `esp` / `linux_rootfs` / `linux_data`**（by-name 只有 metadata/super/userdata 落在 sda），
而 userdata 是整盘的 969 GiB。对照 pad1 的 376.27 GiB + 那三块（1 + 20 + 64 GiB），可以定论：那三个分区是本项目的安装器切的，
不是小米出厂就有。于是 pad1 那个"85 GiB 能不能还给安卓"现在有参照了——这台就是出厂态。

**风险先说**：这台 `/data` 里已经有真实数据（`dumpsys diskstats`：App 16.5 GB、App Data 2.1 GB、共 27 GB）。
装 macOS 要重写 GPT 切出 rootfs/pool/esp，userdata 只能重格式化成更小的尺寸，f2fs 不能缩——
所以那 27 GB 在装机时保不住，必须先出机备份或接受丢失。这一条要所有者明确表态后才谈装机。

下一步只读三件（需要它进一次维护 RAM 镜像，不写盘）：转完整 GPT、`tablet.sh map` 出内存图、dd 它的 `boot_b` 三元组算哈希
（用来确认它出厂 boot 与 pad1 的 `android-set` 是不是同一份镜像，因为构建号相同、机型相同）。

## 2026-12-13 磁盘迁移与清理（已完成，junction 布局）
- out/、retained/、logs/（共 504.1 GB）已移至 F:\piano-data\{out,retained,logs}，仓库原路径为 junction；此后对这三个目录的一切写入都落在 F 盘。E 盘可用 57.7 → 559.3 GB，F 盘可用 642.3 GB。
- robocopy 三段汇总：logs 7.001 GB/6395 文件、retained 221.690 GB/23130 文件、out 275.369 GB/18254 文件，内容零丢失。out 段"失败 92"= k27-independent-20261120\host-run\llvm20-debs 的 92 个悬空符号链接（11 月死实验，0 字节，其目标文件内容已随实体文件复制），链接结构本身丢弃。
- 已删：retained\apple-26C5035r\141-22233-021.dmg.aea.partial3.corrupt-20261114-1815（2.68 GB 损坏下载残件）、仓库根 4 个命令事故垃圾文件（$KH、$UKH、-ne、-silentlycontinue）。
- 已停止 12-12 20:11 起遗留的常驻采集 capture-com.ps1 -Resident -Supervised（每 30 分钟在 E:\...\logs\usb-console\resident 重建目录写 4261 B 无设备状态文件，阻碍迁移；平板未连接时纯空转）。需要时重启：powershell -NoProfile -File tooling\native\capture-com.ps1 -Resident -Supervised -ExcludePorts COM6,COM7。其 3 个残留日志已并入 F:\piano-data\logs\usb-console\resident\（0919 同名冲突件改名 .removed-from-e）。
- 事故记录：今日仓库根 21 个被跟踪文件（.gitignore、TASK.md、HANDOFF.md、README.md、board.toml、feeds.toml、VERSION、WRITE-PLAN* 等）曾全部从工作树消失（目录与子目录内容完好、回收站空、reflog 无 git 操作、无活动子代理，原因未查明）。已 git restore 全部恢复，与 HEAD 零差异；删除时无未提交改动，零丢失。若复发，先排查并行会话与第三方清理工具。
- 可选深清理（均为唯一副本，须所有者确认后执行）：retained\backups 的 persistent-boot-* 共 145 份滚动快照约 187 GB——保留最新 20261212-181430 与 switch-round.ps1 依赖的 20261128-092655 后可删约 143 份 ≈185 GB；out\persistent 顶层 ul*.img 495 件 209.9 GB（installed=ul257-blendalpha.img，docs 引用 147 个名字）；out\no-demura-control 20.3 GB 死实验目录。
- pad2（9bcdfed5）当前 USB 不可见（adb/fastboot 枚举为空，仅存 Xiaomi Bus Enumerator 节点）；继续装机前需重新进入 fastboot/adb。
- F 盘另有约 200 GB 非本次迁移产生的写入（迁移窗口内 F 可用降幅大于 robocopy 落盘量）；若非所有者自己的下载/同步，需另行排查。- 2026-12-13 午后：pad2（9bcdfed5）重新接入（adb 可见、BL unlocked、电池 OK、current-slot a）。**实测固件已是 OS4.0.5.0.XPYCNXM**（Android 17，CP2A.260605.016，patch 2026-10-01，fingerprint 与 detect-unit 的 os4.0.5 known set 精确一致）；12-12 基线探针记录的同 serial 固件是 OS3.0.309.0.WPYCNXM——中间固件变过（OTA/重刷，原因待所有者确认）。本地无 3.0.309 固件包（out/retained 已搜）。detect-unit 全量跑通：verdict OK，profile → out/profiles/9bcdfed5.json（LUN0 257780736 块，1TB 档，RAM 24 GiB 档），默认 triple-os 表：userdata 128 | esp 2 | macos_data 513.02（seed 512）| linux_rootfs 128 | shared_data 196.47 | 保留尾 2 GiB；条目 1-33 逐字节不动，userdata 保留 stock 起点与 GUID、只动终点。分区可调性结论：userdata 是 f2fs——缩分区必须清 /data，装好后也无处就地扩；macOS 侧 seed（16..512 GiB，默认已到顶）后续可整套 store copy 改（数据保留、耗时）。待所有者定：① Android 分区大小（默认 128 GiB 或更大）② 构建基线（跟随 4.0.5.0 还是回刷 3.0.309）。上游 lenzhang/UniXNU-xiaomipad8pro 的 raw README.zh-CN.md 今日 404，下次上游同步再核（可能改路径/分支）。- 2026-12-13 晚：所有者拍板 ①基线=os4.0.5.0 ②macOS 侧共 256 GiB；goal 新增硬性要求"方案不要影响后续 AB 槽升级安卓系统"。已执行：
  - detect-unit 重跑（live getprop → getprop-os405-live.txt）：known_set=os4.0.5（fingerprint :17/CP2A.260605.016 精确一致），verdict OK。GPT head 实解析：EFI PART@4096、altLBA=257780735 → 257780736 块，与 map/getvar 三方一致；12-01 模板的 stock pins 与 257933312 属另一单位/形状，弃用，stock pins 将由 pad2 自己 backup 阶段实捕记录（无 pins 的 profile 被 build-gpt-pad2 拒绝）。
  - 硬约束：USERDATA_GIB_MAX=128 —— Android /data 上限 128 GiB（"one-eighth"设计规则），"安卓拿剩余全部"不可表达；余 ~584 GiB 作保留未分配尾（装后可不丢数据重划）。已告知所有者，GPT 写前可改（重建表秒级）。
  - triple-os 表（layout --triple-os 校验通过）：userdata 128 | esp 2 | macos_data 193.02（seed 192，W=50333185，store 37714431..88047615 + 1 GiB 储备）| linux_rootfs 32 | shared_data 30.01 | 保留尾 584.47 GiB（104564736-257780730）。spec=private\piano-9bcdfed5\layout-spec.json；completed profile=out\profiles\9bcdfed5-triple-os.json；WRITE-PLAN=private\piano-9bcdfed5\write-plan\pad2-write-plan.{json,txt}：gpt/store/esp/shared/boot_a 均 MISSING（producer 已注明），rootfs EMPTY（可选，macOS 从 pool 启动）；boot_a 选择器字节 unit-agnostic（pad1 字节可复用；线索 out\selector\selector*.bin、out\persistent\boot-v145-sealed.json）。
  - OTA 兼容分析（goal 新要求）：install 守卫永不写 _b/固件/super/条目1-33（逐字节同），B 槽恒有 stock 三元组 → 安卓 OTA 机制完好、照常升级；交互=OTA 覆写非活动槽三元组（macOS 选择器在 A）→ 升级后 macOS 引导三元组需重刷一次（pool/ESP/shared #35-38 不受 OTA 影响，无人值守 switch round）；跨版本后 macOS 引导集需对新固件 known set 重验（pin 机制）。本项目从未实测双系统状态下的 OTA（docs 无 OTA 记录）→ 装机后首次 OTA 列为验证里程碑。回退梯完整（rollback-boot-a/esp/store/shared/gpt）。
  - 备份路径核实：backup-partitions.sh 硬性要求 root（adb root 或 Magisk su，无则 die；pad2 stock 两者皆无）→ 必须经维护镜像的 adbd root 跑（PIANO_V110：maint-session 找 ~/Downloads/XiaomiPad8Pro-Ubuntu/v1.1.0 → ~/.config/piano/env → private/v1.1.0；本地资产 out\inputs\v110\piano-ubuntu-v1.1.0-boot.zip 146MB + ram-auto8.fd 3MB）。设备阶段前用 test-prepared-maint-image.py + PIANO_TEST_NO_REAL_DEVICE 假 shim 彩排，并确认 v1.1.0 镜像对 pad2/os4.0.5/24G 可用。
  - README"本版仅限参考设备/非参考设备不能写盘"为 Ubuntu 时代旧文；实际单位守卫=stock_gpt pin 不符即拒。PIANO_BACKUP_DIR 拟=F:\piano-data\backups（遵"往 F 盘写"）。- 2026-12-13 夜：pad2 备份链推进（设备=维护镜像内，telnet .214:2323 root 可用，idle 3600s）。① 维护镜像 pin 验证通过（out\inputs\v110\release\boot\boot-ram-maintenance.img sha 54001a50…=maint-session pin）；~/.config/piano/env 已改 pad2 值：PIANO_SERIAL=9bcdfed5、PIANO_MAINT_HOST=10.80.254.214（per-unit /30=10.80.254.212/30，serial b2=0xfe、base=0xd5&0xFC=212 推导，与实测以太网5=10.80.254.213/30 一致）、PIANO_V110=out\inputs\v110。② install-pad2.sh detect 阶段 PASS；maint-boot：ABL 检查全绿、prepared.img（androidboot.serialno=9bcdfed5，sha 验证）RAM 启动成功、tablet.sh 安装卡在 wget host:8000 超时——现有防火墙规则 piano-maint-usb-link（RemoteIP 192.168.88.0/24）与 piano maintenance USB link（10.80.216.84/30=pad1）均不覆盖 pad2 /30。③ 已发起 UAC：规则 piano-maint-usb-link-pad2（dir=in allow TCP 8000-9000 remoteip=10.80.254.212-10.80.254.215 profile=any），consent.exe 等待所有者点击；点击后自动续跑：maint-boot 重跑→map→backup。④ 备份通道事实：maint-session 原生 backup 步=GPT 头(LBA0-5)/尾(末5 LBA)+boot_a/b+vendor_boot_a+init_boot_a+esp 区（~2.3GB，幂等、tablet/host 双向 sha 校验，写 PIANO_BACKUP_DIR/persistent-boot-<time>/，F:/piano-data/backups）；receive()=host 监听 .213:9000 平板推送（入站）。install-pad2.sh 的 backup 阶段（backup-partitions.sh）需要 adb+by-name+root：维护镜像无 adbd/无 by-name、pad2 stock 无 root（debuggable=0 无 Magisk）→ 该阶段在 pad2 不可行，改用 maint-session 原生 backup 步（其范围=后续步骤要写的全部区域）。⑤ backup 完成后：lun0-gpt-primary/backup 的 sha 记入 profile stock_gpt（build-gpt-pad2 无 pin 即拒）→ write-plan --backup-dir → gpt READY。⑥ ESP 构建配方已定位：mac-lan:~/Codex/ul257-blendalpha-all.sh（tip-main 树、kc-build 重建、build-k273-esp.py --base ul245-control.json、PIANO_UNIT_PROFILE 提供 store_partition/store_first_lba）；pad2 需自建 unit profile（boot_esp.store_partition=macos_data、store_first_lba=37714431、seed 192、disk_guid/GPT pins 从 gpt-head.bin 与备份集取）；build-esp.py --unit-profile 有 DDR top 检查（pad2=24G，--ram 档只有 8g/12g/16g，需按 check_unit_profile 语义确认 24G 用哪档）。⑦ Windows 的 python3 是 WindowsApps 空壳：shim F:\piano-data\bin\python3→D:\python3\python.exe(3.13.12)，bash 调用时 PATH 前置 /f/piano-data/bin；git-bash=D:\Git\bin\bash.exe(5.3)。⑧ pad1 旧会话残锁 out\persistent\.maint-session.lock（12-12）未动；pad2 每单元目录 out\persistent\9bcdfed5\ 已建（maint/prepared.img、session/）。- 2026-12-13 深夜（UAC 等待期先行工作）：① pad2 disk_guid=8BD17FF0-167A-F9AC-FB43-0F815D576AFC（gpt-head.bin LBA1 解析）。② RAM 档确定：ram_profiles.py 的 16g 为最大档、其 run 含于 24G 机器的 run（"the 24 GB reference unit boots 16g" 实测行）→ pad2 用 --ram 16g + unit-profile，无需改工具。③ Mac tip-main 锁定输入集完整且哈希验证：ul257-blendalpha.img=3359452e…(=installed.json)、kc-ul257.bin=79730e65…(=installed.json inputs.kc)、ul257-blendalpha-base.adt(17328B)、ul245-control.json、out/firmware(PianoAudio/PianoVideo) 俱在；树 HEAD 已前移到 16831597（ul257 建于 1eabf004）→ pad2 的 ESP 复用锁定产物、不重建 kc、不混版本。④ pad2 ESP 构建蓝图（Mac）：build-k273-esp.py --base ul245-control.json --entry macos --kc out/k27/kc-ul257.bin --adt out/persistent/ul257-blendalpha-base.adt --firmware-dir out/firmware --expect-store-part macos_data --expect-store-lba 37714431 --esp-hiddsec 37187584 --esp-blocks 524288 --store-bounds 37711872 88309759；--expect-seed 取 base json 的 data_store.seed 前 16 位；pad2 unit profile 需 boot_esp.store_partition/store_first_lba + ram 事实（ram_profile=16g、ram_run_top 由 unit_probe/ram_profiles 从 pad2 dram iomem 导出）+ disk_guid/lun0_blocks。⑤ 显示前置（pad2 特有，阻塞"首进 macOS 桌面"但不阻塞备份/GPT）：data/panel 只有 BOE 35-02-0b 表（pad1 的）；pad2=CSOT 42-02-0a，on-command/PPS 仓库未带且从机器读不出（data/panel/README.md:30、TASK.md:38、HANDOFF:1580）→ 须从 pin 的 Linux 驱动提取 CSOT 字节、做主机侧表+测试（packed128 同款逐字节校验）、重建 PianoDpu/kc（触摸固件已 boe/csot 双槽各 245760B 打入，docs/kc-space.md:84）→ 新 kc → 新 ESP；否则 DSC 参数错、面板初始化失败。⑥ 状态：UAC 规则 piano-maint-usb-link-pad2 仍未点击（consent 挂起）；维护环境存活（.214 ping 2ms、telnet 2323 可用、idle 3600s）。- 2026-12-13 深夜更正（**重要**：前条⑤的"CSOT 显示前置"不成立）：在线维护环境 dmesg 给出硬件级面板判型——`panel-novatek-nt36532 ae94000.dsi.0: panel ID 1: p81 35-02-0b (BOE)` + 触摸侧 `nt36532e-thp spi0.0: lcd-id 1 (boe), firmware novatek/piano/novatek_nt36532_piano_fw_boe.bin`——两枚独立 IC 一致：**pad2 面板 = BOE 35-02-0b（panel ID 1），与 pad1 同变体**。TASK.md:22 的"CSOT 档"标签与 :38"显示第一真前置"作废（当时读不出 panel ID——维护镜像无 debugfs/gpio、ABL 无该 getvar——按档位猜了 CSOT；现经维护镜像 telnet dmesg 直接读出）。后果：pad2 的 macOS 显示用仓库现有 BOE 表 + kc-ul257.bin（内含 BOE 面板表与 boe/csot 双触摸固件槽），无需 CSOT 提取、无需重建 PianoDpu/kc；ESP 构建按前条④蓝图走（锁定输入 + pad2 表号）。显示路径剩余核查点：构建所用 ADT 的面板变体描述须为 BOE（pins 注：panel-variant ADT 按 GPIO100 panel ID 在本仓库生成）。- 2026-12-14 03:0x 恢复与进展补记：机器 02:51 由所有者重启（exFAT 死锁解除；197GB fsutil 测试文件已删，F free 640GB）。UAC 规则 piano-maint-usb-link-pad2 已生效。pad2 维护环境超时后已自动回 stock Android（00:17 起，指纹 OS4.0.5.0 ✓，电池 84% 充电中）。产物完好：ESP 2GiB sha 38b4d061… + 记录 + store-header 4096B + shared 片段（out\persistent\9bcdfed5\）。本轮完成：private\piano-9bcdfed5\shared-pad2.img 组装（fsutil createnew 0.13s + head 64MiB/tail 8KiB 覆盖；size 211594246656 精确、sig@1024='HX' ✓）。**机器教训：truncate() 在 F:/E: 都会零填充增长（曾死锁），大文件一律 fsutil file createnew**。macOS 侧定案（seed 模型：Data 容量=seed 尺寸；唯一干净 seed=first-install 24GiB@7e9bd39b）：userdata 128 | esp 2 | macos_data 25.02（W(24)@37715775-44007423）| linux_rootfs 32 | shared_data 197.06 | 保留尾 585.42。ESP 构建命令=build-k273-esp.py --base ul245-control.json --entry macos --kc kc-ul257.bin --adt ul257-blendalpha-base.adt --firmware-dir out/firmware --seed first-install --expect-seed 7e9bd39b72da851d --expect-store-part macos_data --expect-store-lba 37715775 --esp-hiddsec 37187584 --esp-blocks 524288 --store-bounds 37711872 44269567 --drop-arg native-ufs-root-part --arg native-ufs-pool-only=1 --arg data-store-part=macos_data --arg data-store-lba=37715775 --arg native-ufs-shared-part=shared_data --arg data-store-concurrent=2（守卫全过；pool-only 行必须无 native-ufs-root-part，common.pool_store 硬校验）。WRITE-PLAN 终版=private\piano-9bcdfed5\write-plan-final：store/esp/shared/boot_a READY，gpt 待备份集。下一步：maint-boot→map→backup（maint-session 原生步，~2.3GB）→pins 入 profile→build-gpt-pad2→gpt READY→按 plan 写盘→首启验收。

## 2026-12-14 GPT builder unblocked; tables built; WRITE-PLAN gpt stage wired (host side done)

- build-gpt-pad2.py accepts pad2's OTA-relocated stock backup GPT (entries at blocks-7, LastUsable blocks-8):
  position from the backup header's entries_lba, CRC cross-check where the tail bin cannot hold the array, new
  backup copy normalized to blocks-5, primary byte-strict. Relocation regression case added (skipped without the
  reference bins). Host JSON reads now utf-8 (gbk crash fixed); test-pad2-layout.py 24 OK / 12 skipped.
  test-install-pad2.py / test-install-preflight-invariants.py red on Windows only (bash/fcntl/mtools) - pre-existing.
- Built on the unit's pins: new-primary.bin d7fe64b7... (LBA 0-5), new-backup.bin 7596c15e... (LBA 257780731-735),
  1842 whitelisted diff bytes, parse-back clean. gpt.json + gpt-head/gpt-tail.bin in out/persistent/9bcdfed5.
- WRITE-PLAN (private/piano-9bcdfed5/write-plan-final): gpt BUILT; store/esp/shared/boot_a READY (sha unchanged);
  rootfs EMPTY (pool-only). --check passes.
- 256 GiB question answered: Data capacity = seed size (24 GiB, the only clean seed); the split 24+32+197 is the
  boot chain's shape; shared_data can grow from the tail if the owner wants. Main line unchanged.
- Next (device, authorized): maint-boot -> gpt -> android -> system (store-fresh/shared-format/boot-a/esp) ->
  verify -> first-boot acceptance. Tablet state to re-check first (last known: stock Android OS4.0.5.0, no data).

### pad2 gpt stage DONE on the device (2026-12-14 ~05:0x, session log .tmp/session-gpt-20261214.txt)

- Session `--serial 9bcdfed5 --profile out/profiles/9bcdfed5.json map backup gpt check maint-exit` (PIANO_BACKUP_DIR=F:/piano-data/backups) exited 0.
  The first dry run failed ("partition linux_data: not one that tablet.sh map reports"): without --serial the session used the repo-level
  out/persistent, whose pad1-era installed.json/state resolved an old 27.3 ESP record (store on linux_data). --serial 9bcdfed5 selects the
  per-unit OUT (out/persistent/9bcdfed5) and the dry run then planned clean. Lesson: always pass --serial for pad2 sessions.
- map: live GPT = known stock (old, pins 3efc6be9/6966ce22). backup: the existing NAS set persistent-boot-20261214-033741-wkpidujh re-verified
  idempotently (ESP region a7c744c1..., manifest+SHA256SUMS match). gpt: gpt-tail.bin 7596c15e... written at LBA 257780731 FIRST (read back ok),
  then gpt-head.bin d7fe64b7... at LBA 0 (read back ok); sgdisk -v "No problems found"; kernel remapped.
- check: GPT = gpt.json new tables; boot_a/boot_b/vendor_boot_a/init_boot_a unchanged; ESP region unchanged; the five partitions are exactly the
  table's (userdata sda34 3632128+33554432, esp sda35 37187584+524288, macos_data sda36 37711872+6557696, linux_rootfs sda37 44269568+8388608,
  shared_data sda38 52658176+51658752), all disjoint. maint-exit returned the tablet to ABL fastboot; host read
  `partition-size:userdata = 0x2000000000` (exactly 128 GiB, no ~8 GiB shortfall) and `current-slot: a`.
- Note: pad2's boot images changed with the 3.0.309->4.0.5.0 OTA: boot_a is now 4881ea58... ("unknown contents" to the tooling's known set,
  unchanged by this session), boot_b 7c444a2d... (the old 12-12 boot_a value). The 12-12 baseline line "boot_a 7c444a2d" is pre-OTA history.
- android stage started: `fastboot reboot` sent ~05:1x. Android boots once and reformats the shrunk userdata (by design, INSTALL.md); then it
  must come back to fastboot (adb reboot bootloader when USB debugging allows) for the system stage (store-fresh/shared-format/boot-a/esp).

### pad2 android stage: the old f2fs mounted on the shrunk partition (no auto-reformat on this board); wiped with the verified 12-12 head-zero route (2026-12-14 ~05:1x)

- After the gpt stage + `fastboot reboot`, Android (OS4.0.5.0.XPYCNXM, slot _a) came up far enough for adb, but
  `sys.boot_completed` stayed empty (>7 min) and /data was mounted rw as the OLD f2fs: stat -f /data = 254148089 blocks
  x 4096 = 969.5 GiB (the stock geometry), df reported 97G used / 872G free, while ABL reads partition-size:userdata =
  0x2000000000 (128 GiB, the new table). The kernel mounted the stale superblock despite the size mismatch, so init's
  mount-failed -> reformat trigger never fired: INSTALL.md's "Android reformats it at its next boot (by design)" does NOT
  hold on this board without help. pad1 hit the same wall (docs/results-2026-12-12-erase-userdata-answers-okay-...):
  `fastboot erase userdata` there was a fake OKAY (a single UNMAP), and the fix that worked was flashing 64 MiB of zeros
  over the head of userdata.
- The owner had authorized the wipe ("平板上已经没数据了，随便刷"). Applied the verified route: `adb reboot bootloader`,
  `fastboot flash userdata <64 MiB zeros>` ("Sending 'userdata' (65536 KB) OKAY / Writing 'userdata' OKAY"),
  `fastboot reboot`. The 97G "used" figure lives on the inconsistent stale fs; the owner's word stands that nothing on
  the unit matters. /data/data and /data/media listings were permission errors (drwxrwx--x), not empty dirs.
- Expected signature per the 12-12 doc: a fresh system shows NO adbd for five minutes (the old fs carried the developer
  options that made adb answer authorized), PnP enumerates the pad, and the setup wizard comes up (owner walks it when
  convenient). Definitive proof (df /data ~119 GiB on the fresh 128 GiB f2fs, or the sda34 superblock geometry) comes
  with the next adb-able boot or the next maintenance session.
- Next: the system stage (maint-boot -> store-fresh -> shared-format -> boot-a -> esp -> check) needs the tablet in ABL
  fastboot; a fresh Android has no adb, so entering fastboot is one physical button combo (owner, when awake) - everything
  else (images, records, plan) is READY and staged.

- Signature confirmed 2026-12-14 ~05:31 (five minutes after the wipe reboot): `adb devices` empty (no adbd - the fresh
  system carries no developer options; the stale fs had), `fastboot devices` empty, PnP enumerates "Xiaomi Pad 8 Pro" OK.
  That is the 12-12 fresh-system signature: the head-zero killed the stale f2fs and Android rebuilt userdata as a fresh
  filesystem on the 128 GiB partition; the setup wizard is up for the owner. Definitive size proof (df /data ~119 GiB)
  pending the next adb-able boot or the next maintenance session (peek sda34's f2fs superblock geometry).

### pad2 system stage: fully staged and dry-run validated; one physical step left (2026-12-14 ~05:5x)

- The whole system-stage session dry-runs clean (exit 0): `maint-boot map backup store-fresh shared-format boot-a esp check
  maint-exit`. Green checks: store header valid + bound to LBA 37715775 + seed 7e9bd39b (6291456 pages); shared-pad2.img is a
  non-journaled HFSX volume of the partition size (51658752 blocks); ul145-selector-sealed.img is partition-sized, starts with
  ANDROID!, sha a3dd49b0 matches its record; the pair rule passes (selector DarwinBoot bound 13312 MiB >= the ESP's 13310 MiB
  RAM window); GPT = the new tables, sgdisk clean, ESP region matches the backup set.
- Prep done: copied boot-v145-sealed.json + ul145-selector-sealed.img into the per-unit OUT (out/persistent/9bcdfed5/) - the
  session resolves --boot-image and boot-v*.json against OUT, exactly like the ESP record. Fixed a dry-run-only crash in
  store_fresh (maint-session.py): the read-back message sliced a None `got` during a dry run (TypeError); now None-safe, real-run
  behaviour unchanged.
- state['abl'] already matches ABL_EXPECT (unlocked, slot a, slot-successful:a yes, retry-count 6, boot_a 0x6000000). Still, the
  real run must open with a fresh `abl-check` (read-only fastboot getvar) to confirm the LIVE slot state before maint-boot - the
  pad1 12-10 park was a stale/unset slot-success bit, and a dry run cannot see the live value.
- Real-run command (once the tablet is in ABL fastboot), with PIANO_BACKUP_DIR=F:\piano-data\backups:
  (1) `maint-session.py --serial 9bcdfed5 --profile out/profiles/9bcdfed5.json abl-check`
  (2) `maint-session.py --serial 9bcdfed5 --profile out/profiles/9bcdfed5.json --esp esp-pad2-tripleos.img --boot-image
  ul145-selector-sealed.img --store-header out/persistent/9bcdfed5/k273-store-header.bin --shared-image
  private/piano-9bcdfed5/shared-pad2.img maint-boot map backup store-fresh shared-format boot-a esp check maint-exit`
- Blocked only on: the tablet must be in ABL fastboot. The fresh Android has no adb (no developer options on a wiped /data), so
  this is one physical button combo (power off, then hold power+volume-down). Owner action when awake; everything else is READY.
- After the system stage: first macOS boot (attended) -> verify stage -> the acceptance rounds (three cold boots, two
  Android<->macOS round trips, write-then-reboot persistence, normal + hard-reset recovery, single-frame + continuous playback).

### 2026-12-14 owner redirects pad2's layout: Android takes the disk, macOS ~256 GiB at the tail — and a hard no-wipe constraint

- Owner (at work): "macos 256G，剩下全给安卓；安卓放在头部，macos放在尾部" + the constraint: do NOT reset /data — a wipe
  clears the developer options and drops USB debugging (adb), stranding the unattended install. Verified on the unit before
  planning: /data is a fresh 128 GiB f2fs, 14G used, development_settings_enabled=1, adb_enabled=1, adb attached. The plan
  preserves all of it: repartitioning moves GPT boundaries only; it never formats userdata.
- layout_pad2: USERDATA_GIB_MAX 128 -> 1024 (the old "one eighth capped at 128" ceiling refused an owner who wants Android
  to hold the disk; it now bounds only an explicit spec, the default policy is unchanged for <=1TB units). test-pad2-layout
  refusal case 130 -> 1025; test_sku_storage + test-pad2-layout read JSON/headers as utf-8 (the gbk default crashed them on
  this host). Suites green: pad2-layout 24 ok/12 skip, sku_storage 15 ok/1 skip, detect-unit 25 ok/1 skip.
- New table computed + GPT rebuilt from the unit's own stock pins: userdata #34 3632128-190016511 (711.00 GiB), esp #35
  190017536 (2 GiB), macos_data #36 (25.02 GiB, pool 24 seed-locked), linux_rootfs #37 (32 GiB), shared_data #38 (197.48
  GiB), reserved tail 525307 blocks (2 GiB — the builder floor before the backup GPT, the only "rest" not given to Android).
  macOS side 256.49 GiB at the tail. new-primary.bin be9860be..., new-backup.bin e754042e... (1842 whitelisted diff bytes,
  parse-back clean). Profile out/profiles/9bcdfed5.json + private layout-spec synced; stock_gpt pins + userdata_blocks intact.
- THE CATCH (stated to the owner): growing the partition does not grow the filesystem. After the GPT write /data is still the
  128 GiB f2fs inside a 711 GiB partition — Android shows 128G until the f2fs is grown to fill it. That grow (resize.f2fs,
  data-preserving, from the maintenance image where /data is unmounted) is the delicate step and is NOT yet verified on this
  unit (tooling presence + the inlinecrypt/dm-62 layer). It will not be attempted blind.
- Remaining, in order, nothing written to the tablet this session (it still boots its 128G Android, data intact): rebuild the
  pool ESP for the tail LBAs (store 190545727, esp 190017536); device GPT write (the live 128G table is neither stock nor the
  new gpt.json, so the gpt step needs the stock rollback first); verify then run the f2fs grow; system stage (store-fresh,
  shared-format, boot-a, esp) at the new tail; regenerate the write-plan.

### 2026-12-14 pad2 repartitioned to the owner's layout — 711 GiB Android at the head, macOS ~256 GiB at the tail — written and verified; data and USB debugging intact

- Owner layout (2026-12-14): Android at the head takes the rest of the disk, macOS ~256 GiB at the tail, and do NOT wipe /data
  (a wipe drops the developer options and with them USB debugging/adb). GPT written through the maintenance session and verified:
  the live 128 GiB table was rolled back to stock first (the gpt step refuses a live table that is neither stock nor the new one),
  then the new tables were written — backup copy first (gpt-tail.bin e754042e... at LBA 257780731, read back ok), then primary
  (gpt-head.bin be9860be... at LBA 0, read back ok); sgdisk -v "No problems found" with a 2.0 GiB free tail; kernel remapped.
- New extents confirmed by the kernel: userdata sda34 3632128+186384384 (711.0 GiB), esp sda35 190017536+524288, macos_data
  sda36 190541824+6557696, linux_rootfs sda37 197099520+8388608, shared_data sda38 205488128+51767296; all disjoint.
- maint-exit -> ABL fastboot -> `fastboot reboot` -> Android boots clean (sys.boot_completed=1, OS4.0.5.0.XPYCNXM, slot _a).
  /data is the untouched 128 GiB f2fs (dm-62, 14G used / 114G free — identical to before the write); adb_enabled=1 and
  development_settings_enabled=1 both still 1 and adb is attached. Nothing was erased — the owner's data and USB debugging survived.
- NOT done: /data still reports 128 GiB because the partition's f2fs has not been grown into the new 711 GiB extent yet. That grow
  (resize.f2fs, lossless — it rewrites only filesystem metadata, never the owner's data blocks) is the next step and needs the
  maintenance image again (/data unmounted). It is deliberately not rushed unattended: verify the tooling and fs health first.
- Still ahead after the grow: rebuild the pool ESP for the tail LBAs (store 190545727, esp 190017536), the system stage
  (store-fresh, shared-format, boot-a selector, esp), regenerate the write-plan, then the acceptance rounds.

### 2026-12-14 pad2 /data grow investigated — BLOCKED by encryption + no root + no maint f2fs tools; decision surfaced to the owner

- Device returned to Android and re-verified after the maintenance trip: sys.boot_completed=1, /data = the untouched 128 GiB f2fs
  (dm-62, 14G used / 114G free), adb_enabled=1, development_settings_enabled=1, adb attached. Partition layout is the new one
  (userdata sda34 = 711 GiB, confirmed in /proc/partitions: 745537536 KiB); nothing was written to /data.
- The grow (128 GiB f2fs -> fill the 711 GiB partition, lossless) is blocked on every available path:
  * maintenance RAM image: NO f2fs tools at all (resize.f2fs / dump.f2fs / f2fs_io / mkfs.f2fs all absent), and the /data
    filesystem is hardware-inline-encrypted — sda34's first kilobytes read as ciphertext from maintenance (no f2fs superblock
    magic at 0x400), so even a tool could not read it there. dmsetup shows no mapper devices in maintenance (the dm-62/inlinecrypt
    stack is an Android-runtime artifact).
  * Android: online grow (F2FS_IOC_RESIZE_FS) needs root; the unit is stock (adb shell = shell user), and rooting would touch the
    boot images the owner requires stay OTA-clean ("方案不要影响后续AB槽升级安卓系统").
  * wipe + reformat at 711 GiB would destroy the 14G and drop USB debugging (adb) — the exact thing the owner forbade.
- So Android's usable /data stays 128 GiB (the partition is 711 GiB; ~583 GiB sits unused inside it) unless the owner relaxes a
  constraint. Decision surfaced: (A) accept /data=128 GiB, (B) allow rooting to resize (cost: A/B OTA), (C) allow a one-time wipe
  (cost: 14G + USB debugging), (D) other. Awaiting the owner.
- macOS side (next, independent of the /data decision): the pool ESP must be rebuilt for the tail LBAs (esp 190017536, store
  190545727 — the built esp-pad2-tripleos.img still pins the old middle-of-disk 37187584/37715775), then the system stage
  (store-fresh, shared-format, boot-a selector, esp), then the attended first macOS boot.
