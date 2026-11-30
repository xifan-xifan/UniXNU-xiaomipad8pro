# 2026-11-30 22:3x 全屏视频"卡在几个画面之间闪"：面板无辜，是 GPU 内存拿不到

机主报：Safari 打开 B 站、全屏放视频就卡死，一直闪烁几个画面。当场（板子就停在闪烁状态）量的结果如下。

## 1. 看到的是真的在循环，不是错觉

`/usr/local/bin/gop-shot` 每秒一张、连抓 8 张，只有 **3 张不同**，而且按 A(0,1,7) B(2,3,5) C(4,6) 回头：

```
0 3131fc68ab3024e1a584502a59a05701 7861669
1 3131fc68ab3024e1a584502a59a05701 7861669
2 48b3669e4231a62c1f1d103c837a3b0d 7860656
3 48b3669e4231a62c1f1d103c837a3b0d 7860656
4 29e25bce6bd6cd8d64d05a7ac180a9a7 7860803
5 48b3669e4231a62c1f1d103c837a3b0d 7860656
6 29e25bce6bd6cd8d64d05a7ac180a9a7 7860803
7 3131fc68ab3024e1a584502a59a05701 7861669
```

所以"几个画面来回闪"是客观事实，不是主观描述。

## 2. 面板和合成时序没问题

`tooling/native/display-watch.ps1 -Tag bili2` 每 2 s 采一次，全程：

- INTF 帧计数 `hz=119.89~120.16`（板载时钟），面板一直在按 120 Hz 扫描；
- `failed=0`，DPU clean-skip 每 2 s 正常 +44~72，没有 underrun；
- 交换面在 4/5/6 之间正常轮转（`surf` cycling）——它转的正好是那三帧的三块缓冲。

故障在上游：喂给合成的内容本身就是这三块。

## 3. 上游为什么只剩三块：GPU 内存拿不到，而且是在风暴式重试

`sysctl machdep.piano_gpu_paged`：

```
alloc mapped kib=3530640 fails=506471 fail-kib=8302668772 n=502 ...
pool p0b ... pool=1022/1024M owned-unmapped=0M owned-mapped=566M imports=96M
```

- 成功 502 次，失败 **506,471** 次；两次采样相隔 10 s，fails 从 498,507 涨到 502,988，
  也就是**每秒约 450 次分配失败**，10 s 内被申请又被拒的字节数合计约 70 GB（`fail-kib` 差值）。开机 26 分钟累计 `fail-kib` 已到 8.3 TB。
- BO 池 1024 MiB 已用 1022 MiB，池子实质是满的；`0xe00002bd` 就是 NoMemory，
  本仓库早就把这条路记在案：`docs/drivers/gpu-userspace.md:786`「gpu BoAlloc refused … then no pages from XNU (0xe00002bd NoMemory)」，
  `docs/drivers/gpu.md:110`「the 2048 MiB is never granted … S3 starts at 1024」。
- `machdep.piano_gpu_refusals` 里 WindowServer（pid 160）自己就在 `stage=mapped-descriptor-create` 上吃 NoMemory，
  `mapped=1695928320`（1.6 GiB）、`window-bytes=3758096384`（3.5 GiB）、`largest-vm-hole=1677881344`；
  `residency` 显示 WindowServer `resident=1509425152`（1.4 GiB）、`peak-resident=2009227264`。
- 旁敲边鼓的还有 `pid=1109`（Siri AI）129,023 次 16 MiB/256 MiB 的拒绝；`killall "Siri AI"` 之后风暴照旧（fails 502,988 → 506,471），
  所以 Siri 不是主犯，只是同一个满池子的又一个受害者。

## 4. WindowServer 的空载代价也被同一件事抬高

`sample WindowServer 3`：116 个样本全在主线程 `update_display_callback → CGXUpdateDisplay → UpdateDisplays →
SLCADisplay::render_update → CompositorMetal::CompositeLayersToDestination → MetalCompositeLayer →
CARenderOGLRenderDisplayWithOptions → CA::OGL::render → render_layers`（递归），同一条路上 9 个样本在
`NativeAdrenoMetal metal2vulkan_runtime::texture::Device::new_texture → recycled_image → allocate_memory` →
`libvulkan_freedreno tu_AllocateMemory → tu_bo_init_new_explicit_iova → dw_call`（每帧新建纹理、每次一个进内核的 ioctl）。
空载 `ps` 报 WindowServer 75~100%（`top -l 3` 实测 89.7%）。这条本身要单独修，但它和上面的满池子是同一处代码的两面。

另外桌面被我们自己写的验收标记堆到 33 个图标层，这是白送的常态开销：标记以后放 `~/Movies/piano-markers`，
本轮已把 33 个文件原样移到那里又原样移回（`md5` 逐个不变），工具路径改动单独提交。

## 5. 结论与下一步

- 现象不是显示故障：面板 120 Hz、无 underrun、交换面正常轮转。是**内容侧拿不到新的 GPU 缓冲**，只能在旧三块里打转。
- 先决条件是止血这条重试风暴：让 `mapped-descriptor-create` 失败时退避而不是每秒重试 450 次，
  并把 BO 池与 WindowServer 的 mapped 账本对上（池 1 GiB 满、WindowServer 单侧 1.6 GiB mapped / 3.5 GiB 窗口）。
- 机主当下可以退出全屏或退掉 Safari，画面就回到桌面；这是内存压力，不是刷坏。
- 这台板子的温控也在削顶：`mhz=222 / cap_mhz=734`、`band=5`（白天是 1050 上限），晚间余量更小。
