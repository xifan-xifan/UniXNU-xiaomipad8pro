# 2026-11-28 ESP 打包口搬到 mac-lan：逐文件哈希与其余 27 个记录段全等，同机二次构建逐字节相同

判据是内容不是整镜像哈希。WSL `UbuntuPiano` 不再是 ESP 构建的必经环节：它现在只有一份 mtools
（`/usr/bin/mformat` = 4.0.43），Mac 用的是 Homebrew 的 4.0.50，和 CI `.github/workflows/checks.yml`
里 `brew install mtools` 装的是同一个包。

## 构建

Mac：macOS 27.2.1，`/opt/homebrew/bin/mformat` = GNU mtools 4.0.50，`python3` = `/opt/homebrew/bin/python3`
3.15.2，仓库副本 `~/Codex/piano-esp`（HEAD `a54e249a`）。`ssh` 的非登录 shell 原来只有
`PATH=/usr/bin:/bin:/usr/sbin:/sbin`，看不见 Homebrew，所以新建 `~/.zshenv` 一行
`export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"`（zsh 连非交互 shell 都读 `.zshenv`，
`ssh mac-lan 'mformat --version'` 从此直接可用）。另外 11-24 自编的那份 4.0.50 还在
`~/Codex/mtools/install`，没进 PATH。

```sh
cd ~/Codex/piano-esp
PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json \
python3 tooling/k273/build-k273-esp.py --base out/persistent/esp-7ccdd855-k273-ul11.json \
  --entry macos --root-part linux_rootfs --arg piano-rtc=1 --arg piano-rtc-offset=1776516618 \
  --name esp-mac-trial --out out/persistent
```

产物 `out/persistent/esp-mac-trial.img` 1,073,741,824 B
`42eae0f9893f50ad5839e6cedc4fb58930cc617549240b05e69743acfb74e5e5`，5.4 秒构完。命令与 ul14 那条只差
`--name`/`--out`，其余参数按 ul14 记录的 `arg_edits` 反推（`piano-rtc=1`、`piano-rtc-offset=1776516618`、
`native-ufs-root-part=linux_rootfs`、`data-store-part=linux_data`，后两条是 `--root-part` 带出来的）。

## 等价性：比内容，不比镜像

| 比什么 | 结果 |
| --- | --- |
| `files[]`（七个 payload 文件的逐文件 SHA-256） | **完全相同**：kernel.macho `d4892e26…`、`.adt` `59b17b35…`、`.trustcache` `12c24bc4…`、`scratch-data.img` `a1d64f60…`、`fs19xx.fsm` `ab060b84…`、`vpu35_4v.mbn` `95c5882f…`、`unixnu.toml` `61e01396…` |
| 其余记录段 | **逐个相等**（27 段）：`cmdlines`、`line_bytes` 694、`boot_args_split`、`base_split_rebuilt`、`diag`、`fat`、`seed`、`store`、`data_store`、`arg_edits`、`overrides`、`dropped`、`linux_rootfs`、`default`、`timeout`、`boot_guard`、`charging`、`fast_boot`、`kc_natives`、`kc_has_boot_guard`、`kc_has_rtc_calendar`、`firmware`、`profile`、`unixnu_toml`、`base_esp`、`partition`、`bytes` |
| 整镜像 SHA-256 | 不同：Mac `42eae0f9…` 对 WSL `252d2569…` |
| 镜像逐字节差异 | 11,314 段、217,902,348 B，只落在三处：两条 FAT 表（`0x20000`-`0x120000` 与副本 `0x120000`-`0x220000`）、引导扇区和 6 号备份扇区 OEM 名的末两字节（`0x9`、`0x6009`）、数据区（簇分配顺序不同） |
| 同机重跑 | `esp-mac-trial2.img` 与 `esp-mac-trial.img` **逐字节相同**（同为 `42eae0f9…`） |

