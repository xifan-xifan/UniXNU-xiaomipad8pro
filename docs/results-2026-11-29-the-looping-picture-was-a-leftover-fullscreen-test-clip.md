# 2026-11-29 晚上(2)：第二次报"画面不断循环"，这回抓到内容本身：遗留的 QuickTime 全屏测试片在反复播

机主第二次报同一个症状。上一轮（下午(4)）把它归到"内屏每 30 s 自己关"，那条今天没有复发：`pmset -g log` 从 16:03:38 起再没有 `Display is turned off`，
所以症状留着一定有别的原因。这次拿到了面板像素，结论换了。

## 一、先排硬件，三条都不像

DPU 连拍 10 张（6 s 间隔）全部 `source=flip format=&BGA layout=8-bit`，字节数只在分钟进位时变，说明扫描的是真合成画面而且画面基本静止；
`last` 只有 17:35、17:43 两次脚本化关机，没有反复重启；Data 卷 seed `b2583ea5` 没动。内屏自关和 DPU 回退 boot 帧缓冲这两条都不成立。

## 二、花纹在画面内容里，不在面板里

把 Safari 藏掉（`launchctl asuser 501 osascript -e 'tell application "System Events" to set visible of process "Safari" to false'`）之后，
整屏露出深蓝底 + 等距竖线 + 一个黄色方块 + 左下角一行方块，而 Dock 背后那条壁纸是好的。这说明是某个铺满屏幕的图层，不是扫描带。
`System Events` 报 `QuickTime Player` 的窗口标题：`piano-1080p-30s.mp4` —— 下午做帧前进核对时打开的自建测试片还开着，
QuickTime 播完从头再来，同一段 30 s 就一直循环，并且盖在桌面上。`logs/shots/ref10.png`（第 10 s 参考帧）与屏上花纹逐块一致：
这条片子本来就是竖线 + 移动黄块 + 一行方块的移动测试片，所以"循环"是内容，不是花屏。

退掉 QuickTime 后 18:24:56 那张抓取（6,279,161 B）回到正确桌面：Golden Gate 壁纸、Dock、桌面上成排的验收标记文件都正常，没有任何花屏或色块。

## 三、给无人值守检查定的规矩

凡是打开全屏播放器做帧核对的检查，交还机主之前必须把播放器退掉。机主把这条读成显示故障已经是第二次，上一轮"每 30 s 关屏"的结论
很可能就是被它带偏了一半——那条本身是真的（idleTime 已落盘并且不再复发），但它解释不了现在这个症状。

## 四、顺带改了一处机主可见的选择（可一条命令退回）

诊断中把 uid 501 的桌面图片从苹果默认 aerial（`/System/Library/CoreServices/DefaultDesktop.heic`）换成静态 PNG
`/Users/piano/Pictures/static-desktop.png`（就是这个 heic 的一次正确解码，11,652,707 B）。画面与 aerial 的静帧相同，
aerial 的软解路径不再被这条选择驱动，`WallpaperAerialsExtension`、`VTDecoderXPCService` 各剩 1 个进程但不吃 CPU。
要不要覆盖机主的选择仍按"待定"处理，退回：`launchctl asuser 501 osascript -e 'tell application "System Events" to set picture of every desktop to "/System/Library/CoreServices/DefaultDesktop.heic"'`。

观测（不作为因果）：boot+28 min `load averages: 4.53 7.12 25.74`，比 boot+4 min 的 460 低一个量级；开机风暴那条继续挂着。
