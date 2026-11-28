# 2026-11-28 把散在两块盘上的材料收进仓库的 retained 目录，其余删掉

之前钢琴相关的东西摊在 `E:` 根、`D:\download`、`F:` 三个地方，名字还互相打架（`piano-backup` 和空的 `piano-backups`，
刷机脚本的 `PIANO_BACKUP_DIR` 就曾经指错过）。这一轮把**还在用的**全部搬进仓库里的 `retained\`，**确认没用的**删掉。
`retained\` 已写进 `.gitignore`，里面的内容不进 git，靠 `outputs\manifests\native-macos-27.3.json` 的哈希 pin 自证。

## 1. 搬进来的（`E:\project\UniXNU-xiaomipad8pro\retained\`）

| 新位置 | 原来在哪 | 为什么留 |
| --- | --- | --- |
| `apple-26C5035r\` 32.06 GB | `D:\download\piano-macos-273-inputs` | 27.3 / 26C5035r 的 Apple 输入。搬完在新位置**逐个重算 SHA-256，manifest 里 pin 的 7 个全 OK**：解密 SystemOS `141-22233-021.dmg` 14,493,417,472 B `40d8282e…`、解密 root `141-22145-021.dmg` 2,917,138,432 B `14330ed9…`、两个 `.aea`、`kernelcache.release.mac17j` `66bbe2fa…`、`DeviceTree.k114cap.im4p` `7810505c…`、SystemOS trustcache `6bc49e0d…` |
| `android-a-slot-captures-20261119\` 0.20 GB | `E:\piano-verified-readonly-20261119-073450` | 回 HyperOS 用的原厂 `boot_a`/`init_boot_a`/`vendor_boot_a`，manifest 按长度+SHA pin。`F:` 上有第二份 |
| `gpt-boundaries-20261119\` 13 MB | `E:\piano-gpt-boundaries-20261119-075429` | 六个 LUN 的 GPT 头尾，`tooling/persist/audit-gpt-space.py --captures` 的输入 |
| `android-userdata-3.0.309-20261119\` 3.91 GB | `E:\piano-android-backup-3.0.309-20261119` | 恢复出厂之前 Android 用户数据的那份 tar，`F:` 上有同名第二份 |
| `backups\` 1.29 GB | `E:\piano-backup` | **活动目录**：装机备份集 `persistent-boot-20261128-092655-v3k3hmv5`、回 Android 用的 stock `boot_a` 集 `persistent-boot-20261128-010938-fe5vsrzx`、还有 root SSH 私钥 `usb-dev-key\dev2` |
| `legacy-notes-20261101\` 342 MB | `E:\piano-legacy-notes-20261101` | 旧 DroidVM 工作区抢救出来的 4,642 份文字记录 |
| `transfer\` 30 MB | `E:\piano-transfer` | 和 Mac 传 bundle 的暂存 + 清理脚本 |
| `upstream-snapshots-20261112\` 57.8 MB | `D:\download\piano-evidence-archive\piano-new-sources` | 这个差点被当成垃圾删掉，见第 3 节 |

搬完跟着改了四处会真跑的东西：`outputs\manifests\native-macos-27.3.json` 里三条 `directory` 和 `source_capture`、
`.gitignore` 加 `/retained/`、`artifacts\ARTIFACTS.md` 的回滚集位置、以及 `tooling/native/wifi-round.ps1` 和
`tooling/native/cold-boot-round.ps1` 里的私钥路径。搬完用新路径重新连了一次 root shell，正常。
`tooling/persist/verify-android-rollback.py` 的目录是命令行参数，不用改。
以后跑维护会话要改成 `PIANO_BACKUP_DIR=E:\project\UniXNU-xiaomipad8pro\retained\backups`。

## 2. 删掉的

| 路径 | 大小 | 依据 |
| --- | --- | --- |
| `D:\download\piano-evidence-archive\`（除 `piano-new-sources`） | 17.12 GB | 26 个 11-06～11-12 的诊断 ESP/root 镜像（`piano-esp-root-rowner-r11~r14`、`touch-*` 探针、`a830-s0`、`panel-runtime`）。在 `docs`/`artifacts`/`outputs`/`HANDOFF.md`/`tooling` 全搜过，没有任何被跟踪文件引用 |
| `E:\piano-verified-readonly-20261119-073339\` | 0.09 GB | 里面 `boot_a.img` 是 100,663,**382** B，和 manifest 的 100,663,**296** 对不上，是截错头的失败捕获 |
| `E:\piano-readonly-backup-20261119-073041\` | 约 0 | 四个 `.img` 每个只有 49 字节，纯占位 |
| `E:\piano-backups\` | 0 | 空目录，而且名字和真在用的 `piano-backup` 只差一个 s |
| `D:\download\android_device_xiaomi_piano-unixnu-main-20261112\`、`D:\download\Unixnu-SM8750-Piano-main-20261112\` | 几 MB | 公开上游的两个快照（`d4f160c`、`45c2227`），远端还在 |
| `D:\download\21H461-extract\`、`DwnlData\` | 0 | 空目录 |
| `E:\download\os.img.gz.part.af`、`.ag` | 2.05 GB | DroidVM 时代切分 `os.img.gz` 的两片，不完整；装机 root 现在有 Mac 上验过哈希的那份 |

删目录时被只读属性挡过两次（`.git\objects\pack\*.idx`），改成先 `chmod S_IWRITE` 再删；
`piano-new-sources` 跨盘搬完之后先比对**文件数和总字节**（3,524 个 / 57,756,908 B，两边一致）才删源目录。

## 3. 差点删掉的东西：`piano-new-sources`

`piano-evidence-archive` 这个名字听起来就是跑完就该扔的证据包，但它里面藏着 `piano-new-sources`，五个上游克隆加一堆本地在制品
（3,524 个文件 / 57.8 MB）。其中 `Unixnu-SM8750-Piano`（HEAD `c2d3e13`）带着**没提交的本地工作**：

    M  .github/workflows/image.yml
    ?? inputs/piano-gpu-firmware/gen80000_{aqe.fw,gmu.bin,sqe.fw,zap.mbn}
    ?? overlay/board-kit/PianoGpuBoard.cpp
    ?? overlay/board-kit/PianoGpuInputs.h
    ?? overlay/scripts/build-piano-gpu.py
    ?? overlay/scripts/data/piano-gpu-firmware.json
    ?? inputs/data.dbrdisk  inputs/piano-live.dtb

那四枚 `gen80000_*` 就是 Adreno 830 的 GPU 固件（aqe 25,340 / gmu 88,896 / sqe 111,892 / zap 12,088 字节），
仓库里 `out\firmware` 只有 `fs19xx.fsm`（音频）和 `vpu35_4v.mbn`（视频），**GPU 那几枚别处没有**。
所以现在整目录搬成 `retained\upstream-snapshots-20261112\`，包括 `Unixnu-Pagani_SM8750`（它的分支已经坏了）也一并留着，
57 MB 不值得冒风险。教训写下来：**按目录名判断"没用的"会出事，得进去看有没有未提交的在制品和别处没有的固件**。

## 4. 盘现在的样子

C: 可用 41.2 GiB、D: 228.1 GiB、E: 484.2 GiB、F: 1,176.9 GiB。
`F:` 上另有 `piano-backup`、`piano-verified-readonly-20261119-073450`、`piano-gpt-boundaries-20261119-075429`、
`piano-android-backup-3.0.309-20261119` 四份第二副本，manifest 里的 `F:` 路径没动。
