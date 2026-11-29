# 2026-11-30 凌晨：装机集换了写回缓存之后，两次重启把板子关掉了好几分钟

## 一、观测（全部是 Windows 侧的客观读数，不含推测）

装机集是 `ul34-wb.img`（`38c38b91...`，第一条带 `data-store-write-back=1` 的装机集），`boot_a` 没动。

| 触发 | 时刻 | 板子回来的时刻 | 中间 |
| --- | --- | --- | --- |
| 控制台 `reset`（ul34x 那轮） | 01:55:39 | 约 01:56:02 起，01:59:38 又是一发健康启动 | 抓取在 01:57:01 断流 |
| 控制台 `reset`（cold2） | 02:07:02 | 约 02:14 | 10 分钟里串口端口 `COM5/6/7` 全部不存在、ping 不通、ssh 不通、`fastboot devices` 空 |
| `shutdown -r +1`（cold1） | 02:17:31 | 到 02:27:06 仍未回 | 同上，Windows 侧 `VID_1209` 全套设备 `CM_PROB_PHANTOM` |

同一晚上更早的两次启动是好的：装机后第一次启动 01:45:09、`shutdown -r` 那发 02:05:36（`Data store state 2 (resumed)`，healthy 行到位）。

## 二、能确定的与不能确定的

- 确定：暗板期间主机侧什么都看不见——USB 设备整体从总线上消失（不是端口被占：`Get-PnpDevice` 报 phantom），Wi-Fi 地址不回，ABL 的 fastboot 也不应答；主机端没有任何可操作的复位手段。
- 确定：上一轮（01:55 那次）板子自己回来了，说明启动链里有一层会重试；`out/persistent/ul34-wb.json` 的 macos 入口带 `piano-boot-guard=180`，ESP 记录 `boot_guard = 180`、`timeout = 3`。
- 不确定：卡在哪一层。上一轮抓取到的最后一行是 `PianoPower: adsp: probe (after mem_setup): 8-byte read at 0x9ed80000 (write-combined (Normal non-cacheable)): begin`（`package/PianoPower/PianoAdsp.cpp:749` 的 `probeCarveout`：一次 8 字节 MMIO 读，没有超时可用，读不出去就停在那儿）；这一轮连一行都没抓到，不能归因到同一处。
- 不确定：和 `data-store-write-back=1` 有没有关系。它是这次装机集唯一的新变量，而 M5 的批准条件本来就要求一次"写盘途中硬复位"的耐久测试（`docs/drivers/data-store-m4-m5.md`）。判定办法是单变量 A/B：`ul34` 与 `ul34 去掉 data-store-write-back` 各跑同样的重启序列，看暗板是否只跟着写回那一发出现。

## 三、工具链被这件事暴露出来的三个洞（已修）

1. `cold-boot-round.ps1` 结尾没有 `exit`，无论成败都返回 0，验收腿不可能判失败；现在它先记下写入标记的 md5 和触发前的 epoch，要求读回一致、`kern.boottime` 晚于触发点、并且有 healthy 证据（串口行或 ssh 推断），否则 `exit 1`。
2. 等待窗口原来固定 420 s，撑不住"要重试一轮才回来"的启动；现在是 `-HealthySeconds`（套件传 900）。
3. `capture-com.ps1` 只有字节到达时才写文件，"抓取卡死"和"板子安静"看起来一样；现在每 30 s 写一行 `alive: N port(s) open, M byte(s) since the last beat`。

## 四、下一步（按证据走，不重复刷写）

- 等这发回来之后，先读回 `machdep.piano_data_io` 的 `dirty/forced/flushes` 与 `Data store state`，再决定 A/B。
- 若暗板只在带写回的那发出现，就把 M5 写回退回 opt-in，并把它记成 `docs/drivers/data-store-m4-m5.md` 的一条失败证据；若在两种装机集上都会出现，就转向 `probeCarveout` 与热复位时的 ADSP/PAS 状态（现在 kext 能在 Mac 上重编：`PIANO_K27_TREE=/Users/zhangqi/Codex/upstream-tip/out/k273/k27-tree`，`build-native-piano-touch.sh` 主机测试全绿并产出对象）。
- 机主侧只需要在板子既不回 ABL 也不回 macOS 且超过 15 分钟时，长按电源键 15 s 强制断电再开机；这是硬件动作，主机端做不到等效操作。

## 五、补记（02:35）：这一次板子停在 ABL fastboot，主机的无人值守救援走通了

- 02:17:31 `shutdown -r +1` 之后：02:17:31→02:28 期间主机侧什么都看不到（USB 设备 phantom、Wi-Fi 不通、fastboot 不应答）；02:29:09 `fastboot devices` 出现 `7ccdd855 fastboot`，也就是启动链把它按 `restart reason = bootloader` 复位进了 ABL 并停在那里等主机。
- 抓取窗口 02:32:31 到期后，`cold-boot-round.ps1` 自己的救援分支动了手：`fastboot --set-active=a` 把 `slot-retry-count:a` 从 6 抬回 7、`slot-unbootable:a` 清成 `no`，然后 `fastboot reboot`；02:34:08 板子回到 macOS，02:36 ssh 正常，`machdep.piano_data_io` 照常在报。**没有按任何键。**
- 由此这次能确定的事更窄了：那发失败的启动**在 USB 串口 gadget 起来之前就停了**（整段一行都没抓到），所以嫌疑落在 ABL/BootShim/DarwinBoot/早期内核这一段，而不是 01:56 那发的 `probeCarveout`（那一发是抓到 ADSP 探测之后才断的）。两个不同的停住点，要分开查。
- 单变量 A/B 已就绪并正在跑：`ul34c-nowb.img` `f9dcf04e2b4f446d53340fc2825420f0753335277dec8c54b4e8684d7b36c731`——ul34 逐字节同，只是命令行去掉 `data-store-write-back`（`--drop-arg`，入口行 700 B 与 store `linux_data` LBA 117735999、种子 `b2583ea5` 都不动）。同一套重启序列在两发上各跑一遍，暗板只跟着带写回的那发出现，就把 M5 写回退回 opt-in 并把这里当失败证据记进 `docs/drivers/data-store-m4-m5.md`。
