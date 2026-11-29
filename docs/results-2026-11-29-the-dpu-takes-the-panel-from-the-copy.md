# 2026-11-29 早：DPU 从 CPU 拷贝手里接过了面板（ul20-flip 已装机）

装机集：`boot_a` selector `624535ff...`（不变）+ ESP `esp-7ccdd855-k273-ul20-flip.img`
`4388d97af35e879e7458361396d2523ba59cc4d35f3266a0dbd7e0d75521e4f3`。
和上一块 ul19 只差三个启动参数：`piano-dpu=2 piano-dpu-flip=4 native-gop-display-flip-lossless=1`，
其余（27.3 载荷、装载行 694 B、Data store `linux_data` LBA 117735999 bound、seed `b2583ea5`）逐字节照搬 `esp-mac-trial`。

## 一、先把"能不能复现"钉死，再谈改动

mac-lan 的 `~/Codex/piano-esp` 落后本机 13 个提交，而且它那份 `build-k273-esp.py` 上挂着 `--switcher` 的**未提交草稿**
（HEAD 里已经提交了同样的东西）。用 `git bundle` 把 `a885f7ec..8a7ae9a8` 送过去、草稿先存成
`/tmp/switcher-local.patch` 再丢弃，Mac 现在停在 `8a7ae9a8`，工作树干净。

在动手之前先用同一条命令把**板子上那块** ul19 重打一遍：

```
PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json \
python3 tooling/k273/build-k273-esp.py --base out/persistent/esp-mac-trial.json --entry macos \
  --name ul19-repro2 --switcher --root-part linux_rootfs --arg piano-bootflag-write=1 \
  --expect-store-lba 117735999 --expect-store-part linux_data --expect-seed b2583ea5
-> ul19-repro2.img 5cde1759b34bbbfe117d0a455b15df6ba6a3cd7b9719bef917c1dfd13940b6d9   == 装机那块
```

逐字节相同，所以这条命令是装机 ESP 的确切配方；ul20-flip 就是它多加三个 `--arg`。
（`--root-part linux_rootfs` 不是可选项：不给它，构建器会按上游那台机器的几何判定"entry 用了 linux_rootfs"而拒绝。）

## 二、账本差了一次装机

`out/persistent/installed.json` 还写着 `esp-mac-trial.img 42eae0f9...`（11-28 20:52 由 maint-session 写的），
但板子上那次夜间 ul19 是**手工** 96 MiB 分块 + dd 写进去的，没经过会话，于是账本落后一次装机。
先备份成 `installed.json.bak-esp-mac-trial`，再把 ul19 的记录补进账本；这次写 ul20-flip 由 maint-session 自己把账本更新成新图。
补账本之前 `map` 的预检会拿账本当"板上现在应该是什么"，落后就会写不下去。

## 三、写这一次全程没有按键

macOS `sysctl -w machdep.piano_bootflag=1` → Android（`OS3.0.309.0.WPYCNXM`，`_a`）→ `adb reboot bootloader` → ABL。
写前 `getvar all`：`current-slot:a`、`slot-successful:a:yes`、`slot-retry-count:a:2`。

```
maint-session.py --new-backup maint-boot map backup esp-final check maint-exit
  --esp esp-7ccdd855-k273-ul20-flip.img --esp-final esp-7ccdd855-k273-ul20-flip.img
  --selector-r1 624535ff... 5cde1759...
```

备份集 `retained/backups/persistent-boot-20261129-074524-4uhsrxh8/`：LUN 0 主 GPT、`boot_a`（读回
`624535ff...`，证实板上就是 selector 那颗）、`boot_b ec345e82`、`vendor_boot_a 7f766f1d`、`init_boot_a 56197797`，
每张都"tablet 读回 = NAS 读回不带缓存"两道校验；`map` 认这一对是本机自己的 slot-A 伙伴对。
写完 `getvar all` 回到 ABL：`slot-retry-count:a` 仍是 2、`slot-successful:a` 仍是 yes、当前槽仍是 a —— dd 不动 A/B 元数据，和写计划要求一致。

**第一次跑停在 `tablet.sh` 的 404**：04:20 有个残留的 `python -m http.server 8000 --bind 192.168.88.10`
（昨夜手工推 ESP 分块留下的）占着 8000，而 Windows 的 `SO_REUSEADDR` 让会话第二次 bind 也"成功"，
于是请求全落到那个空服务器上。杀掉 PID 13508 重跑就过。凡是维护会话报 `wget: 404 File not found`，
先看 `Get-NetTCPConnection -LocalPort 8000` 是谁在听。

## 四、DPU 接到了面板，拒绝计数全零

07:52:16 起来，macOS 27.3，WindowServer pid 176。判据不是日志颜色，是只在 `piano-dpu-flip=4` 才存在的运行期开关：

```
machdep.piano_dpu_clean_threads      = 1        # 只有 flip=4 才注册这个 OID
machdep.native_gop_flip_lossless     = 1        # NativeGopDisplay 进入 flip 模式
PianoDpu: flips: 893 in the last 61 s (920 in all: latch mean 3701 us max 8341 us;
          1 shown again; 3 maps mean 1323 us; 921 cleans mean 2400 us, 0 without;
          1 back to the boot framebuffer);
          refused: format 0 planes 0 size 0 stride 0 align 0 memory 0 slots 0
PianoDpu: clean: shown 921 maps 3 evictions 0 passes 921 init 0 skip 0 failed 0 alias-failed 0 without 0
```

对照 ul19 那发（CPU 拷贝）：`59 copies mean 41609 us max 47552 us`、`swaps completed mean 63585 us max 72489 us`。
一帧的显示路径从"每次交换 ~64 ms、每帧最多 7 次 27 MiB 拷贝"变成"一次 latch 平均 3.7 ms、零次拷贝"，
七种拒绝原因全零说明 `&BGA` 平面的格式、平面数、尺寸、行字节、对齐、内存和槽位都过。
`clean` 是 DC CVAC 把 CPU 写脏的像素交给 DPU，921 次全过、0 失败，说明零拷贝扫描看到的是真像素。

**还没做的那半**：画面到底对不对、手感到底顺不顺，要机主看一眼（flip 模式换了面板的数据来源，
`gop-shot` 这个 OID 这一版没有）；连续播放的实测仍然欠着（idle 时没有新帧，PianoDpu 就不报行，
所以需要一个自己动的画面再取一次同样的报告）。

## 五、开机风暴还是那个数量级

boot+3 min `load1 = 502.72`，boot+11 min `load1 = 1.13`（load15 还挂着 52）。boot+6 min 那一眼的前几名：
`ReportMemoryException 25.3 %`、`fairplaydeviceidentityd 19.2 %`、`promotedcontentd 9.7 %`、
`siriinferenced 5.2 %`、`dasd 4.6 %`。`ReportMemoryException` 和 `fairplaydeviceidentityd` 都不在 class A 的九个 label 里，
`idle-quiet` 那一组（`8a79a9a8`）已经在仓库里但还没装到板上——下一条就是它。

## 六、Data 连着活了"ESP 重写 + 重启"

`/Users/piano/Desktop/round3-macos.txt`（07:00 写，`20261128-230051`）在这发里 `md5 -q` 仍是
`578aeb1f5cf2d53c42787bdf8137e678`，和写入时一致 —— ESP 整块重写没碰 Data。