布局不同有两个来源，都不碰内容：mtools 版本（构 ul14 的那台 WSL 现在只有 4.0.43，11-19 为持久化测试自编的
4.0.50 已经不在那个前缀里，`find /root /opt /usr/local` 零命中），以及 `mcopy -s` 遍历暂存目录的 readdir
顺序（WSL 从 `/mnt/e` 的 drvfs 读，Mac 从 APFS 读）。构建脚本本身会用独立 FAT reader 和 mtools 各读回一遍，
要求每个 27.3 文件与启动行逐字节等于基座，这一关在 Mac 上同样过了。所以**跨机验收只能比 `files[]` 和记录段，
镜像哈希只在同一台机器内比较**。

## 传到 Mac 的东西（每一步都留哈希）

| 物 | 校验 |
| --- | --- |
| 仓库 `main` @ `a54e249a` | `git bundle` 29,473,573 B，两端 SHA-256 `3f81a2203de215069568a0b04ef6c980386dde1d95829d7b2b777be744781d30` 相同；Mac 上 `git cat-file commit HEAD` 的 tree `0cdcfe018dded603274dbafeb483565fb67978fc` 与 Windows 一致，`git status --porcelain` 空 |
| `esp-7ccdd855-k273-ul11.img`（基座） | 两端 `44de650a17c6de8e8e784a0db005dc25db72662183239cfb86986b3105147b38` |
| `esp-7ccdd855-k273-ul14.img`（只为做字节差异比对才传） | 两端 `252d25696db55071b07a4787a48874d36fc0df76ca639171ed03612e09d51f4d` |
| `ul11.json`、`ul14.json`、`piano-7ccdd855-shim.json` | scp 过去，字节数与 Windows 一致（11,878 / 11,938 / 3,366） |

传输方向也顺手验了：`scp <windows 文件> mac-lan:<目录>` 可用，1 GiB 约 45 秒（约 23 MB/s）。以前"scp 静默失败"
那条只对往平板发有效，不适用于这台 Mac。

## 顺手挖出来的一件事：这台 Windows 的仓库是浅的 partial clone

`git bundle create … main` 会说 "records a complete history"、`bundle verify` 也过，但拿它 clone 会报
`Could not read 945886b5…` 加 `Failed to traverse parents of commit 480c661a…`：`.git/shallow` 钉着三条浅边界
（`480c661a1ffeaf5b0a8e3ca25ff7a62d02aea9b4`、`974f043d0c71ba2e60331483a41c6c6d35274ee3`、
`c4cc5d6c95a3301f0f27917cfb6ff4e0a032eb3d`），而 `objects/pack` 里成排的 `.promisor` 说明它同时是 partial
clone。**这份历史搬不动**，`git clone <bundle>` 和 `git fetch <bundle>` 都会撞上浅边界。Mac 上能用的顺序是
`git init -b main` → `git bundle unbundle` → `git update-ref refs/heads/main <sha>` → `git checkout-index -a -f`，
再把那三条浅边界抄进副本的 `.git/shallow`，`git fsck --connectivity-only` 就干净（2516 提交、tree 一致）。

## 现在 Mac 上能跑什么、什么只能留在 Windows

`dtc`、`fdtput`、`fdtget`、`ipsw`、`zstd`、`ffmpeg`、`gsed`、`llvm`/`clang`、`lld`、`cmake`、`ninja`、`bison`、
`mtools` 都在 `/opt/homebrew/bin`（`brew list --formula` 34 个），`lipo`、`xcrun`、`diskutil`、`hdiutil`、
`afconvert`、`ioreg` 系统自带，`python3` 3.15.2、`git` 2.54（Apple Git-157）。缺的只有 `fastboot`，而 fastboot
本来就该留在插数据线的那台机器上。Mac 根卷还剩 39 GiB，两块 1 GiB ESP 加进来不紧张。

`out/`、`logs/` 不入库，权威副本仍在 Windows；Mac 上是工作副本。WSL 现在没有独占能力了，可以关。但**Mac 出的
ESP 还没上过板**：这一次只打包、没刷，真正认定这台 Mac 能出装机集，要等下一版 ESP 从 Mac 构出来、刷进去、起桌面。