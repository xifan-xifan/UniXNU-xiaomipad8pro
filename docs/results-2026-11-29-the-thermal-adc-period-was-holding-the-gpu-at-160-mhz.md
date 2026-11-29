# 2026-11-29 下午(5)：把 GPU 钉在 160 MHz 的是 ADC 轮询周期；装机集换成 ul28-gpu，画面逐帧核对上了

装机集这轮换成 ESP `out/persistent/ul28-gpu.img`（`ca663eb6…`）+ `boot_a` 不变（`df6d5a18…`）。HyperOS `OS3.0.309.0.WPYCNXM` 原样保留。
唯一的一处参数改动：`piano-thermal-adc-s` 30 改回 5。

## 一、机主说"太卡"，串口里 GPU 是钉死的

`R3b LV at-us=433768530 lvl=1 mhz=160 cap=1 cause=hard`、`R3a RES … ceiling=1`、`R3b THERM … healthy=0`，同一行还带
`R3a TEMP … period=30000 … age-ms=11619,11618`。11-28 那轮（本文件第 642 行的记录）查过同一组现象：`board` 读数不新鲜就走
hard 分支，把 GPU 钉在最低一级。当时是 `PianoThermalAdc.cpp:447` 把 ADC 周期默认成上报周期 30 s；ul25-quiet 为了压串口主动写了
`piano-thermal-adc-s=30`，于是同一个坑换了个触发方式回来。`skin=395`（39.5 摄氏度）本来就够不着热墙，`cause=hard` 是数据新鲜度判的，不是温度判的。

改回 5 s 之后（`machdep.piano_gpu_state`，boot+5.8 min）：

    machdep.piano_gpu_state: at_us=347628524 lvl=2 mhz=222 cap=13 cap_mhz=1050 why=demand bind=skinband want=2 table=docked band=1 step=14 ext=0 skin_dC=392 skin_ok

`ceiling` 从 1 回到 13，`cap_mhz=1050`，限档的原因回到 `skinband`。开机 6 min `ps -Aco pid,pcpu,comm -r` 第一名是 `sshd-session` 5.5 %，
`WindowServer` 0.3 %。（`uptime` 的 1 分钟负载 105 是开机风暴的尾巴，`ps -r` 里没有对应的 CPU 占用，这条留给风暴那条案。）

## 二、这轮只写 ESP，写前写后都有凭据

`tooling/native/esp-write-round.ps1 -ESP ul28-gpu.img -Expect ca663eb6… -Tag ul28`：本地校验、macOS 里写 pre marker、COM5 发
`reset fastboot` 进 ABL、`maint-session` 只写 ESP、回读、首启抓串口与抓取口，全程无按键。备份集
`retained/backups/persistent-boot-20261129-165322-mwbul1_x`（LUN0 GPT 两份、`boot_a`/`boot_b`/`vendor_boot_a`/`init_boot_a` 整分区、
ESP 那 1 GiB、旧 store header）。pre marker `b925488c65fa312b74f9335b605f45fe` 跨这次启动逐字节读回，桌面 56 个标记都在，
Data 仍是 seed `b2583ea5…`、store 绑在 `linux_data` LBA 117735999 的窗口里（出图时 `--expect-store-lba 117735999` 校验过）。
首启 `17:00:05`，`17:05:10` 抓取口出图 `source=flip format=&BGA layout=8-bit`，2 812 502 B。

## 三、画面本身对不对：逐帧对过参考帧

`gop-shot` 桌面抓取逐张不同（访达窗口、Safari `example.com`、菜单栏时钟跟着真实时间走），没有冻结。
QuickTime 播 `/private/var/tmp/piano-1080p-30s.mp4`（`ffprobe`：H.264 High 1920x1080 yuv420p，不是 HEVC），四张抓取 md5 全不同；
把这部片子第 10 s 的参考帧单独取出来对，竖线间距、黄块形状、左下一排小方块的亮灭位置都对得上——播的是真内容，不是花屏也不是同一小段在循环。

## 四、面板 30 s 自关那条：落了盘，跨重启还在

`/Library/Preferences/com.apple.screensaver.plist`（16:06 写，`idleTime = 0`）在 17:00 这次启动之后仍然读得到，
`pmset -g log` 里 `Display is turned off` 最后一条停在 15:58:41，16:03:38 点亮之后再没有一条。
`piano-login-idle`（`1d2c64fc`）这条 LaunchDaemon 还没装到板上——装机集要带 `--layer` 才装得进去，这轮没做，所以现在是"文件在、
开机不会再被改回去"，但不是"由单元保证"。留作下一步。

## 五、这轮踩到的三条环境事实

`sysctl -a` 在这台机上要打 16 k 行以上、几分钟不返回，脚本里必须 `sysctl <名字>` 点名；root 的 PATH 不含 `/usr/local/bin`，
`gop-shot` 要用全路径；dev key（`retained/backups/usb-dev-key/dev2`）只授权了 `root@`，`piano@` 用它会 `Permission denied`。
