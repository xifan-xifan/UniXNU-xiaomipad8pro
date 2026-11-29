# 2026-11-29 晚上(3)：ul28-gpu 上两轮硬复位都过，第二轮复位时正在写盘；装机种子的 base 也钉住了

装机集没换：ESP `out/persistent/ul28-gpu.img`（`ca663eb6…`），`boot_a` = `df6d5a18…`，HyperOS `OS3.0.309.0.WPYCNXM` 原样保留，全程无人值守（COM5 控制口触发，不按键）。

## 一、`ul28-hard1`：空载硬复位自己回 macOS

18:29:20 在 COM5 发 `reset`。PON 历史一条链走干净：`reset-trigger=PS_HOLD` → `reset-type=HARD` → `pon-trigger=HARD_RESET` →
`PON-sequence-start` → `warm-count=0` → `PON-success`，一次复位一次上电，没有二次重启。回来后 `piano-boot-guard: exec of launchd at 2 s`
→ `healthy after 180 s, restart reason normal`，`NativeRamBlock: Data store state 2 (resumed), header 0, first LBA 117735999, 6291456 pages, direct 1, seed b2583ea5`。
18:33:59 读回 `MD5 (ul28-hard1.txt) = a083eb62d6bd5e183948d58c8ecaac4f`，与复位前逐字节相同。

## 二、`ul28-hard2`：复位那一刻正在往 Data 卷写

复位前先挂一个写循环（每行 `hot N <epoch>`，每 20 行 `sync`），18:35:51 开始写 `/Users/piano/Desktop/ul28-dirty2.log`，18:36:55 发 `reset`。
复位后：文件 4120 行，`awk` 按行号核对每行的计数 `lines=4120 bad=0`（没有错序、没有半行、没有别的内容混进来），最后一行的时间戳就是复位那一秒。
同一轮 `piano-boot-guard: exec of launchd at 2 s` → `healthy after 180 s, restart reason normal`，Data 仍是 `state 2 (resumed)`、`first LBA 117735999, 6291456 pages`、seed `b2583ea5`。
18:41:35 读回桌面 58 个标记：`ul28-hard2` `13fa0ae1…` 与复位前一致，`ul28-hard1`、`ul28-cold1/2/3`、`ul28-pre`、`ul28-sw1-macos`、`ul28-sw2-macos`、`ul28-sw2-check` 全部原样，0 mismatch。

## 三、控制面在这两轮里的真实表现（风暴的下游）

写标记和读回都成功，但中间夹着几十秒的 `ssh: connect ... timed out`（读回时 `load averages: 280.08 208.93 94.87`，前一次 391.88）。
开机风暴现在不只是"慢"，它会让 root SSH 间歇性不可达，验收脚本靠 `SshRemote` 的重试扛过去了。串口抓取那头：COM 侧 18:40:18 之后不再有新行，
而板子还在跑，所以判读要认轮子自己打印的那四行（armed/store/launchd/healthy），别只盯 `Tee-Object` 写的日志文件——它比 stdout 慢。

## 四、把装机种子的 base 钉住了，userland 的信任检查也通了

`tooling/persist/common.py` 里 `INSTALLED_STORE_PAGES` 还写着长大之前的 12 GiB（3145728 页），而装机卷是 24 GiB（6291456 页，见上面的串口行），
所以 `base-seed.py pin` 拒绝钉装机 ESP 的种子，`stage.py --live` 也读不到装机信任缓存。改成按板子报的几何（`777e1086`）后：
`out/base/b2583ea517732505` 钉住（种子 `a1d64f60cc052bb4`，145,506,592 B / 272 extents，信任缓存 `12c24bc46451b535`，5 个模块 18,813 个 CDHash），
`stage.py --live out/userland/live --installed-trust out/base/b2583ea517732505/kernel.macho.trustcache` 把 15 个 Mach-O 逐个判成 `live`。
坑记一笔：装机记录 `out/persistent/ul28-gpu.json` 的 `inputs.trust.path` 是 `ul28-gpu.img:EFI/UniXNU/Payloads/kernel.macho.trustcache`
（ESP 里的成员，不是文件），`common.installed_trust()` 只认文件路径，所以 `PIANO_INSTALLED_SEED=<记录>.json` 这条路走不通，得显式给 `--installed-trust`。
本机验证在 mac-lan：`tooling/persist/test-data-store.py` 的 store 各段改动前后都是 70 条 `ok`，它的 `build-esp` 段改前改后都因
`macos-diag: kernel command line is 1008 bytes; DarwinBoot passes at most 1023` 退 1（与本次改动无关，另案）。
