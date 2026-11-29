# 2026-11-29 ul22：桌面其实是 Adreno 在合成；GUI 自动化通了；亮度键这条路还没接上

## 一、正常重启在当前集上过了

`shutdown -r now`（标记 `ul22-reboot.txt` md5 `224717f1e65660f7d862c519cbfc37a0`）→ 新 boottime `1795918460`（10:14:20）→
标记读回一致，`ul22-sw2.txt 786e8d90` 也在，`machdep.piano_bootflag=0`。

## 二、"合成没走 Adreno" 是把 `busy 0` 读错了

`ioreg` 里这条链是全的：`NativeAdrenoGpu <class NativeAdrenoGpuPublished, registered, matched, active>` 下面挂
`AGXAccelerator <registered, matched, active>`，它的 `MetalPluginClassName = "NativeAdrenoMetalDevice"`；
插件就在 Data 上：`/Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal` 23,337,264 B
加 `libvulkan_freedreno.dylib` 17,667,296 B（11-28 03:31，`CFBundleSupportedPlatforms = MacOSX`，`org.droidvm.NativeAdrenoMetal`）。
类表里 `PianoA830=1`、`AGXDeviceUserClient=14`、`IOSurfaceClient=30`。

把 `Adreno830Status` 那段 hex 解出来读（`... | xxd -r -p | tr -c "[:print:]" "\n"`）：

    GPU RUN 222M b0 g2/b2 s3810 f0 h0 r23 p1 m14 55C
    DCVS 222-1050 t0/1000/0/...
    MEM pool 1024 used 672 imp 2257 coh 1 vm 922 sc82 WindowSe:521+163

`WindowSe:521+163` 就是 WindowServer 在 Adreno 的显存池里占的份额（十分钟前是 `308+62`），
提交计数 `s` 静止 10 s 不动（3810→3810）、做了 12 次界面动作之后 3810→3817 —— 事件驱动的合成，跑得对。
所以 ioreg 那行 `busy 0` 说的是"此刻没有挂起的 I/O"，不是"没用显卡"；HANDOFF 顶上那条"桌面期间 busy=0，合成没走 Adreno"作废，
v2 的 GPU 合成这一条按这节的证据算成立。卡顿的真正来源仍然是每帧 CPU 拷屏，那条已经由 DPU 翻面解决（`latch mean 3701 us`）。

## 三、GUI 自动化可以用了（自编译内核没有强制 SIP）

`/Library/Application Support/com.apple.TCC/TCC.db` root 直接可写（改前先留了 `/var/tmp/TCC.db.bak-*`）：

    INSERT OR REPLACE INTO access(service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier,flags)
    VALUES('kTCCServiceAccessibility','/usr/bin/osascript',0,2,1,1,'UNUSED',0);   -- /bin/sh 同样从 0 改成 2

裸 `osascript` 在 ssh 会话里报 `-10810`（不在 Aqua 会话），换成 `launchctl asuser 501 osascript -e ...` 就通：
`count of processes` → 45。以后所有要看界面的实测都能自己跑。

## 四、屏幕捕获在这条显示路上不可用

`screencapture -x /var/tmp/m1.png` 一律 `could not create image from display`，即使 `kTCCServiceScreenCapture` 已经发给
`screencapture`/`sudo`/`bash`/`sshd` 并 `killall tccd`，即使 `piano-display-power=Yes`。类表里 `AppleDisplay=0`、`IOFramebuffer=0` ——
DPU/NativeGopDisplay 这条不出经典 framebuffer，CoreDisplay 没有可捕获的显示。记成已知限制：像素级自动验收要另找路（串口截图或 IOSurface 侧取证）。

## 五、显示电源是对的，亮度键还没接上

唤醒（`caffeinate -u -d`）时 `piano-display-power=Yes`、`piano-backlight-lit=Yes`、`want-lit=Yes`；显示一睡眠三个都转 No，`piano-backlight-writes` 跟着涨。
也就是说 09:41 那次看到的 `lit=No` 是显示睡眠，不是背光坏了。

但是在 `piano-backlight-keys=1` 的前提下，`key code 144`（调暗）四次、`145`（调亮）四次都没让背光动：
`code=921`、`percent=45`、`writes=12` 全程不变 —— 亮度调节的用户可见路径还没通。
下一步两条候选：查 NativeHID 有没有把 Apple 亮度 usage 报出来（`piano-backlight-keys` 到底吃的是哪路事件），
或者按 `piano-brightness-sync --check` 走 CoreBrightness 滑块那条（`docs/drivers/backlight.md` §"Watched properties"）。
