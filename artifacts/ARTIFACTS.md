## 2026-12-06 03:5x ul131-cpufreq????????? CPU ???????? `piano-cpufreq=3`

| ?? | ?? | SHA-256 | ?? |
| --- | --- | --- | --- |
| `out/persistent/ul131-cpufreq.img` | 1,073,741,824 | `91edc6c3634497052a3946ed7a472ae7c11187e60eb20f3e2233b990feea579b` | ?? `ul130-failoverdiag.json` ? `macos` ???payload ????seed `b2583ea517732505`?store `linux_data` 117735999-124027647 bound?`--root-part linux_rootfs`?? `--switcher`???? `--arg piano-cpufreq=3`?tail 1021->1037 B?????? `piano-cpufreq` ????????? 0?`PianoThermal` ??? CPU cluster ?????????? SCMI ?????mode 3 ? 2026-11-12 ? `ram-pol-observe`/`ram-pol-suspend` ????????????????`check-daily-args.py` PASS?`check-image-carriers.py` 7/7 CARRIED???? `mac-lan:~/Codex/upstream-tip`??? `logs/esp-ul131-cpufreq.log`?scp ??? `Get-FileHash` ???`OFFLINE_BUILD_NOT_DEVICE_TESTED`? |

## 2026-12-06 03:0x ul130-failoverdiag?????????????????????panic

| ?? | ?? | SHA-256 | ?? |
| --- | --- | --- | --- |
| `out/persistent/ul130-failoverdiag.img` | 1,073,741,824 | `9b57254ef17ad8b373434a9c1882631168ae5031f1a056f4f403f0f225118ef8` | ?? `ul129-dailytimer.json` ? `macos` ???payload ????seed `b2583ea517732505`?store `linux_data` 117735999-124027647 bound?`--root-part linux_rootfs`?? `--switcher`?????? `--arg piano-restart-failover-panic=1`?tail 990->1021 B?????`piano-restart-failover=120` ????? PSCI ?? panic?panic ???????????????????????????????????????????`check-daily-args.py` PASS?`check-image-carriers.py` ? CARRIED?? `console-reset-door`?`restart-arm-trace`????? `mac-lan:~/Codex/upstream-tip`??? `logs/esp-ul130-failoverdiag.log`?scp ??? `Get-FileHash` ???`9b57254e...`??`OFFLINE_BUILD_NOT_DEVICE_TESTED`? |

## 2026-12-06 00:5x ul129-dailytimer：日常线第一次真没有重启计时器，并且是第一次用 fastboot 直写 ESP

| 产物 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/persistent/ul129-dailytimer.img` | 1,073,741,824 | `67719ea261ddb8584d9e64aa8c461a1c0a1f1224b0f92ce6c304cf15918ea856` | 基座就是装机集 `ul127-noinject.json`，`--drop-arg piano-reset-after`：`macos` 条目从 749 字符变 726，其余逐字节继承；`macos-diag` 仍 240 s、`fastboot` 仍 1 s。kc `8348b011…`、adt `e19d21f9…`、trust `688a1a9b…`、seed `b2583ea517732505`、store `linux_data` 117735999-124027647 不变，dropped 0 files。`check-daily-args.py` PASS，七枚 carrier 全 CARRIED。已安装 |
| `out/persistent/ul129-espspan.img` | 265,797,632 | `9b9d33852fbd53aed024cf87f67845971233d3082d739cde1e6fa649d8dbf635` | 上面那枚的用途区间（最后一个非零 4 KiB 块为止），`tooling/k273/esp-span.py` 算出。装机写的就是这一枚：`fastboot erase esp` 之后 `fastboot flash esp`，发出去 `Sending 'esp' (259568 KB)` 是裸字节，不转 sparse、不加 boot header |
| `out/persistent/ul127-noinject-espspan.img` | 265,797,632 | `41f397d449bb97a55f082f9fd57b0cec6e1365214924db58ea6ed9aa2efcdc03` | 回滚件：同一条途径写回 `ul127-noinject.img` `bee2a5f26e36d5d95754f0f04622f980b4b827017e8fa75bf95bf43d5ab4d5b7`（本机逐字节可重算，19:30 装机那一发） |

写入不需要维护镜像，但需要 A/B 门是开的：`slot-retry-count:a` 为 0 时 ABL 对什么都回 `Load Error`，`fastboot --set-active=a` 才是修复。判决与逐字证据见 `docs/results-2026-12-06-the-abl-door-closes-on-a-timer-reset-and-everything-behind-it-reads-load-error.md`。实测 `kern.bootargs` 不再带 `piano-reset-after`，Data 标记 `2b1d7463…4211` 跨过这次写盘读回一致。`OFFLINE_BUILD_NOT_DEVICE_TESTED` 的定性已经取消，但三次冷启动、正常重启、硬复位、两轮往返与手指判轴向都还没有在这一发上跑。

## 2026-12-05 23:0x ul128-switcher：装机那条线自己长出切换菜单（FD 哈希对账，未刷写）

| 产物 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/persistent/ul128-switcher.img` | 1,073,741,824 | `d68df6a71da5d0bdcba29fe47310eb72867c6d1f9e209203818bdd03aa88c496` | 基座就是装机集的记录 `ul127-noinject.json`，只多一个 `--switcher`：条目 `['macos','macos-diag','fastboot'] + switcher + actions`，`macos` 条目逐字节继承，Data store `linux_data` 117735999-124027647 与 seed `b2583ea517732505` 不变，dropped 0 files。`check-daily-args.py` PASS，七枚 carrier 全 CARRIED。配方与逐项读回见 `docs/results-2026-12-05-the-switcher-menu-rebuilt-on-the-installed-line-ul128-switcher-and-the-fd-question-closed-by-hash.md` |
| selector `boot_a`（沿用 11-29 候选） | 100,663,296 | `624535ffcbb689403b296dffe7866f5834d41364040feb0a069bc329ae6e9cd2` | `out/persistent/boot-a-combined-ul18-sealed.img`。设备内菜单缺的就是这一枚 `boot_a`；`boot-v6-sealed.json` 里装机 FD `cd43d32783abd865...`（mac 11-28 02:17 那发）用 `tooling/switch/check-fd-patch.py --fd` 五项全 PASS，含三条菜单派发，**不需要重打 FD**。本机 `out/fd`、`out/persistent` 里那三枚 11-25 的 FD 副本按派发项 FAIL，它们不是装机那颗，按名字而不是按哈希判就会得出"菜单派发不了"的反结论 |

未刷写：这一发改的是 ESP，等于换装机集，`ul127acc` 的验收还在跑，所以它作为独立一发等自己的冷启动与往返轮。回滚件不变（macOS `df6d5a18...`、Android `7c444a2d...`、写前 ESP 读回）。

## 2026-12-05 19:0x ul127-noinject：日常线第一次真去掉 TEST-ONLY 注入（ul1xx 的配方第一次落盘）

| 产物 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/persistent/ul127-noinject.img` | 1,073,741,824 | `bee2a5f26e36d5d95754f0f04622f980b4b827017e8fa75bf95bf43d5ab4d5b7` | 与装机集 `ul125-adcwatch-door` 只差两条**继承来的**启动词：`--drop-arg piano-touch-inject`（TEST ONLY，`configs/daily-boot-args.json` 的 forbidden）与 `--drop-arg native-gop-display-damage`（ul123 已经去掉，但 base 是 ul113，所以它跟着 base 回来了）。这条线的完整配方（以前从未落盘，见 `HANDOFF.md` 18:4x 那条猜测）：`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul113-budget.json --entry macos --name ul127-noinject --root-part linux_rootfs --kc out/k27/kc-ul125-adcwatch-door.bin --adt out/adt/piano-k27-ul113a.adt --arg piano-reset-after=1200 --arg piano-reset-to=bootloader --drop-arg piano-touch-inject --drop-arg native-gop-display-damage --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`，构建机 `mac-lan:~/Codex/upstream-tip`，日志 `logs/esp-ul127-noinject.log`。`/chosen` 尾巴 990 B（= ul125 的 1011 B 去掉 `piano-touch-inject=1`），三条 entry 逐字节同 ul125，kc `8348b011…`、adt `e19d21f9…`、trust `688a1a9b…`、seed `b2583ea5…`、store `linux_data` 117735999-124027647 全部不变，dropped 0 files。门：`check-daily-args.py` PASS（inject 与 damage 都报 unset）、`check-image-carriers.py` 七枚全 CARRIED。scp 回本机 `Get-FileHash` 一致。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。 |
## 2026-12-05 15:0x ul126-trustlayer：ul125 的全部内容 + 长大一档的 trust cache（装机 cache + 15 枚 CDHash），先把信任铺好再推 live layer

| 产物 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/persistent/ul126-trustlayer.img` | 1,073,741,824 | `1bcd12559d3fafb689e9e0a6ec407b9fef1e7d60e8e8f3e9319bab70428d7be1` | 配方与 ul125 逐字相同（同一个 `out/k27/kc-ul125-adcwatch-door.bin`、同一条 `--arg piano-reset-after=1200 --arg piano-reset-to=bootloader`），只多 `--trust out/userland/live-126/kernel.macho.trustcache`（装机那枚 `688a1a9b…` + 15 枚 CDHash = `d6302d49…`）。构建记录里 `EFI/UniXNU/Payloads/kernel.macho.trustcache` 已记为 `d6302d49…`，seed `b2583ea517732505`、`linux_data` LBA 117735999-124027647 不变，`default = macos`。`check-daily-args.py` PASS、七枚 carrier 全 CARRIED。Mac 出图 `logs/esp-ul126.log`，日志 `logs/live-126b.log`。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。 |

为什么先加 cache 再推 layer：`stage.py --live` 对着装机 trust cache 比出来 15 枚 `NOT in the installed trust cache`，其中就有 supplicant 修复后的 `piano-wifi-supplicant` `89f1cad6f4b28b40`。装机启动行带着 `mac-amfi-launch-permissive=1`，但这批新哈希能不能靠 permissive 跑起来还**没有本机证据**，所以顺序定为：先写 ul126（首次启动就信任），再走 live layer 推 `out/userland/live-126/userland-update.tar` + `apply-update.sh`。ESP 不动 Data seed，store 身份不变。
## 2026-12-05 14:4x ul125-adcwatch-door：ul124 的内核 + 无人值守门（`piano-reset-after=1200` + `piano-reset-to=bootloader` 上到默认 macos 条目）

| 产物 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/persistent/ul125-adcwatch-door.img` | 1,073,741,824 | `9eaef12ede85cfcf681d5c7fed1251a6b659750744eaec8d70a7cd01ef2834e8` | 配方与 ul124 逐字相同，只多 `--arg piano-reset-after=1200 --arg piano-reset-to=bootloader`，kc 复制为 `out/k27/kc-ul125-adcwatch-door.bin`（与 `kc-ul124-thermalwatch.bin` 同一份）。构建记录 `cmdlines/macos` 749 B，含 `piano-long-boot-args=1 ... piano-reset-after=1200 piano-reset-to=bootloader`，`default = macos`，seed `b2583ea517732505`、`linux_data` LBA 117735999-124027647 不变，dropped 0 files。`check-daily-args.py` PASS、`check-image-carriers.py` 七枚全 CARRIED。Mac 出图 `logs/esp-ul125.log`，scp 回本机 `Get-FileHash` 一致。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。 |

诊断集而不是日常线：`piano-reset-after` 让 boot guard 让位，且到点是一次带 `data-persist=2` 的重启而非干净关机。验收轮另出没门的集。看守换成 `tooling/native/door-loop.ps1 -Tag door125`（预算 1440 min，队列 `logs/door-pending.txt` 里就是 ul125），`-SelfTest` PASS 7/7；`flash-on-arrival -Tag ul124a` 已停。判决与证据见 `docs/results-2026-12-05-the-key-is-the-only-door-on-this-boot-set-*.md`。
## 2026-12-05 14:2x ul124-thermalwatch：当前 main 的一发（ADC 停摆自证 + late-stop 修复 + 0084 重启链），ul123 留作回退

| 产物 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/persistent/ul124-thermalwatch.img` | 1,073,741,824 | `c813abf1d74ffb62ee2e1575648e284b65f8aa8de2d14ca84cc35840d4458256` | 配方与 ul123 逐字相同（`--base out/persistent/ul113-budget.json --entry macos --root-part linux_rootfs --adt out/adt/piano-k27-ul113a.adt --arg piano-touch-inject=1 --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data --drop-arg native-gop-display-damage`），只把 kc 换成 `out/k27/kc-ul124-thermalwatch.bin`（重编后的 `out/k27/kc-k27-native.bin`，14:25，115,130,368 B）。构建机 `mac-lan:~/Codex/upstream-tip` 已对齐 `fork/main`@`0e5c9bbd`，带 `PIANO_UNIT_PROFILE=/Users/zhangqi/Codex/piano-unit/piano-7ccdd855-shim.json`，日志 `logs/kc-ul124-thermalwatch.log`、`logs/esp-ul124-thermalwatch.log`，`rc=0`。macos 条目 700 B 逐字节不变，store 绑定 `linux_data` LBA 117735999-124027647 与 seed `b2583ea517732505` 不变，dropped 0 files。`check-image-carriers.py` 七枚全 CARRIED：`adc-stall-line`（新，`1f68bcfa` 的停摆行）、`late-stop-run`、`audio-guard-verdict`、`audio-charger-hold`、`damage-copies-off`、`restart-arm-trace`、`console-reset-door`。scp 回本机 `Get-FileHash` 一致。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。 |
| `out/k27/kc-ul124-thermalwatch.bin`（Mac） | 115,130,368 | 与 `out/k27/kc-k27-native.bin` 同一份（14:25） | 内核仍是 ul122/ul123 那枚 `kernel-k273-0084-s0001-native.macho`，差别在 kext：`package/PianoThermal/{PmicAdc.h,PianoThermalAdc.cpp,PianoThermal.cpp}` 的相位戳与停摆报告（`acd24c7a`）。主机侧 `adc_host: all passed`，`PianoThermalAdc.cpp` 过 `-fsyntax-only`。 |

supplicant 的重开会话（`d2a1aaf2`）不在这发里：装机 Data 是 flattened/resumed，seed 不会再被读，所以它走 live layer（`stage.py --live` + `apply-update.sh`，docs/userland.md 7.2-7.4），ssh 一通就能装；装之前先量一次新 CDHash 会不会被装机 trust cache 拒。看守已换：`flash-on-arrival -Tag ul124a`（预算 1440 min，`ul124-thermalwatch.img` `c813abf1...`）。ul123 仍在 `out/persistent` 作回退。
## 2026-12-05 08:4x ul123-flipfast：日常线去掉 damage=0（走 flip 脏区路径）+ 注入 + late-stop 修复 + reset 兜底；ul122 留作回退

| 产物 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/persistent/ul123-flipfast.img` | 1,073,741,824 | `32a962d850b29ac1ec752b7752f63f56aafef2116a7af0974709f28cefe0710e` | 配方与 ul122 逐字相同（`--base out/persistent/ul113-budget.json --entry macos --root-part linux_rootfs --adt out/adt/piano-k27-ul113a.adt --kc out/k27/kc-ul122-audiolarun.bin --arg piano-touch-inject=1 --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`），只多一个 `--drop-arg native-gop-display-damage`；macos 条目 700 B 逐字节、store 绑定 `linux_data` LBA 117735999-124027647 与 seed `b2583ea517732505` 不变、dropped 0 files。mac `~/Codex/upstream-tip` 出图（`logs/esp-ul123-flipfast.log`），scp 到本机后 `Get-FileHash` 一致。门：`check-daily-args.py` PASS 且 `native-gop-display-damage` 记为 `unset`（不再有 carried cost）；`check-image-carriers.py` 六枚全 CARRIED（含 `late-stop-run`；`damage-copies-off` 的 needle 是驱动里的字符串，与被去掉的启动参数无关，所以仍 CARRIED）。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。 |

**打包这一发必须带单位档案**：`PIANO_UNIT_PROFILE=/Users/zhangqi/Codex/piano-unit/piano-7ccdd855-shim.json`。不带它时 `common.DATA_LAST` 用的是参考机的 `124552186`，算出 `data-store-lba=117998394` 与板上绑定的 `117735999` 不符，`check_store_size` 会在动手前直接拒（ul23/ul25 两行早已记录同一现象）。本板 `data_last=124289791`，`124289791+1-262144-6291649=117735999` 与 `out/diag-b1.txt` 的 `state=3 lba=117735999 bound=117735999 pages=6291456` 逐位吻合（窗口长度 `6291649 = 1 + bitmapBlocks + pages`，见 `PersistOverlay.h windowBlocks`）。判决与影响见 `docs/results-2026-12-05-the-running-set-never-had-the-audio-fix-and-a-rebuild-needs-the-unit-profile.md` 第 4 节。

## 2026-12-05 06:3x ul122-audiolarun：日常线 + 注入 + 0084 痕迹 + reset 兜底 + late stop 按连续计（构建完成，待发；ul121/ul120 留作回退）

| 产物 | 大小 | SHA-256 | 说明 |
|---|---|---|---|
| `out/k27/kc-ul122-audiolarun.bin`（Mac） | 115,130,368 | `1326043a97f6024152ddfa1ccfb9d132694c0ccd90b8b098ac17314b2f5e244e`（06:5x 的第二次构建（第一次 `d3062157…`/`41214a66…` 未上机即被替掉，因为要加开机自证那行）） | 与 ul121 同一棵树、同一内核（`kernel-k273-0084-s0001-native.macho` `c71fe3d0…`），只多 `package/PianoAudio/{AudioLive.c,AudioLive.h,AudioDsp.cpp}` 的 late-stop 改动（`e10d8197`）。`PIANO_KC_ONLY=1 tooling/k273/build-k273-image.sh` 在 `mac-lan:~/Codex/upstream-tip`，`logs/kc-ul122-audiolarun.log`，`rc=0`。集合内 needle 逐枚命中：`late stops in a row` 1、`usb-console reset` 1、`charger blips held` 1、`quiet holds` 1（door 仍在，link 期解析没被这次改动带坏）。 |
 这发还多一句开机声明：`PianoAudio: dsp: the live path closes the speaker on 3 late stops back to back, not on 3 spread over the boot (AUDIO_LIVE_LATE_STOPS); a stream that reaches health ends the run`——机主问的是"修过的怎么又犯了"，规则本身要在启动日志里自证。`tooling/native/set-carriers.ps1` 因此多了第 4 枚机上 carrier `late-stop-run`（`-SelfTest` 四枚全绿）。
| `out/persistent/ul122-audiolarun.img` | 1,073,741,824 | `c5a62359a58adce045130c3a6190b53f0466dc1e1d6d18a544e6e1fbd0422f69` | 配方与 ul121 逐字相同（`--base out/persistent/ul113-budget.json --entry macos --root-part linux_rootfs --adt out/adt/piano-k27-ul113a.adt --arg piano-touch-inject=1 --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`），只换 `--kc`；macos 条目 700 B byte-for-byte、store 绑定与 seed 不变、dropped 0 files。Windows 侧 `out\persistent` 里这份 `Get-FileHash` 与 Mac 一致。门：`check-daily-args.py` PASS；`check-image-carriers.py` 六枚全 CARRIED（`audio-guard-verdict`、`audio-charger-hold`、`damage-copies-off`、`restart-arm-trace`、`console-reset-door`、新增 `late-stop-run`），同一检查在 `ul121-resetdoor.img` 上对 `late-stop-run` 如实 MISSING。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。 |

装机顺序改了：**ul122 是下一次 ABL 窗口要写的那一发**（`flash-on-arrival -Tag ul122`，预算到约 11:28；`suite-on-board -Prefix ul122 -ImageLeaf ul122-audiolarun.img` 到约 11:38），ul121 与 ul120 留作回退。为什么把 door 和音频改动并成一发：door 只在控制台 `reset` 动词这条路上生效，AudioLive 只在音频通路上生效，两边各有机上证据（串口 `piano-restart-failover:` 与 `sysctl machdep.piano_audio_spk_live` 的 `late stops N (M in a row)`），并起来省一次长按——长按电源仍然是这台停车态唯一的门。

# Artifacts of slice 1 (2026-11-10)

> Historical record of the first native slice (2026-11-10), together with `logs/`. These hashes do not describe any current
> build or release; releases list their own checksums.

Built on the Mac by `tooling/build-slice1.sh` (SIGN=1) at ~19:56 SGT from the pins of `unixnu.lock`; files under `out/`
(ignored by git). Status of every image: **OFFLINE_CANDIDATE_NOT_DEVICE_TESTED**, `fastboot boot` only, never flash.
Verification logs: `logs/bootimg/verify-*.log` (all PASS, 0 failures).

Reproducibility: the RAM images are byte-identical when rebuilt from the same FD and ADT (checked 61 s apart). Two things
change per build by design or by tool: the ADT's `/chosen/random-seed` (256 fresh bytes, UniXNU's generator, kernel boot
entropy) and PcdDxe's CodeView GUID inside the FD (`logs/fd/reproducibility.txt`). So these hashes identify this build.

## Outputs

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `fd/piano-uefi-A-bundled.fd` | 3145728 | f74807d387e3b570039f4a5b4f5a8e5d22dda32fa89c7978e209b7d98b922f11 | pianoPkg FD, piano-uefi's bundled DXEs (other firmware build) |
| `fd/piano-uefi-B-own303.fd` | 3145728 | f88f5fcdbb99a96afad7ba43696e77b33463ab732737da5106f1ac239e190ead | pianoPkg FD, this tablet's own OS3.0.303 DXEs (UFSDxe unpatched) |
| `k27/kc-k27-native.bin` | 92782592 | e12a2ad3bc50027e0e6fb91de380e1b1d637a02a93d16260cdafaaf62cbc0af0 | k27 native-variant kernel collection (kernel 0054 native + the VM's kext set) |
| `adt/piano-k27.adt` | 14896 | f9b45c6560e05fac3c315f3cf6f219b39cad1a729cbd67c0b6d639657c18c695 | piano ADT (UniXNU generate, dts/piano.dts + configs/k27-adt.toml) |
| `ram/boot-piano-uefi-ram-A-bundled.img` | 11837440 | d326172ae388c191e40714c7e6ce3a4caade5544ce46fc132bb8d67b5fd60121 | M1 image, unsigned (as the Ubuntu RAM set) |
| `ram/boot-piano-uefi-ram-B-own303.img` | 11837440 | b8e01cfa00c525462a5dbf39baafe02793a345bacbf8ffb8ae32cba6e240989b | M1 image, unsigned |
| `ram/boot-piano-macos-ram-A-bundled.img` | 203726848 | 77a79f9a57e23ed715b3ea82d50f9485356008f953dba05b21281b6791a33656 | M2 image, unsigned |
| `ram/boot-piano-macos-ram-B-own303.img` | 203726848 | b7d36b2b2224d62a252e2e7c0c8c02c17de1ed7b41b7f66f7be6fc90be479ec3 | M2 image, unsigned |
| `ram/boot-piano-uefi-ram-A-bundled-signed.img` | 100663296 | 7754b8cbfa593aafb6068c8c97827770e10d6fbf45072e6ce7913b6b06e728e6 | AVB footer, partition_size = boot (96 MiB) |
| `ram/boot-piano-uefi-ram-B-own303-signed.img` | 100663296 | 4d03f3d46d112b38a3e1159d26a93b1195063d0358421163875254714cea0c08 | AVB footer, partition_size = boot |
| `ram/boot-piano-macos-ram-A-bundled-signed.img` | 205824000 | f3efb4c6d93763f9fe29890514f640976ac68df1ebef42a50697847fab8763d2 | AVB footer, partition_size 205824000 (> boot: RAM only) |
| `ram/boot-piano-macos-ram-B-own303-signed.img` | 205824000 | 977e55ee62513ae23959af6f654d60167c0300902be10ef139cb6b86e6a360b7 | AVB footer, partition_size 205824000 |
| `keys/piano-boot-signing.avbpubkey` | | 6b38a68872db145dbee63091b487a669f913574c38a8be4a8883a0019aef78b5 | public key; AVB sha1 f5151930dc69791637b2a48505cb175f5f78a522 = the key of this tablet's boot_a |
| `keys/piano-boot-signing.pub.pem` | | 12b38cc79502bff4b2436cb13541f52b37184b2ec131aec666692dc50aebad3b | same, PEM (verify_image) |

Signing: SHA256_RSA4096, partition `boot`, rollback index 1769904000, the three `com.android.build.boot.*` properties of
`boot-profile.json` (OS3.0.303 fingerprint), exactly as `build-persistent-boot.py` signs the installed set; done on
the signing host, where the private key stays.

## Inputs

| File | SHA-256 | From |
|---|---|---|
| `inputs/piano-boot.dtb` (147436 B) | 50636effb5f54306ec0ab9a3061cd163d7f003d8797e04585a33205918856840 | v1.1.0 release `piano-boot.dtb` = the DTB of the Ubuntu RAM images (maintenance-manifest.json) |
| `inputs/ubuntu-boot-ram-maintenance.img` | 54001a50a13fe80c3bd8e926161608b71d91e57e2d6be6b83cdc2bc62b5f6fbc | v1.1.0 release, the reference v2 container |
| `inputs/kernel.macho.trustcache` (446804 B) | 2b87b2241090c90508f26c8ca33129f7540922481a102359e99cf0adf00d10d6 | the VM accept boot disk |
| `inputs/scratch-data.img` (83967024 B) | cb50ceac16394c9f1da7f141ce0bb0b831b5ffac6bc9eeb56a9af99b1c147c11 | the VM accept boot disk (Data seed; = tablet data-store.seed) |
| AOSP `mkbootimg.py` | 37d84b3d162e0bc62e36c1f4e1c63c85ea0caa9f29be023eb2f8efe006ad948c | v1.1.0 host-tools (the Ubuntu RAM set's) |
| `avbtool.py` 1.3.0 | e5a664a38db623da00f080219bc0ee60a640a9dc4a872803616fae4938ac749b | xiaomipad-8pro-mainline `tools/aosp-avb.json` pin |
| k27 kernel `kernel-k27-0054-native.macho` | 20a5b4fdcf54b6ac6e8f1878856b6049fc800591d6936c204545e15c53ebbfae | the k27 tree at 11ac316 (pin `k27` of unixnu.lock), `K27_VARIANT=native` |
| k27 kernel `kernel-k27-0054-vm.macho` | a8de3ece88b0477aa01e4bdfbdd8132b3ab04a5e4754ee212a63b3fbb6b74cf6 | same tree, `K27_VARIANT=vm` (not deployed) |
| tablet `uefi_a` (OS3.0.303, BOOT.MXF.2.5.1-00265) | cee5757c034be1d5d656ace60d5f43fd242c19c511bbf52907655d2edf333a00 | 2026-11-10 backup `sde/1-uefi_a.img.zst`; source of FD B's DXEs (kept outside every repo) |
| piano hardware DTB `adt/piano-k27.hw.dtb` | 3e8ec34e612242bb93182713c77b8209890407b6497fc71042fac16e5ad5760d | dtc of dts/piano.dts + sm8750.dtsi |

## Persistent boot (2026-11-11, docs/persistent-boot.md)

Built offline by `tooling/persist/build-all.sh` (`ESP_PROFILE=base`, `ESP_UTC=1794350126`) in an agent worktree; files under `out/`
(ignored by git). Status: **OFFLINE_BUILD_NOT_DEVICE_TESTED**; the `-signed` images do not exist yet (`tooling/persist/sign.sh`
makes them on the signing host). The FD build is not bit-reproducible: everything below is tied to this FD.

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `fd/piano-uefi-A-bundled.fd` | 3145728 | 6d15f0f830e5ea4d7d456d1ffd239a62c996c51c5e91649bedd29df334f26802 | FD A + `firmware/patches/unixnu/0001` (RAM payload first; patch sha256 1be90f66…) |
| `persistent/kernel-field.bin` | 3293356 | a1df7f145cf2d851fa2cdb3a8f8d3986bc9b4cf67d1660492e0f673c4da485ff | BootShim + that FD + boot DTB (the same field as the RAM images below) |
| `persistent/boot-piano-macos-persistent-v4.img` | 3301376 | 605c3a60254efb3620a1a4e8843d2effb4ffadcff831efd67631bec81201f6c5 | boot_a image, v4, unsigned |
| `persistent/boot-piano-esp-test-v2.img` | 3452928 | 04ed0d00483978e22bc67aed48558fc758148bc85c07a6d386d03c33fd5d11a6 | RAM test of the flashed path (v2, 4096-byte zero ramdisk); signed = the v2 fallback for boot_a |
| `persistent/esp-base-diag.img` | 1073741824 | a7a2afefc6af46feb519861a8e2a8fd5c726517dfc28cdf7937cd39d9121f760 | ESP, FAT32 4 KiB sectors, default `macos-diag` (reset to fastboot after 240 s) |
| `persistent/esp-base-macos.img` | 1073741824 | f5f4c6de3d61bed5b8337c2c964199c76e87445370c271a9a53ce99a9f301dd7 | ESP, default `macos` (daily use) |
| `persistent/gpt-head.bin` | 24576 | 8c3ab20f60226441096d4c61ea2671db605b4347163cd556e4080135eaab450e | LUN 0 LBA 0-5, new primary GPT (100 bytes differ from new-primary.bin: gpt-diff.txt) |
| `persistent/gpt-tail.bin` | 20480 | 39da467b3c6f99100583c5a0f42350a1d3c8e014be508f1fc53941414e7aa543 | LUN 0 LBA 124552187-124552191, new backup GPT |
| `ram/boot-piano-macos-ram-A-bundled.img` | 203726848 | c7f40f62500e36180a43883a79554f0a8b58037d18f91f1254e36e4d70b5a11a | dev RAM image with that FD (K27_ARGS, reset 45 s): `ram-precedence` |
| `ram-dump/boot-piano-macos-ram-A-bundled.img` | 203726848 | 0b129dfa8eda049b5210a572ad09eeea119f47979852d7988c01f5c1d2474b33 | the loop's dump image with that FD (reset 1 s, data-persist=0) |

ESP inputs: KC 415bbea57f0f6699… (8 native kexts), ADT bafbdaac91f0118f… (vmm-present 1), trust cache 2b87b2241090c905…, seed
cb50ceac16394c9f… (seed identity 469ed4401f5b5241…, 3145728 pages, store window 3145825 blocks). ESP partition GUID
3F8B0988-D851-5539-AE47-6E53C621D288.

ESP profile `gpu` (built 07:56 from a copy of the main checkout's 07:44 build, the one that showed the login screen on the A830 at
07:45: KC 68fd4487e36bff02… with PianoA830, ADT f441d8b108478d24… vmm-present 0, Turnip-staged trust cache 97fb617d9c274035… and
seed df5579ddb4a1d9ec… (seed identity aced5bf9794b42f3…), `ESP_UTC=1794354270`):

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `persistent/esp-gpu-diag.img` | 1073741824 | 97fecadfb84cc91ff5d64c6c7d99e9906de907e3c593d03c7cb80734716a5b18 | default `macos-diag` (session 1, RAM tests) |
| `persistent/esp-gpu-macos.img` | 1073741824 | 1120f7d86ce688f9e122f863f59f71e50a5865e17227fa999824e2d331970615 | default `macos` (session 3, `esp-final`) |
| `ram-precedence/boot-piano-macos-ram-A-bundled.img` | 203726848 | 7f8c2d6194d8c8c11f005572d107de6dbb495122ff14638c4e8557458faa4846 | `ram-precedence`'s dev image: patched FD, base inputs, reset 45 s, data-persist=0 (cannot reset the installed store) |

ESP v3 (`docs/persistent-boot.md` §11; built 2026-11-12 in an agent worktree, `--utc 1794427214`; **OFFLINE_BUILD_NOT_DEVICE_TESTED**,
not installed). The seed is the store's base, pinned from the installed `esp-daily2-macos` (`e0acb375…`) with
`tooling/persist/base-seed.py` (`docs/data-store.md` §9):

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `persistent/esp-daily3-macos.img` | 1073741824 | f6f7bb53658b3fd621d6dc5563bae6b1da2884613eb1b99a5767cbb484105309 | daily profile, default `macos`, `piano-boot-guard=180`, `--layer out/layer-v3` |
| `k27/kc-k27-native.bin` | 92782592 | 557420c421c42dce0bf3dc3beed655453a867995eb454a5152365293f86f39e2 | k27 0064, the 23 kexts of `configs/k27-native-kexts.txt` |
| `adt/piano-k27.adt` | 15432 | 1532b37e251640e5eb24e66505e6ccf7259d6a49df4f83bee35a3103876a0c6f | vmm-present 0 |
| `base/8f3331104e03c970/scratch-data.img` | 124665984 | 23a5ec59fc4c4c467e3dc6227cdf37ca291b5a48a270d08137ae4755535f6944 | the base: seed identity 8f3331104e03c970… (the installed store's) |
| `base/8f3331104e03c970/kernel.macho.trustcache` | 446880 | cd4aa536a546437007c708c8408f4ae0dd1734fb3dffec06b1d52d9a4c743e4c | the base's trust cache, 18611 CDHashes in 5 modules |
| `layer-v3/kernel.macho.trustcache` | 447004 | 607c60efd5565a90d4357b05949af8528547ccd97a5a84ac3230db13a322d213 | the base's + 1 module: Turnip 0006 `5efbe639…`, pianousb-shell `83876bc9…`, piano-rotated `c401d51b…`, piano-torch `f386f217…` |
| `layer-v3/userland-update.tar` | 41082880 | 5f48c12572e390d18cec5d6b9bf173b8765c56e5fdfae08a854c914ac4d5133d | the system layer (12 files, 6 units); `apply-update.sh` 240cd52b… |

The Turnip bundle built from a fresh worktree is byte for byte main's: `NativeAdrenoMetal` d4ffaf27…, `libvulkan_freedreno.dylib`
8c6958ba… (patch 0006), `Info.plist` 9595a4d2… (`docs/data-store.md` §9.4).


---

## Records of this worktree's line, 2026-11-19 to 11-25 (kept across the merge of upstream 480c661a)


Built on the Mac by `tooling/build-slice1.sh` (SIGN=1) at ~19:56 SGT from the pins of `unixnu.lock`; files under `out/`
(ignored by git). Status of every image: **OFFLINE_CANDIDATE_NOT_DEVICE_TESTED**, `fastboot boot` only, never flash.
Verification logs: `logs/bootimg/verify-*.log` (all PASS, 0 failures).

Reproducibility: the RAM images are byte-identical when rebuilt from the same FD and ADT (checked 61 s apart). Two things
change per build by design or by tool: the ADT's `/chosen/random-seed` (256 fresh bytes, UniXNU's generator, kernel boot
entropy) and PcdDxe's CodeView GUID inside the FD (`logs/fd/reproducibility.txt`). So these hashes identify this build.

## Outputs

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `fd/piano-uefi-A-bundled.fd` | 3145728 | f74807d387e3b570039f4a5b4f5a8e5d22dda32fa89c7978e209b7d98b922f11 | pianoPkg FD, piano-uefi's bundled DXEs (other firmware build) |
| `fd/piano-uefi-B-own303.fd` | 3145728 | f88f5fcdbb99a96afad7ba43696e77b33463ab732737da5106f1ac239e190ead | pianoPkg FD, this tablet's own OS3.0.303 DXEs (UFSDxe unpatched) |
| `k27/kc-k27-native.bin` | 92782592 | e12a2ad3bc50027e0e6fb91de380e1b1d637a02a93d16260cdafaaf62cbc0af0 | k27 native-variant kernel collection (kernel 0054 native + the VM's kext set) |
| `adt/piano-k27.adt` | 14896 | f9b45c6560e05fac3c315f3cf6f219b39cad1a729cbd67c0b6d639657c18c695 | piano ADT (UniXNU generate, dts/piano.dts + configs/k27-adt.toml) |
| `ram/boot-piano-uefi-ram-A-bundled.img` | 11837440 | d326172ae388c191e40714c7e6ce3a4caade5544ce46fc132bb8d67b5fd60121 | M1 image, unsigned (as the Ubuntu RAM set) |
| `ram/boot-piano-uefi-ram-B-own303.img` | 11837440 | b8e01cfa00c525462a5dbf39baafe02793a345bacbf8ffb8ae32cba6e240989b | M1 image, unsigned |
| `ram/boot-piano-macos-ram-A-bundled.img` | 203726848 | 77a79f9a57e23ed715b3ea82d50f9485356008f953dba05b21281b6791a33656 | M2 image, unsigned |
| `ram/boot-piano-macos-ram-B-own303.img` | 203726848 | b7d36b2b2224d62a252e2e7c0c8c02c17de1ed7b41b7f66f7be6fc90be479ec3 | M2 image, unsigned |
| `ram/boot-piano-uefi-ram-A-bundled-signed.img` | 100663296 | 7754b8cbfa593aafb6068c8c97827770e10d6fbf45072e6ce7913b6b06e728e6 | AVB footer, partition_size = boot (96 MiB) |
| `ram/boot-piano-uefi-ram-B-own303-signed.img` | 100663296 | 4d03f3d46d112b38a3e1159d26a93b1195063d0358421163875254714cea0c08 | AVB footer, partition_size = boot |
| `ram/boot-piano-macos-ram-A-bundled-signed.img` | 205824000 | f3efb4c6d93763f9fe29890514f640976ac68df1ebef42a50697847fab8763d2 | AVB footer, partition_size 205824000 (> boot: RAM only) |
| `ram/boot-piano-macos-ram-B-own303-signed.img` | 205824000 | 977e55ee62513ae23959af6f654d60167c0300902be10ef139cb6b86e6a360b7 | AVB footer, partition_size 205824000 |
| `keys/piano-boot-signing.avbpubkey` | | 6b38a68872db145dbee63091b487a669f913574c38a8be4a8883a0019aef78b5 | public key; AVB sha1 f5151930dc69791637b2a48505cb175f5f78a522 = the key of this tablet's boot_a |
| `keys/piano-boot-signing.pub.pem` | | 12b38cc79502bff4b2436cb13541f52b37184b2ec131aec666692dc50aebad3b | same, PEM (verify_image) |

Signing: SHA256_RSA4096, partition `boot`, rollback index 1769904000, the three `com.android.build.boot.*` properties of
`boot-profile.json` (OS3.0.303 fingerprint), exactly as `build-persistent-boot.py` signs the installed set; done on
the signing host, where the private key stays.

## Inputs

| File | SHA-256 | From |
|---|---|---|
| `inputs/piano-boot.dtb` (147436 B) | 50636effb5f54306ec0ab9a3061cd163d7f003d8797e04585a33205918856840 | v1.1.0 release `piano-boot.dtb` = the DTB of the Ubuntu RAM images (maintenance-manifest.json) |
| `inputs/ubuntu-boot-ram-maintenance.img` | 54001a50a13fe80c3bd8e926161608b71d91e57e2d6be6b83cdc2bc62b5f6fbc | v1.1.0 release, the reference v2 container |
| `inputs/kernel.macho.trustcache` (446804 B) | 2b87b2241090c90508f26c8ca33129f7540922481a102359e99cf0adf00d10d6 | the VM accept boot disk |
| `inputs/scratch-data.img` (83967024 B) | cb50ceac16394c9f1da7f141ce0bb0b831b5ffac6bc9eeb56a9af99b1c147c11 | the VM accept boot disk (Data seed; = tablet data-store.seed) |
| AOSP `mkbootimg.py` | 37d84b3d162e0bc62e36c1f4e1c63c85ea0caa9f29be023eb2f8efe006ad948c | v1.1.0 host-tools (the Ubuntu RAM set's) |
| `avbtool.py` 1.3.0 | e5a664a38db623da00f080219bc0ee60a640a9dc4a872803616fae4938ac749b | xiaomipad-8pro-mainline `tools/aosp-avb.json` pin |
| k27 kernel `kernel-k27-0054-native.macho` | 20a5b4fdcf54b6ac6e8f1878856b6049fc800591d6936c204545e15c53ebbfae | the k27 tree at 11ac316 (pin `k27` of unixnu.lock), `K27_VARIANT=native` |
| k27 kernel `kernel-k27-0054-vm.macho` | a8de3ece88b0477aa01e4bdfbdd8132b3ab04a5e4754ee212a63b3fbb6b74cf6 | same tree, `K27_VARIANT=vm` (not deployed) |
| tablet `uefi_a` (OS3.0.303, BOOT.MXF.2.5.1-00265) | cee5757c034be1d5d656ace60d5f43fd242c19c511bbf52907655d2edf333a00 | 2026-11-10 backup `sde/1-uefi_a.img.zst`; source of FD B's DXEs (kept outside every repo) |
| `inputs/v110/release/boot/boot.img` (fetched 2026-11-25) | d8d812798b1ec042eff860f122013617b41f194323aa9607ae0f2e7735b12b3a | Ubuntu v1.1.0 release `SHA256SUMS`, slot A candidate |
| `inputs/v110/release/boot/init_boot.img` | 96057eb263fbe09284ba8bbe888128dbc0b36525dec4b01da918dcb7c6fe10ef | same |
| `inputs/v110/release/boot/vendor_boot.img` (100663296 B) | 7cbb06b9eddb8051c201d7a1f672620a5440283f0d5edbf0ace9270c05a60174 | same; the partial download of 2026-11-25 02:33 was completed and verified |
| `inputs/v110/release/boot/boot-ram-check.img` | 9071c5afd4be8637254795fea92df8f3a5ab67541a438d5d0b329dd246f230df | same |
| piano hardware DTB `adt/piano-k27.hw.dtb` | 3e8ec34e612242bb93182713c77b8209890407b6497fc71042fac16e5ad5760d | dtc of dts/piano.dts + sm8750.dtsi |

The whole `piano-ubuntu-v1.1.0-boot.zip` (153,123,957 B, 16 entries) passes `zipfile.testzip()` and every file under
`release/boot/` matches the release `SHA256SUMS`, so the slot A write set (`boot.img`, `init_boot.img`, `vendor_boot.img`,
`piano-boot.dtb`) is fully materialized offline. Built and signed on the v1.1.0 build host; not booted from this worktree.

## Persistent boot (2026-11-11, docs/persistent-boot.md)

Built offline by `tooling/persist/build-all.sh` (`ESP_PROFILE=base`, `ESP_UTC=1794350126`) in an agent worktree; files under `out/`
(ignored by git). Status: **OFFLINE_BUILD_NOT_DEVICE_TESTED**; the `-signed` images do not exist yet (`tooling/persist/sign.sh`
makes them on the signing host). The FD build is not bit-reproducible: everything below is tied to this FD.

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `fd/piano-uefi-A-bundled.fd` | 3145728 | 6d15f0f830e5ea4d7d456d1ffd239a62c996c51c5e91649bedd29df334f26802 | FD A + `firmware/patches/unixnu/0001` (RAM payload first; patch sha256 1be90f66…) |
| `persistent/kernel-field.bin` | 3293356 | a1df7f145cf2d851fa2cdb3a8f8d3986bc9b4cf67d1660492e0f673c4da485ff | BootShim + that FD + boot DTB (the same field as the RAM images below) |
| `persistent/boot-piano-macos-persistent-v4.img` | 3301376 | 605c3a60254efb3620a1a4e8843d2effb4ffadcff831efd67631bec81201f6c5 | boot_a image, v4, unsigned |
| `persistent/boot-piano-esp-test-v2.img` | 3452928 | 04ed0d00483978e22bc67aed48558fc758148bc85c07a6d386d03c33fd5d11a6 | RAM test of the flashed path (v2, 4096-byte zero ramdisk); signed = the v2 fallback for boot_a |
| `persistent/esp-base-diag.img` | 1073741824 | a7a2afefc6af46feb519861a8e2a8fd5c726517dfc28cdf7937cd39d9121f760 | ESP, FAT32 4 KiB sectors, default `macos-diag` (reset to fastboot after 240 s) |
| `persistent/esp-base-macos.img` | 1073741824 | f5f4c6de3d61bed5b8337c2c964199c76e87445370c271a9a53ce99a9f301dd7 | ESP, default `macos` (daily use) |
| `persistent/gpt-head.bin` | 24576 | 8c3ab20f60226441096d4c61ea2671db605b4347163cd556e4080135eaab450e | LUN 0 LBA 0-5, new primary GPT (100 bytes differ from new-primary.bin: gpt-diff.txt) |
| `persistent/gpt-tail.bin` | 20480 | 39da467b3c6f99100583c5a0f42350a1d3c8e014be508f1fc53941414e7aa543 | LUN 0 LBA 124552187-124552191, new backup GPT |
| `ram/boot-piano-macos-ram-A-bundled.img` | 203726848 | c7f40f62500e36180a43883a79554f0a8b58037d18f91f1254e36e4d70b5a11a | dev RAM image with that FD (K27_ARGS, reset 45 s): `ram-precedence` |
| `ram-dump/boot-piano-macos-ram-A-bundled.img` | 203726848 | 0b129dfa8eda049b5210a572ad09eeea119f47979852d7988c01f5c1d2474b33 | the loop's dump image with that FD (reset 1 s, data-persist=0) |

ESP inputs: KC 415bbea57f0f6699… (8 native kexts), ADT bafbdaac91f0118f… (vmm-present 1), trust cache 2b87b2241090c905…, seed
cb50ceac16394c9f… (seed identity 469ed4401f5b5241…, 3145728 pages, store window 3145825 blocks). ESP partition GUID
3F8B0988-D851-5539-AE47-6E53C621D288.

ESP profile `gpu` (built 07:56 from a copy of the main checkout's 07:44 build, the one that showed the login screen on the A830 at
07:45: KC 68fd4487e36bff02… with PianoA830, ADT f441d8b108478d24… vmm-present 0, Turnip-staged trust cache 97fb617d9c274035… and
seed df5579ddb4a1d9ec… (seed identity aced5bf9794b42f3…), `ESP_UTC=1794354270`):

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `persistent/esp-gpu-diag.img` | 1073741824 | 97fecadfb84cc91ff5d64c6c7d99e9906de907e3c593d03c7cb80734716a5b18 | default `macos-diag` (session 1, RAM tests) |
| `persistent/esp-gpu-macos.img` | 1073741824 | 1120f7d86ce688f9e122f863f59f71e50a5865e17227fa999824e2d331970615 | default `macos` (session 3, `esp-final`) |
| `ram-precedence/boot-piano-macos-ram-A-bundled.img` | 203726848 | 7f8c2d6194d8c8c11f005572d107de6dbb495122ff14638c4e8557458faa4846 | `ram-precedence`'s dev image: patched FD, base inputs, reset 45 s, data-persist=0 (cannot reset the installed store) |

ESP v3 (`docs/persistent-boot.md` §11; built 2026-11-12 in an agent worktree, `--utc 1794427214`; **OFFLINE_BUILD_NOT_DEVICE_TESTED**,
not installed). The seed is the store's base, pinned from the installed `esp-daily2-macos` (`e0acb375…`) with
`tooling/persist/base-seed.py` (`docs/data-store.md` §9):

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `persistent/esp-daily3-macos.img` | 1073741824 | f6f7bb53658b3fd621d6dc5563bae6b1da2884613eb1b99a5767cbb484105309 | daily profile, default `macos`, `piano-boot-guard=180`, `--layer out/layer-v3` |
| `k27/kc-k27-native.bin` | 92782592 | 557420c421c42dce0bf3dc3beed655453a867995eb454a5152365293f86f39e2 | k27 0064, the 23 kexts of `configs/k27-native-kexts.txt` |
| `adt/piano-k27.adt` | 15432 | 1532b37e251640e5eb24e66505e6ccf7259d6a49df4f83bee35a3103876a0c6f | vmm-present 0 |
| `base/8f3331104e03c970/scratch-data.img` | 124665984 | 23a5ec59fc4c4c467e3dc6227cdf37ca291b5a48a270d08137ae4755535f6944 | the base: seed identity 8f3331104e03c970… (the installed store's) |
| `base/8f3331104e03c970/kernel.macho.trustcache` | 446880 | cd4aa536a546437007c708c8408f4ae0dd1734fb3dffec06b1d52d9a4c743e4c | the base's trust cache, 18611 CDHashes in 5 modules |
| `layer-v3/kernel.macho.trustcache` | 447004 | 607c60efd5565a90d4357b05949af8528547ccd97a5a84ac3230db13a322d213 | the base's + 1 module: Turnip 0006 `5efbe639…`, pianousb-shell `83876bc9…`, piano-rotated `c401d51b…`, piano-torch `f386f217…` |
| `layer-v3/userland-update.tar` | 41082880 | 5f48c12572e390d18cec5d6b9bf173b8765c56e5fdfae08a854c914ac4d5133d | the system layer (12 files, 6 units); `apply-update.sh` 240cd52b… |

The Turnip bundle built from a fresh worktree is byte for byte main's: `NativeAdrenoMetal` d4ffaf27…, `libvulkan_freedreno.dylib`
8c6958ba… (patch 0006), `Info.plist` 9595a4d2… (`docs/data-store.md` §9.4).


## Independent host build, 2026-11-20

| Local artifact | SHA-256 |
| --- | --- |
| XNU source snapshot | `119dc3f35273084c1629d2fc7744442fb11b0c47638d340c17e7e38d2ee41576` |
| Build inputs and recipes archive | `f687af31008c76d57978a0712e7c6ec8f3c08dd60acbda5deef2ffbf02437c1d` |
| First linked measurement kernel with binary symbol sets | `9471d79293ff8fb9e66c8fb79bc852f42719747ac7addee1f67749193bfda0c0` |
| Measurement kernel reproduced twice with fixed object mtimes | `d827848fe3a905d068b521e298dcd70a3bcc03988c753bdbf0a74001b76fd2ba` |

The kernel is a host sizing artifact. The mac17j layout check failed. [Measurements and scope](../docs/results-2026-11-20-independent-k27.md).

The Apple clang object checkpoint archive SHA-256 is `3c04ed4434e30a079fd604872334c63d4d4d846229b7078f296e7b679c42e09b`. [Mac object verification](../docs/results-2026-11-20-mac-k27-objects.md).

## Mac native kext objects, 2026-11-20

| Local artifact | SHA-256 |
| --- | --- |
| PianoBacklight.o | `b38bcf5384aaa595cad11ab90fcf594c9844569c2aa2b69f976c1267b73ec634` |
| NativeKextGlue.o (shared by the three kexts) | `0c8a17d0da036f256a89657e9e41841d2f86014ad57427431c27408329b2e68a` |
| DpuFlip.o | `49c6c1ff1382245fa3690ce7a8220652cff109b58bd3aaec29d4e87b1986f9e0` |
| DpuSlices.o | `da2aaf95fe53c73c30c886885e15d46da520a4e6ba78950a21a692fd64060fb6` |
| PianoDpu.o | `d3495c3ae5ef61e6ae424ceecf9c8f0bb9abc1475a625027b4c27bc45f1a0576` |
| NativeAES.o | `04df3b94746f41bfe08607833bf4721d53073018d1bc8ade40a2f5a19d64bccf` |

All objects have subtype `0xc0000002`. [Build evidence](../docs/results-2026-11-20-mac-native-drivers.md).

| Local artifact | SHA-256 |
| --- | --- |
| Mac external archive build inputs | `7488a65a0fc7637bf5905011bfb8e5bdac6fb56e8e8596ac5a0aea6faaf6fb12` |
| Mac positioned kernel (28,026,624 B) | `25a417668cbba250ee0d055935ef0b2da1381f7224237fe1aa089cff607e6d31` |
| 26-descriptor KC preflight log | `3c31d03862c731fe42e74532f5fbb08dc64cbc9c5362132c7e58873af6bee84c` |

The Mac kernel and KC preflight have host evidence in the [dated result](../docs/results-2026-11-20-mac-k27-kc-preflight.md).

The 2026-11-21 BDS console diagnostic FD SHA-256 is `daf8a0d5bd2ee8ecf274fa426f787a51450f2403433c9759180d8bc5ceb139bd`. The temporary RAM boot container SHA-256 is `5640d89d7bfe7b53cb5f0011c299e56455910878876856dd37ce2e16b3489724`. Host verification passed. Tablet screen output is pending.

The follow-up USB diagnostic FD SHA-256 is `970c7ae888c319323ec7d2d66f01f5d82e618f8bcc8d8344167dac71cec387f2`; its RAM boot image SHA-256 is `12802a1c97e75aa473090e3012b8c79592b880454da649c5e990d0a0e598135f`. [Tablet result](../docs/results-2026-11-21-bds-usb.md).

The generated FAT16 diagnostic container SHA-256 is `708d0e79ffa8adae5227eae5dbdff27121da4fa7e9530db31f71dd5153570468`. [Packaging and tablet result](../docs/results-2026-11-21-fat16-packaging-replay.md).

## Historical fips4b inventory (2026-11-21)

See [the image inventory](../docs/results-2026-11-21-fips4b-inventory.md) for the macOS RAM image and its provenance limits. The paired UEFI image SHA-256 is c5b513b5ed5b3f154110b330f932991310fcaefcc8989853d0a1d22d65053c6e. The manifest SHA-256 is 92e1459df7560e55c3b292b20098f913d6c5f181b354f0d0cef0c38719bdb363.

- 2026-11-21 NativeUfs probe 2 host KC, `readonly-inspect.kc` (135806976 bytes), SHA-256 `80da9440d3ec0f610dc3721d10f4fc36cad72c88e14a00f09f79cdc73165d18d`.

- 2026-11-21 probe 2 mailbox RAM candidate, boot-piano-macos-ram-inspect-mailbox.img (185733120 bytes), SHA-256 56c84e6547c1b21a18854a8acc754f050c1a1cbb6595977899b3d6c94e61a536.

- Probe 2 mailbox verifier log: `/tmp/piano-inspect-relink.BlbwS0/verify.log`; SHA-256 `649d7e15522fdae4bfadb8ec3b39a5d0e95d0a8d820b21f00578e18ebf21187f`.

- 2026-11-21 4 KiB F2FS mkfs log, `/tmp/piano-f2fs-loop.c99i5s/mkfs.log` SHA-256 `2ff21545b367c68cfe4ee2453031aaa5f22abe19f25493295889b6273ff1ed83`; dry-run fsck log `/tmp/piano-f2fs-loop.c99i5s/fsck.log` SHA-256 `8128dbcc3085fa8289f8dd95a27112f9afbcf991ff696ea24fb52d8275e9aed3`.

- 2026-11-21 firmware dispatch timing candidate, `out/boot-piano-darwin-lookup-auto2.img`, SHA-256 `36d8406c0afc5c7b7d6bcf0872a2dec559d3d7df9962953eb13802c8a936d11b`. Host verified that the kernel and DTB sections match lookup-auto8, the boot header ID was recomputed, and the only live FAT file difference is the menu timeout (8 to 2 seconds). [Hardware observation](../docs/results-2026-11-21-darwin-lookup-auto2.md).

- Gunyah watchdog status diagnostic, `out/boot-piano-watchdog-status.img` (13,766,656 bytes), SHA-256 `0843d0bb05caceb9c2e2a534eb43631a145688489bdd336ee13148135fb04adb`. Linked FD SHA-256 `e603a803e6951e59c559d82d0fa8db6e8de393c2f92943bf4bbc49367cd7a9ae`. Host verified the Android v2 header ID and byte equality outside the FD and ID fields against the action-only lookup image. Tablet run pending.

- Gunyah watchdog expiry diagnostic, `out/boot-piano-watchdog-expiry.img` (13,766,656 bytes), SHA-256 `09a30114856cb3712158577292bfc3056e294c8194818ccd33f7adc7c4542e46`. Linked FD SHA-256 `83a7b411dfc553afc2964fd9eeee12246796b382177954797cde84d10072576d`. Android v2 ID and FD-only payload difference verified. See [tablet result](../docs/results-2026-11-21-uefi-watchdog-expiry.md).

- Post-ExitBootServices watchdog RAM diagnostic, `out/boot-piano-watchdog-post-ebs.img` (13,766,656 bytes), SHA-256 `6709d0fd6b4569f03e62146cd6d21ebae2b94645a15ee932e8ec0c92bf1a2183`. Linked FD SHA-256 `2ed78a1f52b147ac32e5259aa6e8bf992031a320fc5fa0040bb41d24949ccc82`. Build log `UbuntuPiano:/tmp/piano-post-ebs.mIk1NZN0/build-retry.log`. See [tablet result](../docs/results-2026-11-21-watchdog-post-ebs.md).

- DarwinBoot watchdog stop FFS (host build only), `UbuntuPiano:/tmp/darwinboot-post-ebs.ffs`, SHA-256 `6563739a80454379e850bc9fa5d08bc01fff23c408902e75e338cb9badfbf034`.

- Combined DarwinBoot watchdog RAM image, out/boot-piano-darwinboot-watchdog-stop.img, SHA-256 1adc49c0a613beb7775f4276978cfa55528e911cff02211d72e5b085e36a9e4c. FD SHA-256 31f490b6e1f4589f5d6657f18128822ab1ea01340b0b370ec37a14577cdd0ce3.

- DarwinBoot witness RAM image, out/boot-piano-darwinboot-witness.img, SHA-256 a74a9e605283aa68c6f5cecf6e1e1fd624e0a1c767774ee302fde868a3f945aa. See [tablet result](../docs/results-2026-11-21-darwinboot-witness.md).
- DarwinBoot witness FD replay, UbuntuPiano build cache `Build/pianoPkg/DEBUG_CLANGPDB/FV/SILICIUM_UEFI.fd`, SHA-256 `5506f1aa4035013108ddbebf0ae620e06a1118864ee5fcca0744f8677ce8f304`. [Host comparison](../docs/results-2026-11-21-darwinboot-build-replay.md).

- DarwinBoot EBS mailbox diagnostic FD SHA-256 `777b2cedd454fc7f65a1ad77c11d7dc473044d18f5ec4cc0405b16958307d102`. `out/boot-piano-darwinboot-mailbox.img` SHA-256 `978d5a787b1bbcc44ff33d0471fef54947a8f96b8c0a20c8f8df3cba895db42f`. [Host result](../docs/results-2026-11-21-darwinboot-mailbox.md).

- No-poll watchdog control, `out/boot-piano-witness-watchdog-gate-no-poll.img` (185,733,120 bytes), SHA-256 `4a03fb5d42d97340272b2653cb5fece3d8b9c65742db30b02b478b6efc2d8a74`. [Host result](../docs/results-2026-11-22-watchdog-no-poll-control.md).

- Watchdog-enter no-poll image, `out/boot-piano-watchdog-enter-no-poll.img`, SHA-256 `1c4feecd143e8c990e42dc022a32100094917a05570efd825429faddba33d90a`. The DEBUG CLANGPDB build log is `UbuntuPiano:/tmp/piano-watchdog-enter.hf3u5UqC/build.log`.

- SHA-256 HMAC-final RAM candidate, `out/no-demura-control/boot-piano-sha2final.img` (185,733,120 bytes), SHA-256 `F77C8F83538A4FEEF6D1F8893B9274415F6855BF4C1783A11F4A3A07F7D504F4`; packed KC SHA-256 `0ABF77FBFA77B493EFA26DDF75509F32DD391418F572C94262D20E7E5C6E9489`. Tablet run reached phase 62 after `bootseed_init()` and returned unattended to HyperOS A. [Tablet result](../docs/results-2026-11-22-sha2final-live.md).

- DRBG direct-call boundary image, `out/no-demura-control/boot-piano-drbgdirect.img`, SHA-256 `4370DAE75112483447491DBFB1BF808287078792B89C6FCA1D505FC531B7549B`. Tablet run stopped at phase 232, before the first DRBG `update()` call, and returned unattended to HyperOS A. See [tablet result](../docs/results-2026-11-22-drbg-sha256-live.md).

- DRBG update boundary image, `out/no-demura-control/boot-piano-drbgupdate.img`, SHA-256 `0471C9E3203CAF47CCEDDCEB7ED47E87358ED89D99DE2A2408169B6987A02C72`; Android boot v2 ID `79969940eeda7b7180524743c66031cb3851ae90`. Tablet run stopped at phase 236, at the first loop entry inside `update()`, and returned unattended to HyperOS A.

- SHA-256 HMAC DRBG RAM candidate, `out/no-demura-control/boot-piano-drbgsha256.img` (185,733,120 bytes), SHA-256 `19C094B7179F0C493E887DA33679E2D50960ACC46E8E378E0AEF2D9D8ABEEA51`; packed KC SHA-256 `e6ed0bd7f8554f0f55583a651ebd0c72a890d45d7fdae505b5461fb675a3525a`; kernel SHA-256 `85299f0310e4b8ca093e5f2db3e2e4a4d018780a0d77509ac536d0efd0484371`; `cchmac_init.o` SHA-256 `ba36b8bc1d458f488053de672deeeda433bd4f08b934eb4aa5b3c91d4415b6c1`. Tablet run reached phase 13 before `machine_startup()` and returned unattended to completed HyperOS A. [Tablet result](../docs/results-2026-11-22-drbg-sha256-live.md).

- paclr53 UFS root backstop image, `out/no-demura-control/boot-piano-paclr53-ufsroot3.img` (185,733,120 bytes), SHA-256 `e8d21614f587eba4c488453467d31f35ff9b74027943be63104c426dab0b93e7`. Same payload as `fc9cfa24…` (kernel `4efc1dea…`, trustcache `002db2e6…`, ADT `4e904d90…`) with `piano-reset-after=180 piano-reset-to=bootloader piano-boot-guard=150` added. Not yet run. See [host note](../docs/results-2026-11-23-paclr53-ufsroot-backstop.md).

- reset-timer control image, `out/no-demura-control/boot-piano-paclr53-timercheck.img` (185,733,120 bytes), SHA-256 `678f6729f9d2e6c8a9c59d58158cd99aa0ab7624b19de74da2553487fdca26f4`. Same paclr53 payload as the rooted image with the short fips4 argument line, `native-ufs-probe=2` and `piano-reset-after=20 piano-reset-to=bootloader`. Built, to be run: the tablet was off USB. See [probe result](../docs/results-2026-11-23-paclr53-probe11-probe2-noreturn.md).

- short-argument root image, `out/no-demura-control/boot-piano-paclr53-rootshort.img` (185,733,120 bytes), SHA-256 `a324ebe1e17b8aa7b219757f844934bd229b10890aa7cc96eaf9abb12089c46f`. The timercheck line with `native-ufs-root=1 native-ufs-root-part=linux_rootfs native-ufs-diagnostics=1` and `piano-reset-after=20`. Built, to be run. See [probe result](../docs/results-2026-11-23-paclr53-probe11-probe2-noreturn.md).
- Both short-argument images above were run on device `7ccdd855` on 2026-11-23. Each returned the fastboot serial at 80.1 s with no manual power cycle and HyperOS reached `boot_completed=1`; the console shows `piano-reset-after: reset at 20 s, Gunyah watchdog armed (32 s bite)` and no `20 s reached` line, so the 32 s Gunyah bite returned them. The root image stopped after `NativeUfs: DMA attempt 1` without any `DMA virt=` line. See [watchdog return](../docs/results-2026-11-23-paclr53-watchdog-return.md).

## Native UFS RAM-boot probes (2026-11-23)

Built on the Mac from the pinned k27 tree (/private/tmp/piano-k27-independent.zbovHflG) with the NativeUfs object
rebuilt from package/NativeUfs; each was astboot boot only and returned to HyperOS unattended. See
`docs/results-2026-11-23-native-ufs-root-window.md`.

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `out/no-demura-control/boot-piano-ufs17mark.img` | 185733120 | 0c197b68af2a0d22f84a4c537ab268c797cfbdd726d7d23498a555b2b5beadf2 | ring instrumentation; NOP did not report |
| `out/no-demura-control/boot-piano-ufs18mark.img` | 185733120 | fcc19758c3802986dcf3af1938f5ee9adcde2ebddce20cee97f41f88d26ba78c | NOP and query complete |
| `out/no-demura-control/boot-piano-ufs19mark.img` | 185733120 | e0aa46c73cdefe1ea6adff28566999e98c111da1eb0c09d9f5d06b5af740f1fd | SCSI wake completes, IOSleep stops |
| `out/no-demura-control/boot-piano-ufs20mark.img` | 185733120 | c9615fe1b13a2c6c392670b73e5c25ca484ba71802d221f3d4b4fe288594ad2f | IODelay spin still stops |
| `out/no-demura-control/boot-piano-ufs21mark.img` | 185733120 | 503c3151616c0bf58f4684d4886c5060c0019c08a50dcb306777e6ec7d830611 | cntvct spin; root windows published |

## Device-layout ESP (2026-11-24, offline)

- `esp-device.img` on the Mac at `~/Codex/k273-esp/out/esp-device.img`, 1,073,741,824 bytes, SHA-256 `68c28df15bcf55a589441df37e9c5fd94614e2771c437e955f190e3eb0aab898`, built twice byte-identically with a fixed `--utc`. FAT hidden sectors 124,289,792; record `~/Codex/k273-esp/out/esp-device.json` says `OFFLINE_BUILD_NOT_DEVICE_TESTED`. Inputs: `piano-ufs264.kc` (`529265c7…`), `paclr53.adt` (`4e904d90…`), `kernel.macho.trustcache.3mod` (`9d225ea3…`), the retained 24 GiB first-install seed (file `48dbc08d…`, seed identity `7e9bd39b…`; see [record audit](../docs/results-2026-11-25-esp-record-audit.md)), and the two pinned firmware files. Host geometry test: `tooling/persist/test-esp-geometry.py`.
| `out/persistent/boot-piano-macos-persistent-v5-ufs.img` | 100663296 | 5de858b8157e9572f9f44ad9648c87d669d6a53e5aecb50630df34d0b080f19c | slot A boot: v4 BootShim+DTB with FD `394c5c78` (UFSDxe, `config: volume`, 13 GiB window), AVB signed; RAM trial pending |

## Mac-built FD and v6 boot image (2026-11-25)

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `out/persistent/piano-uefi-mac-full.fd` | 3145728 | 3fcc84291a42275cd8feffc5c00192af1e2717660c1385e6d6964e1122db7037 | full `build-fd.sh` output on the Mac: UFSDxe plus patched UniXNU and DarwinBoot |
| `out/persistent/piano-uefi-mac-built.fd` | 3145728 | b835ccd19a2476c64d4bbec5eba7165e2e0c08ca3e07e11bfcc1d0c803deed5a | superseded inner-only build, no patched UniXNU or DarwinBoot |
| `out/persistent-v6-macfd/boot.img` | 100663296 | 946adfe02aa166e8c76e59bbf60a76c8e41396c980bb04a5aeb7b5c8d9c06ac3 | v5 container with the Mac FD, AVB signed; not yet run |

See [Mac FD build](../docs/results-2026-11-25-mac-fd-build.md).

## acceptNewMedia probe RAM image (2026-11-25)

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `out/k27-acceptprobe/piano-ufs265.kc` | 147095552 | 05d8ccb53c61c7185f11f025fb8f698eccc342a50a455ccd1d40644077e1c89d | ufs264 KC with 0xA0-0xA6 probes in `acceptNewMedia`; 0xA4 replays through a trampoline; 0xA7/0xA8 hold the instantiate and attach return values |
| `out/k27-acceptprobe/boot-piano-ufs265-probe.img` | 185733120 | 86b534f29c528058a85e4ae8660be07f860cfe1ce12d9ab62efac6f683cea5f7 | v2 RAM image carrying that KC, boot id `6d766e67`; `fastboot boot` only, not run yet |

See [the probe result](../docs/results-2026-11-25-acceptnewmedia-probe.md).
## startMatching probe RAM image (2026-11-25)

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `out/k27-smprobe/piano-ufs266.kc` | 147095552 | 9f276dff4a35ef6ed89ffd2c8a535d3742ed4f843623b744f310c8fa68aca64b | ufs264 KC with 0xB0-0xB7 probes across `IOService::startMatching`: entry, before/after `doServiceMatch`, loop condition, before/after `thread_block`, loop exit and final return |
| `out/k27-smprobe/boot-piano-ufs266-smprobe.img` | 185733120 | a56f132dc2f3f5e89bbd09f90252c6e630d6f977427a2f9e16267830119e43fe | v2 RAM image carrying that KC, boot id `a79d3a17`; `fastboot boot` only, not run yet |

See [the probe result](../docs/results-2026-11-25-startmatching-probe.md). The
runner is `tooling/native/run-ufs266-smprobe.ps1`.

## Upstream root-publication driver built from source (2026-11-25)

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `out/native-kexts/NativeUfs-upstream/NativeUfs.o` | 190208 | e595a1433cea088265be16cd2b309fe7833f82f4971ca5ecad153acc11ee839c | `package/NativeUfs/NativeUfs.cpp` (the upstream publication sequence) compiled by the retained k27 recipe in WSL UbuntuPiano |
| `out/upstream-pub-20261125/piano-ufs269.kc` | 135806976 | dafd48f127783c3348439457a76f7bb5a2daa1c3d298a49a398391ebf9426ab1 | macOS 27.3 kernel collection: the Apple base and the 25 other native drivers of the last booted source-built collection, plus that driver |
| `out/upstream-pub-20261125/boot-piano-ufs269.img` | 185733120 | c6fc5b7aafff87b06341a06f065aa013c9cee441bd905175ed6d04a2e8f32ec5 | v2 RAM image carrying that collection (boot id `a870ecc5…`, ramdisk round-trip hash equals the collection); `fastboot boot` only, **built, to be run**: the tablet's ABL download path still refuses every RAM image |

Built by `tooling/native/build-ufs269-upstream-pub.sh`; run it with `tooling/native/run-ufs269pub.ps1`.
See [the build result](../docs/results-2026-11-25-upstream-publication-build.md).

## Combined boot_a with the pre-UEFI selector (2026-11-26)

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `out/selector/selector.bin` | 10912 | b4130d111f0b001167fa3a084795fcdc5f54b20e2853d5fd5b2c14e082f99ecd | pre-UEFI boot target selector (firmware/selector), the Android-boot + UEFI chain's first stage |
| `out/switch/boot-a-combined-20261126.img` | 40853504 | ad24e08d025982a64e4e5a73cd1d8b158ce8cc7eaaceeb0129cc691aa24f46e8 | unsigned combined boot_a: stock 3.0.309 Android boot + selector at 0x23c0000 + macOS UEFI payload at 0x23d0000 (pack-selector.py) |
| `out/switch/boot-a-combined-20261126-signed.img` | 100663296 | 375478f6c64110a952d44ca57b7c166f3c391729aafef351351a148390d8bed5 | the combined boot_a signed with this host's AVB key (piano-boot-v4-local.pem), stock 3.0.309 props and rollback 1788220800 from the .avb.json beside it |
| `out/switch/boot-a-probe-android-20261126.img` | 40853504 | 84cc4af63743aa00d2b3dc590cd81353be0018f45089f73babe5968f26a9d56a | unsigned probe variant: the selector forced to hand off to Android, to prove the selector runs before either payload |
| `out/switch/boot-a-probe-android-20261126-signed.img` | 100663296 | 8e8669ba44df25460d5f9222ddc758bc2aa3abd72792a7afe7934a7d95fbf859 | the probe variant signed the same way |

`tooling/switch/pack-selector.py` packs them, `tooling/bootimg/sign-on-remote.sh` with `SIGN_HOST=local` signs them, and the host
tests in `tooling/switch/run-tests.sh` pass on this host (19,705 boot-flag codec checks, the selector binary checks, the packer
against the unit's own stock boot image, 14 `bootflag.sh` checks, the FD patch check).

Two cautions carried with these files. The host key's AVB SHA-1 digest is `aae7ce67...` while the device's stock boot_a
carries `f5151930...`, so these images verify under `--check-signed` but are not accepted by Android's dm-verity chain on a
persistent write: they are `fastboot boot` candidates only until the stock key is in reach. And the probe selector is a
thought-proof build only: with its forced Android handoff the compiler removes the PSCI and `dc civac` sequences, so two of
the selector's binary checks fail on purpose. It is never a candidate for a persistent write; the selector of record is the
`b4130d11...` binary above.

Both were run on the tablet as `fastboot boot`, and neither wrote to disk. `logs/selector-20261126-022452-…`: the probe image went
out in 3.3 s and a freshly booted HyperOS `OS3.0.309.0.WPYCNXM` reported `boot_completed=1` 11 s later, so the selector really does
run ahead of both payloads. `logs/selector-20261126-024000-…`: the combined image reached the macOS side and enumerated as the
`piano-uefi` fastboot device 6.1 s after the boot command, which is the fail-safe of a macOS boot set with no SDAM request (this
unit's flag is still the factory empty value). ABL's preflight read right in both runs (`product piano`, `current-slot a`,
`successful yes`, `unbootable no`, `retry-count 6`) and `tooling/native/ensure-hyperos.ps1` brought the tablet back to completed
HyperOS with the slot state untouched. One shape rule came out of the second run: the UEFI load of a combined image has to be the
persistent one (`out/persistent/boot-piano-macos-persistent-v4-avb.img`), because `pack-selector.py` hands the UEFI payload only the
FDT, so a RAM image that keeps its macOS payload inside its own Android ramdisk is invisible to the selector. See
[the run result](../docs/results-2026-11-26-selector-first-runs.md).

## 2026-11-26 - the k27 native kernel built on this host, and the inputs it needed

Built on the desk Mac (macOS 27.2.1 `26B131`, Xcode 27.2 `27B52`, Homebrew prefix `/opt/homebrew`) from
`tooling/ci/k27-kernel.sh` at upstream `d70c16ce`, with `K27_DIR=~/Codex/k27-tree` (public k27 tree, tree id
`544f9468b660...`), `LD_CLASSIC=~/bin/ld-classic` (ld64-957.1 from Apple's public Command Line Tools 26.6 dmg) and
`KDK_DMG` from dortania/KdkSupportPkg `26C5035r`. Evidence and the provenance check:
[results-2026-11-26-mac-build-host-unblocked.md](../docs/results-2026-11-26-mac-build-host-unblocked.md). Status of the
kernel: **BUILT_ON_SECOND_HOST, NOT YET BOOTED ON THE TABLET**. It is an input to the KC, not a boot image.

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `out/kernel-k27-native.macho` (clean build) | 27557496 | 12d3088acce0b2c375066d94dd60264766c9d6cb978f5cd03e062a1c81dcc3be | k27 native variant, xnu-12377.121.6 + series 0001-0066, plain kernel Mach-O, `__thread_starts` present |
| `out/kernel-k27-native.macho` (earlier second pass of the same day) | 27557496 | c896e2032bd35218fc57dba0081cd2db575244c64d35978d656864768ae7552f | same sources; differs only because the linker generates a fresh `LC_UUID` per link |
| `out/x12377/fakeroot/usr/local/lib/kernel/libfirehose_kernel.a` | - | a6ad6d76591a20730cb8d748b362a08a8d6d8228076b648594deba3c0169042f | built from libdispatch `701f4d1a` (`src/firehose/firehose_buffer.c`), arm64e, the archive the kernel links |
| `Kernel_Debug_Kit_27.2_build_26C5035r.dmg` (not stored; fetched from the public KdkSupportPkg release) | 1258400759 | 529ba51a476e1f22c34bda3b3eff357b70bf19a6869d4542c66201cbf2eaa8ff | the KDK whose headers `stage_kdk` stages; only headers are kept, nothing of it is linked |

`K27_TREE_TOP=0066` is the configured baseline series; 0067-0075 are applied to the 27.3 clone by
`tooling/k273/prepare-k27-tree.sh`, so `out/k27/kernel-k27-0066-native.macho` is the name that tool measures.


## 2026-11-26 - the root images this unit can be written with, and the ESP each one fits

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `out/inputs/k273/root/root.img` (the desk Mac) | 20936916992 | e682bd1f9b9c24744b535743cb7f1278be41c310640e744288057826f5e2165b | the 27.3 line's root image (SHNGROOT manifest + the unchanged 26C5035r OS container + our SystemOS window). Its recorded `root.json` write plan is the **reference unit's** (`linux_data` at 71789568) and must not be followed here |
| `out/piano-stock-root-26C5035r.img` (this machine, 2026-11-22) | 17547919360 | db3629e5da012ce76e64c0f42739ada9541ed8cca5adaab32256fc9b64b34ef7 | the stock-window SHNGROOT v2 root (4 windows, self-declared size equal to the file), verified block by block against the archived public anchors on 2026-11-21; the one that fits this unit's `linux_rootfs` without eating its tail reserve |
| `out/persistent/esp-device.img` (installed 2026-11-24 23:23) | 1073741824 | 68c28df15bcf55a589441df37e9c5fd94614e2771c437e955f190e3eb0aab898 | the installed ESP. Its menu is now the authority on the layout: default entry `macos`, `native-ufs-root-part=linux_rootfs`, `data-store-part=linux_data`, `data-store-lba=117735999`, `data-persist=2`. Its collection carries a retained kernel (`Darwin Kernel Version 25.5.0 ... root:ios-obj`), **not** one built here |

The write plan for this unit is generated, not copied: `tooling/persist/unit_profile.py --lun0 HEAD --lun4 HEAD --image-bytes
17547919360 --esp out/persistent/esp-device.img --json out/unit-profile/piano-7ccdd855-root-on-rootfs.json` -> root at
`linux_rootfs` first block 102269696, 4284160 blocks, last 106553855, 958720 blocks free, tail reserve untouched, Data store on
`linux_data` untouched. See [results-2026-11-26-root-image-and-esp-line.md](../docs/results-2026-11-26-root-image-and-esp-line.md).
## 2026-11-26 - the verified-root RAM images (27.3, this unit)

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `out/ram-verified/boot-piano-macos-ram-A-bundled.img` (Mac), `out/k273-ram-verified/boot-...-A-bundled.img` | 160735232 | 83109f8c07054611f43fc52250c719264fa09a860858b3af6a867e361 | first verified-root assembly: the policies linked as a pre-assembled object. Ran: dies `Kernel data abort` at `NativeUfs: stage policy selection` (the `.quad` pointers arrive as plain rebases). Do not reuse |
| `out/ram-verified/boot-piano-macos-ram-A-bundled.img` (Mac), `out/k273-ram-verified2/boot-piano-macos-ram-A-bundled.img` | 160735232 | 2ffa854c6a441e468b30642cc14347286b32c5ac327d6ea082b8b02ba973ef0c | the same image with the policies compiled from `out/root-policy-src/root-policies.cpp` (`make-root-policy-source.py`). Ran 2026-11-26 20:12: both windows published from signed policies, root mounted, `init (pid 1)` up, SystemOS cryptex mounted; panics `offline scratch Data mount failed: 2` (no Data store on this unit) |
| `out/ram-verified/boot-piano-uefi-ram-A-bundled.img` | 11837440 | eb570025859ee90f3b3fb96d3b41414ceda5bf34747a9e94a1ad6dca57e1d128 | the M1 half of both images above (unchanged between them) |
| `out/ram-verified-store/boot-piano-macos-ram-A-bundled.img` (Mac), `out/k273-ram-verified-store/boot-piano-macos-ram-A-bundled.img` | 160735232 | c00039100df40233b75fbecfe647386308c1282f59ec13e45596f93216daf3ea | `2ffa854c` plus `data-persist=2 data-store-part=linux_data data-store-lba=117735999` under `PIANO_UNIT_PROFILE` for this unit (`tooling/k27/build-verified-store.sh`). Ran 2026-11-26 20:48: the store was created and bound (`state 3 fresh`, `window at LBA 117735999, store new, bound to it`), the Data volume is still not found (`offline scratch Data mount failed: 2`) |

Evidence: `logs/native-runs/ram-k273-verified2-20261126-201206/` and
`logs/native-runs/ram-k273-verifiedstore-20261126-204807/` (run.log + the 7 MiB pstore dump), decoded with
`tooling/native/xnu-log.py decode`. Read [results-2026-11-26-k273-verified-root-owner-cache.md](../docs/results-2026-11-26-k273-verified-root-owner-cache.md)
and [results-2026-11-26-k273-data-store-on-this-unit.md](../docs/results-2026-11-26-k273-data-store-on-this-unit.md).
                                                                                                                           
## 2026-11-27 - the shimmed SystemOS root, signed with a fresh owner key

| File | Bytes | SHA-256 | What |
|---|---|---|---|
| `out/root-shim/piano-shim-root-26C5035r.img` (Windows), `out/root-shim/root.img` (Mac) | 21100494848 | 9e4ef50579b3ee5d443431d76434360ee9b0b02e8dbe443d3422e98532a78356 | the root this unit needs: the unchanged 26C5035r OS window (40d8282e) over the SystemOS window rebuilt by `tooling/k273/make-systemos.sh`, whose `/sbin` carries the k27 tree's `fsck` and `mount` shims, so launchd's `mount-phase-1` (`mount -P N`) is answered instead of falling through to a `mount` that is not there. SHNGROOT **version 2**: 2 windows + 2 objects (`OS.vroot`, `SystemOS.vroot`), manifest `c16d365e01e5c9d7bce1a8f42063086f50c215dd2e6b893e44291899f1087aa2`. Assembled independently on both hosts and byte-identical. Write plan: `linux_rootfs` 4 KiB LBAs 102269696..107421183 (5151488 blocks), 91392 blocks of the partition unused; ESP and Data store window untouched. **Not written yet** (host firewall, see the result file) |
| `out/root-shim/systemos.img` (Mac: `out/inputs/k273/root/systemos.img`) | 6442450944 | 1947ac49e4c86186856a6b233c5b690fd0e21c98beb7571825c67b519952dcc3 | that SystemOS window on its own (volume UUID `A8D7C405-7BF1-4ACA-94D0-5DE65E3A7D2B`, made 2026-11-26 06:17). Attached read-only and listed: `/sbin/fsck` 17 B, `/sbin/mount` 358 B, `/sbin/mount.real` 206992 B |
| `out/root-shim/OS.vroot`, `out/root-shim/SystemOS.vroot` | 113229824, 50331648 | f10b77a0b2f0475c296a66c69ec3c1d26598dbca3e6b09751a0b1cc31af533b0, 3721e1d9298490296aeff14fda252d601de5940a4aae5a0392a68357cb842fb2 | the VerifiedRoot block tables of the two windows. The OS table reproduces the value recorded for the stock root on 2026-11-21, which is the check that the window bytes and the tool agree |
| Mac `out/root-policies-shim/{OS,SystemOS}/` | - | anchor sha256 `9cfab48d11b63c91a9c16a1972d31b45bfc657afbbd151a8c81ad7513799f419` | both windows signed by one fresh owner key (`make-root-policies.py --tree out/vr-shim`); the private key lives only under that tree's `build/verified-root-host/keys` and is never committed. 3538432 + 1572864 blocks verified by the VerifiedRoot C provider |
| `out/k273-ram-8748-shim/boot-piano-macos-ram-A-bundled.img` (Mac: `out/ram-verified-8748-shim/`) | 159686656 | 6001bc1c06559e1f1434631c8824dedb744e3c47511da1b7b8b67399a449c70b | `out/build-verified-8748.sh` (the run that opened the owner Data store) with `K273_INPUTS=out/inputs/k273-shim` and the policies above, so NativeUfs is compiled against anchor `9cfab48d` and the ADT asks for SystemOS `A8D7C405`. UEFI half unchanged (`eb570025`). Not booted yet |

Built, to be run: none of these has been on the tablet. Read
[results-2026-11-27-shim-systemos-root-assembled.md](../docs/results-2026-11-27-shim-systemos-root-assembled.md).

## 2026-11-27 (later) - the root above is on the medium

`out/root-shim/piano-shim-root-26C5035r.img` (`9e4ef505…`) occupies `linux_rootfs` blocks 0..5151487
(LUN 0 4 KiB LBAs 102269696..107421183). The tablet hashed the whole 21,100,494,848-byte span back after the write and got
the image's own digest, caches dropped; the bytes it replaced had first been proved equal to the host's held copy
(`db3629e5…`), and the 867,328 blocks the image newly takes read zero. GPT, ESP, `boot_a`, `vendor_boot_a`, `init_boot_a`,
`boot_b` re-read unchanged. Read
[results-2026-11-27-shim-root-written-verified.md](../docs/results-2026-11-27-shim-root-written-verified.md).

## 2026-11-27 (later) - the first frame on this unit

`out/k273-ram-8748-sm/boot-piano-macos-ram-A-bundled.img`
(`f27f7debb95610f34098dc4984a592a5258ccacec5a66f06b35deb779cee8c18`, Mac `out/ram-verified-8748-sm/`) is the verified shim-root
RAM image with Core Animation's `CA_DISABLE_FRAMEBUFFER_COMPRESSION` set for WindowServer, so the software compositor is
handed BGRA instead of `'&BGA'`. Run `logs/native-runs/ram-k273-fbc-20261127-153912/`: WindowServer's first swap took the
screen at 154386 ms, the panel reads back `BGRA`, one WindowServer abort (`prepare_layers_roi` backdrop assertion) and one
relaunch that survived to the 420 s self-reset; every swap is black. Read
[results-2026-11-27-soft-metal-first-frame-backdrop-assert.md](../docs/results-2026-11-27-soft-metal-first-frame-backdrop-assert.md).

## 2026-11-27 (later) - the same image with Reduce transparency staged root:wheel

`out/k273-ram-8748-sm/boot-piano-macos-ram-A-bundled.img`
(`05a94b5c0a75317d9ea0715af24652d648a74fbdabab49b148a51b4481f0fd86`, Mac `out/ram-verified-8748-sm/`) is the image above plus the
Accessibility preference written into the seed as `root:wheel` in five domains (`PIANO_REDUCE_TRANSPARENCY=files`). Run
`logs/native-runs/ram-k273-rt-20261127-163542/`: the backdrop assertion is unchanged, the first swap lands at 147.5 s, every frame
is black. Read
[results-2026-11-27-reduce-transparency-files-still-asserts.md](../docs/results-2026-11-27-reduce-transparency-files-still-asserts.md).

## 2026-11-27 (later) - the A830 Vulkan driver, built here

`out/turnip-a830/build/src/freedreno/vulkan/libvulkan_freedreno.dylib` on the Mac build host
(17,770,312 bytes, `6eeb3d2dffa4f7f709cc976235f2f71d3459b89c2bcc0527fa296b762cd069ac`, Mach-O arm64e) is Turnip for the native
A830 kernel ABI, built by `tooling/metal/build-turnip-a830.sh` against a work tree reconstructed from public inputs
(`Droid-VM/mesa cecc0e96` + `Droid-VM/UniXNU 527b8b7a3119`'s `patches/mesa` + the k27 tree's `patches/mesa-macos`, ordered by
unblock-count, then this repository's own 15 patches). Built, to be run: never on the tablet. Read
[results-2026-11-27-turnip-a830-built-on-this-mac.md](../docs/results-2026-11-27-turnip-a830-built-on-this-mac.md).

## 2026-11-27 (later still) - the Metal bridge, built on this Mac

`out/metal/bridge/libnative_metal_bridge.a` on the Mac build host (`/Users/zhangqi/Codex/k27-tree/out/metal/bridge/`,
223,067,976 bytes, `83c29eafb4abc729556d1e07659f2f2eb035e579a4cd3406ede876fcafdb709f`) is the Rust bridge the Metal plugin links:
`drivers/NativeMetal/bridge/NativeMetalBridge.rs` over `steelbrain/metal2vulkan 624bab3918de5b978e1101517abca2b4fa426565`,
arm64e-apple-darwin (tier 3, nightly 2026-11-25 `6c709eb42` with `-Zbuild-std`, pauthtest ABI,
`-Zpointer-authentication=-init-fini`), fat LTO, built by `tooling/metal/build-metal-bridge-macos-host.py` in 7m08s. It is *not*
the VM's prebuilt `81d46fae51ee...` and was never checked against it: same recipe, different host and patch line, so
`build-turnip-a830.sh` prints its "not the bridge this was checked with" note by design. Built, to be run: never on the tablet.
Inputs and their verification:
[results-2026-11-27-metal-bridge-inputs-pinned-to-one-line.md](../docs/results-2026-11-27-metal-bridge-inputs-pinned-to-one-line.md).


## 2026-11-27 (late) - Turnip rebuilt with the bridge's Mesa half, and the plugin bundle the pinned tree builds here

`out/turnip-a830/build/src/freedreno/vulkan/libvulkan_freedreno.dylib` on the Mac build host (17,770,472 bytes,
`c360c30dbc0b32bed7e025e797259bb020129fdaac5b63e87158af442e39e639`, Mach-O arm64e) is the Turnip above rebuilt with
`tooling/metal/turnip-a830/mesa/0016-turnip-render-mode-for-attachment-memory.patch`, which supersedes
`6eeb3d2dffa4f7f709cc976235f2f71d3459b89c2bcc0527fa296b762cd069ac`. Built, to be run: never on the tablet.

`/out/metal/plugin/NativeAdrenoMetal.bundle/Contents/MacOS/` (`` = `/Users/zhangqi/Codex/k27-tree`), built by the pinned tree's own
`build-metal-plugin-piano.sh` with our bridge and this Turnip: `NativeAdrenoMetal` 23,174,448 bytes
`65563e6a90623d2be7edfb0ee2a0c3f22a21d0ba31a062f1d3ad6fa627163711` (arm64e, ad hoc) and `libvulkan_freedreno.dylib` 17,667,328 bytes
`ffae67cb0a238df81d322d739942da38766c6541616f57392ae82a68da8f607d`. This is the upstream-parity bundle - it does not carry this repository's
frontend patches, which are what `build-turnip-a830.sh` adds; `frontend/0002` is retired on this frontend and the other ten apply. Built,
to be run: never on the tablet. Read
[results-2026-11-27-frontend-patches-on-fb063de.md](../docs/results-2026-11-27-frontend-patches-on-fb063de.md).


## 2026-11-27 (night) - the first RAM image whose Metal device is the real Adreno 830

`out/ram-verified-8748-a830/boot-piano-macos-ram-A-bundled.img` on the Mac build host (203,726,848 bytes,
`da9bb4595cfc8f903e58b52f81d5f6114a5e16205ba266fd0d1f1bf575c2dff8`; UEFI wrapper `eb570025859ee90f3b3fb96d3b41414ceda5bf34747a9e94a1ad6dca57e1d128`),
built by `out/build-a830-8748.sh`: the verified 27.3 assembly (kernel `d921655f…`, KC `03e6501e…`) with PianoA830 linked, the gen80000
firmware embedded from `PIANO_GPU_FW` (four pins), and `NativeAdrenoMetal.bundle` - the plugin built here from our bridge, our Turnip and the ten
frontend patches (`e749f767d1a8c3ef81289887c258f66c4dead025`, 23,337,264 bytes, staged at `/Library/GPUBundles/` with its dylib's CDHash in the
trust cache). Its command line is 882 bytes with `piano-gpu=2 piano-gpu-delay=20` on it and needs no ADT split; the GPU arguments pushed the
line past the under-1000 budget with `-v`, so the recipe runs `PIANO_FAST_BOOT=1` (docs/boot-time.md: no `-v`, no `droidvm-disable-jobs`, which
nothing in the native KC reads; the console still mirrors into the pstore mailbox). `verify-ram-images.py` passes every container check; its
payload listing needs `mdir` (mtools), which neither host has, so that one check is not run. First boot: `logs/native-runs/ram-k273-a830-20261127-193736`.


## 2026-11-27 (evening) - the desktop run's image, and the DPU variant that follows it

`boot-piano-macos-ram-A-bundled.img` `65f41bea525c8c3a56a16b19484fd081451fd9be1f8a286f8a1272875d880772` (203,726,848 bytes, UEFI wrapper
`eb570025859ee90f3b3fb96d3b41414ceda5bf34747a9e94a1ad6dca57e1d128`) is the boot where WindowServer, loginwindow, MenuBarAgent,
NotificationCenter and iconservicesagent each hold `device Adreno (TM) 830` and PianoA830 reports `submitted=23 completed=23`: the first
desktop session on this unit driven by the real GPU. It is `out/ram-verified-8748-a830/boot-piano-macos-ram-A-bundled.img` on the Mac as built
at 19:57, and the same bytes survive on the Windows host at `out/k273-ram-a830/boot-piano-macos-ram-A-bundled.img` (re-verified 20:21:30),
because `out/build-a830-8748.sh` ends in `rm -rf` + `cp` and its 20:18 run replaced the Mac copy with:

`df6bea7c52cac80823abf1703c47e2dbbbd322b233da9ea41e289e44736650c2` (203,726,848 bytes, same wrapper `eb570025...`, same kernel `d921655f...`) -
the same recipe plus `piano-dpu=2 piano-dpu-flip=4`, i.e. PianoDpu serving with each swap flipped (dpu.md 4, native-gop-display.md 5a), which is
what the black panel in `logs/native-runs/ram-k273-a830b-20261127-195858` calls for. Kept on Windows at `out/k273-ram-a830-dpu/`. Read
[results-2026-11-27-a830-real-gpu-black-panel.md](../docs/results-2026-11-27-a830-real-gpu-black-panel.md).


## 2026-11-27 (night) - the shell/Data/still image, and what came off the cable

`boot-piano-macos-ram-A-bundled.img` `dc54552255da0eae50ba5768c5767549d4dbd882ebd44925f2c375b28b29113f` (205,824,000 bytes, UEFI
wrapper `eb570025859ee90f3b3fb96d3b41414ceda5bf34747a9e94a1ad6dca57e1d128`, kernel `d921655f...`, DTB `50636eff...`) is
`tooling/k273/recipes/a830-shot.sh` on the Mac and `out/k273-ram-a830-shot/boot-piano-macos-ram-A-bundled.img` on the Windows host
(re-verified 21:49:52). It is the A830 line above plus `piano-usb-shell=1 native-gop-display-shot=1`, `data-store-replace=1`,
`piano-reset-after=900` and a 999-byte command line, on a Data seed whose identity is `bb6dd1c365a6a827` - the seed that
`stage.py --seed-install-root` installed `pianousb-shell` and `gop-shot` into as `root:wheel`, because this seed has no boot job.
Boot: `logs/native-runs/ram-k273-a830shot-20261127-215044`; read
[results-2026-11-27-shell-data-and-panel-still.md](../docs/results-2026-11-27-shell-data-and-panel-still.md).

Files taken off the tablet through the user pipe, byte for byte (size and sha256 checked after reassembling base64 in 12 KiB
pieces; 48 KiB pieces arrived short, so the smaller size is what the tool asks for until the burst limit is measured):

- `shot320.png` 113,893 bytes `2f5f062b0736c81718e35b12c1e6aa9b0b5a55d4d7a9ca6ad382edf3c1c69fc8` - `sips -Z 320` on the tablet of
  `gop-shot`'s `/private/tmp/shot.png` (8,714,178 bytes, `source=boot format=BGRA layout=8-bit`): menu bar, wallpaper, Dock, and a
  notification at the top right. Windows: `out/shot320-b1.png`.
- `diag.txt` 1,120 bytes `d1a5a66c133795d81753f7c5177548666970f62d3be374915ab650eac86d509d` - `sw_vers`, `hw.model`,
  `machdep.piano_data_io`, `mount`, `ls -l /Library/LaunchDaemons`, `ps ax | wc -l`, `pmset -g batt`, `ifconfig -l`.
  Windows: `out/diag-b1.txt`.
- Left on the tablet's Data for the read-boot: `/private/var/db/piano-persist.txt` (holding `piano-20261127-a830shot`) and
  `/private/tmp/{shot.png,shot320.png,diag.txt}`.

Same seed, second boot (store resumed, `state 2`): boot image `boot-piano-macos-ram-A-bundled.img` 205,824,000 bytes
`0e3447ed3fa6c0f35f11b2d0aa3edd4bcea1050ee5b8d556ac7398ff4865af2f` (Windows `out/k273-ram-a830-shot2/`, Mac
`out/ram-verified-8748-a830-shot/`). Read back over the user pipe: `/private/var/db/piano-persist.txt` =
`piano-20261127-a830shot`, 24 bytes, written by the boot before. `gop-shot` reported `source=flip format=#BGA layout=8-bit`.
Left on the store for the next read-back: `/private/var/db/piano-persist2.txt` (`boot2-20261127-222644`) and
`/private/var/db/piano-persist.d/{nested.txt,blob.bin,blob.sha}` with `blob.bin` 1,048,576 bytes
`b3bfdacf44bb15ea8d223f9d93e9acc847c78c35c2dd30e357582492dafd2e21`.

## Locked persistent pair of this unit's k273 line (2026-11-28, built twice with `cmp` identical)

- `esp-7ccdd855-k273.img` 1,073,741,824 bytes `5626a41110f5477b0d3b5a8a36742d24f5989e22195d6a92743e412128379ce6` - the ESP this
  unit's own installed ESP (`esp-device.img` `68c28df1...`) carried its `macos` entry byte for byte through
  `tooling/k273/build-k273-esp.py`, with tonight's kernel collection, ADT, trust cache and seed swapped in; store bound to
  `linux_data` LBA 117735999-124027647 of seed `bb6dd1c365a6a827` (the store that resumed across three reboots); default `macos`,
  968-byte line, `piano-reset-after=240 piano-reset-to=bootloader` on both macOS entries, `piano-usb-shell=1` in and
  `piano-usb-hid` out. Record `out/persistent/esp-7ccdd855-k273.json`; Windows and Mac each hold a copy of both.
- `boot-piano-macos-persistent-v5.img` 3,301,376 bytes `b267c758d0659c9975d71bd06549d4800ee98ad2390c8b8092c4648b075077bd` -
  BootShim + `out/fd/piano-uefi-A-bundled.fd` + `out/inputs/piano-boot.dtb`, the kernel field of `out/ram/build-A-bundled.json`
  (the FD and DTB that ran on the glass all night), no ramdisk, no signature.
- `boot-piano-macos-persistent-v5-padded.img` 100,663,296 bytes `8a4fd34ab2a5d761847504e22d98393d91493a0ed31f83ca5c1dcbf910b3734b` -
  the container above zero-padded to the boot_a partition by `tooling/persist/pad-boot-image.py`, recorded by
  `out/persistent/boot-v5-padded.json` under `padded` (never under `signed`). This is the unsigned route of WRITE-PLAN.md's
  "Slot A boot triplet write": no AVB seal, accepted only with `--allow-unsigned-boot`, and the tablet's stock boot_a
  (`7c444a2d...`) is backed up and hash-verified in `out/backup-20261125/`.

Touch on this unit, owner-confirmed on the glass: reversed Y on `c0c1e2af...` (no flip), both axes correct on `98fefcac...`
(`PIANO_TOUCH_INVERT_Y=1` stamped at build, console `orientation: flip X 0, Y 1`).

## 2026-11-28 - the ul1/ul2/ul3 ESPs, the sealed v6 boot, and the store seed that is installed now

- `esp-7ccdd855-k273-ul1.img` 1,073,741,824 bytes `67b0bad52cf1f17d68eada2feff32cecc1e2d3c7a97ce4f12c56cb2cf2e08de8` - first ESP of this trio; its `macos` line asked for
  `data-store-replace=bb6dd1c3`, which `NativeRamBlock` silently ignores (it wants `1` or `0x<8 hex>`), so this booted
  `state 7 kept / Data volatile`. Kept as evidence of the bug, not for flashing.
- `esp-7ccdd855-k273-ul2.img` 1,073,741,824 bytes `c80592784b9c2c3fe624c87145f69a1cad8616cc0912eeac73b980ffb276a9bf` - same trio with the replace spelled correctly; this is the ESP
  that created the installed store (`state 3 fresh`, seed `b2583ea5`), and whose Desktop marker survived a hard reset.
- `esp-7ccdd855-k273-ul3.img` 1,073,741,824 bytes
  `28592e9d94abe57e78ed999fc4c07f214f8b1624a2835f20050d6fdef3b6723a` - **installed now**. `macos` entry 936 bytes,
  entries `macos` / `macos-diag` / `fastboot`, default `macos`, seed `b2583ea5`, no `data-store-replace`, no `piano-reset-to`
  (the latter is what kept parking every restart in ABL fastboot - see `docs/boot-guard.md` lines 70 and 105),
  `piano-usb-hid=1 piano-usb-shell=1 piano-boot-guard=180 data-persist=2 data-store-lba=117735999
  native-ufs-root-part=linux_rootfs`. Flashed in session `out/persistent/session-k273-ul1-20261128`, log
  `logs/session-flash-ul3-20261128-050915.log`, `done`; lineage in `out/persistent/installed.json`.
- staged userland seed `scratch-data.img` 145,506,592 bytes `a1d64f60cc052bb4e86ed8842d29728ed6ddfcd2daaba0f97ef2e43cbc0fd787`
  (26 units / 50 files, identity `b2583ea517732505b716600572ec8382ae832d0b239cc7971e1b52c280492a0f`, 6,291,456 pages,
  272 extents) - the seed the installed store resumes against, so keep it; the kernel it was built with is
  `d4892e26d367f003c297632acee1e0840b01e1eff5b579dae581ba1b1a25c427`, ADT `7e28304aedaa72d627c70be6f634f4074437a7d35e98aaefa4f6bb71c72a71c6`,
  trust cache `12c24bc46451b5354318594d87b0dcff269f263bd62257a98d643074079e1081`.
- `boot-piano-macos-persistent-v6-sealed.img` 100,663,296 bytes `df6d5a18f27054e69a394810e2b4d3452818d428cbed8795ea0b11641c5b1f30` - **written to `boot_a` now**, the
  DarwinBoot-sealed v6 whose FD binds 13312 MiB. The unsigned v5 pair (`8f0a83f7...` padded) stays flashable as a fallback.

Rollback sets on `E:/project/UniXNU-xiaomipad8pro/retained/backups`: `persistent-boot-20261128-010938-fe5vsrzx` holds the stock Android `boot_a`
(`7c444a2d...`, the Android side of the switch), `...-035946-ssie59ep` the ul1 boot_a, `...-041947-b699qgi7` the ul2 boot_a
plus `k273-store-header.img` `e36018d4...` (the old `bb6dd1c3` store header, should a store rollback ever be wanted).

## 2026-11-28 ul12 - the timed hard-reset ESP (run on the tablet, then reverted)

- `esp-7ccdd855-k273-ul12.img` 1,073,741,824 bytes `ba5e055020eb9f4af27d659177e0d631c04b528adcfcdbc8c0ea7d2b19ccfc50` -
  `build-k273-esp.py --base esp-7ccdd855-k273-ul11.json --entry macos --root-part linux_rootfs --arg piano-reset-after=900`:
  the ul11 trio (payload byte for byte, seed `b2583ea5`, store bound to `linux_data` LBA 117735999) with the default `macos` line
  694 -> 716 bytes. Flashed in `logs/session-flash-ul12c-20261128-145039.log` (`WRITE ... -> /dev/sda37`, read back
  `ba5e055020eb9f4a` by both `/dev/sda37` and `/dev/sda`); two hard PSCI SYSTEM_RESETs at exactly boot+900 s, then the tablet
  was parked in ABL fastboot by Android's A/B retry budget and the ESP was reverted to ul11. Evidence
  [results-2026-11-28-ul12-timed-hard-reset-and-the-ab-retry-budget.md](../docs/results-2026-11-28-ul12-timed-hard-reset-and-the-ab-retry-budget.md).

## 2026-11-28 piano-play-probe - the playback / single-frame probe for the VPU decode verdict

- `piano-play-probe` (from `tooling/native/piano-play-probe.m`) 57,120 bytes
  `0b1fd14e92611b9dca74bec669dcf20714fe497661fc2238e3d53397b03196d1` - built on `mac-lan` (Xcode SDK MacOSX27.2,
  `clang -arch arm64 -mmacosx-version-min=14.0 -fobjc-arc`, AppKit/AVFoundation/CoreMedia/CoreVideo/IOSurface, ad-hoc
  `codesign -s -`). Ran on the tablet as `/tmp/probe2` (same SHA-256 after the `mac-lan:8123` + `curl` transfer, since
  `scp` from this Windows host silently no-ops). Input clip `/tmp/clip.mp4` 1,019,562 bytes
  `4e7107b03189ad90086302db8b91c086fab4407e286fac97297a179e0ad70001` (avc1 1920x1080, 30 s).
  Evidence [results-2026-11-28-avc1-playback-on-our-own-vt-decoder.md](../docs/results-2026-11-28-avc1-playback-on-our-own-vt-decoder.md).

## 2026-11-28 ul13 / ul14 - the PMIC RTC calendar on the daily ESP (ul14 is the daily ESP now)

- `esp-7ccdd855-k273-ul13.img` 1,073,741,824 bytes `82203354c6c4b613922878ec2cc3896139e3d6ee40e27e2b19e35fa60b701707` -
  the ul11 trio (payload byte for byte, seed `b2583ea5`, store on `linux_data` LBA 117735999) with
  `--arg piano-rtc=1 --arg piano-rtc-offset=1776516615` on the `macos` entry (694-byte entry line unchanged, the pair rides the
  ADT tail). Flashed in `logs/session-flash-ul13b-20261128-175843.log` (`done rc=0`). Measured boot epoch 3.4 s slow: the offset
  had been paired against a `kern.boottime` that a previous `timed` correction had already moved.
- `esp-7ccdd855-k273-ul14.img` 1,073,741,824 bytes `252d25696db55071b07a4787a48874d36fc0df76ca639171ed03612e09d51f4d` -
  the same build with only that number changed to `1776516618`, i.e. **the daily ESP**. Flashed in
  `logs/session-flash-ul14b-20261128-182737.log` (`done rc=0`), device-side read back
  `252d25696db55071b07a...`. First console RTC read `18:36:36.901 count=19345580 cal=10:36:38 UTC` against a reference-clock
  wall time of 1795862198.1 = **0.1 s** error. That is the calendar readout only: the next cold boot (19:01:18) still reported
  `kern.boottime` 1795585949, so the kernel epoch is not on the RTC yet - see section 6 of the evidence file. Rollback target
  stays ul11 `44de650a17c6de8e8e784a0db005dc25db72662183239cfb86986b3105147b38`.
- `tooling/native/rtc-stamp.ps1` - stamps millisecond arrival times on every `PianoPower: ... rtc:` line and reopens the port
  across a reset; this is what made the offset measurable (the host Windows clock runs 2.0 s behind `mac-lan`).
  Evidence [results-2026-11-28-rtc-offset-on-the-installed-esp.md](../docs/results-2026-11-28-rtc-offset-on-the-installed-esp.md).


- `esp-mac-trial.img` 1,073,741,824 bytes `42eae0f9893f50ad5839e6cedc4fb58930cc617549240b05e69743acfb74e5e5` - the daily ul14 ESP rebuilt on
  the configured Mac (`ssh mac-lan`, Homebrew GNU mtools 4.0.50, CPython 3.15.2) from the same `esp-7ccdd855-k273-ul11.img` base and the same
  arguments: `files[]` and all 27 other record sections equal to `esp-7ccdd855-k273-ul14.json`, a second build on the same Mac byte for byte
  this image, the image hash differing only in FAT cluster layout and the OEM name. Flashed as the daily ESP in
  `logs/session-flash-macesp-20261128-204919.log` (`done`, device-side read back `42eae0f9893f50ad58…`), booted at 20:54:32 and reached
  `piano-boot-guard: healthy after 180 s, restart reason normal` with `Data store state 2 (resumed)` - the first Mac-built image on the tablet. Evidence
  [results-2026-11-28-esp-packaging-moved-to-the-mac.md](../docs/results-2026-11-28-esp-packaging-moved-to-the-mac.md).

## 2026-11-29 凌晨的候选（离线打好，等实机）

- `out/persistent/boot-a-combined-ul18-sealed.img` 100663296 B SHA-256 `624535ffcbb689403b296dffe7866f5834d41364040feb0a069bc329ae6e9cd2`
  —— selector `a93b1fa8...` + Android `7c444a2d...` + UEFI 载荷（FD `cd43d327...`）；`--check-signed --unsigned` 通过。
- `out/persistent/esp-7ccdd855-k273-ul19.img` 1073741824 B SHA-256 `5cde1759b34bbbfe117d0a455b15df6ba6a3cd7b9719bef917c1dfd13940b6d9`
  —— `build-k273-esp.py --switcher`，三个 boot-flag 动作进菜单，`piano-bootflag-write=1` 在 ADT 尾巴。
- 装机 FD `cd43d32783abd8656a71ca32c93222af1bd1aff86f3587127c6a97f4db2941f9` 已含 0003 的三个菜单动作
  （只缺 `piano-efi-map-audit` 取证标记，属内存归属审计那条线）。
  [实机前的这一轮](../docs/results-2026-11-29-the-installed-fd-already-carries-the-menu-and-the-switcher-esp-is-built.md) ·
  [写计划](../docs/write-plan-2026-11-29-selector-boot-a-and-switcher-esp.md)
- `out/persistent/esp-7ccdd855-k273-ul21-reset.img` 1073741824 B SHA-256 `3bf80f9c9d261656ed798636039ea6432aaf1f7a94547ca53df2e65d95a21577`
  —— ul20-flip + `piano-reset-after=900`；2026-11-29 09:03 装机，09:22:17 到点硬复位后 ABL 自动回 macOS（[实机记录](../docs/results-2026-11-29-the-hard-reset-comes-back-on-its-own.md)）。
- `out/persistent/ul22-ps.img` 1073741824 B SHA-256 `558fecebf3303a16eb4c6be93a479340751f2389df4eb04684148aca6d2616fb`
  —— ul20-flip 全部参数 + `piano-power-ps=1`（补 `AppleSmartBattery`，让 `pmset` 报电量），装载行仍 694 B，RAM 窗口 13310 MiB。

## 2026-11-29 中午起的装机集与触摸方向候选

- `out/persistent/ul23-pon.img` 1073741824 B SHA-256 `affd1dabbdd6813aeb6d7470851529abbdea82d5d23777296ef2c5a08f40f1ea`
  —— ul22-ps 全部参数 + `piano-pon-history=1`（PON 原因自证，冷启动那条判据靠它）；10:34 装机，`out/persistent/installed.json`。
  三次冷启动、两轮双向切换、硬复位自回都在它上面过（[结果](../docs/results-2026-11-29-three-cold-boots-a-second-switch-round-and-the-brightness-ladder.md)）。
- `out/persistent/ul24-touch.img` 1073741824 B SHA-256 `d26867a22f1830bd2be2cec5e02f0ed5f8d45cc0f5e518b59a32a8a7c7c49d21`
  —— ul23 全部参数 + `piano-touch-flip=0`（这台 BOE 在原生 macOS 这条路上 Y 要正向；`piano-touch-flip` 压过构建里的
  `PIANO_TOUCH_INVERT_Y=1`）。ADT 尾巴带这条，`kernel.macho` `d4892e26...`、trust cache `12c24bc4...`、seed `a1d64f60...`
  与 ul23 逐字节相同，Data 存储口不变（`linux_data` LBA 117735999、seed `b2583ea517732505`）；在 mac `~/Codex/piano-esp` 构，scp 过来 SHA 相同。

## 2026-11-29 下午(3) 的装机集：ul25-quiet

- `out/persistent/ul25-quiet.img` 1073741824 B SHA-256 `372a4f5b4c78eb99ca4db0606dc73bf3ea24b866b10545a7819aa2a80424bc96`
  —— ul23-pon 全部参数 + `piano-touch-flip=2` + `piano-wifi-l8status=600000` + `piano-thermal-adc-s=30`（split 的 tail 640 B）。
  在 mac `~/Codex/piano-esp` 从 `ul23-pon.json` 出图，`--root-part linux_rootfs --expect-store-lba 117735999`，
  并且必须带 `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json`（不带就用参考机的 `DATA_LAST=124552186`，
  算出 `data-store-lba=117998394`，会把 Data 窗口盖到 ESP 上）。scp 到本机后 SHA 相同。
  14:44 只写 ESP（`maint-boot map backup esp-final check maint-exit`，备份集 `persistent-boot-20261129-143825-jqf0c4jr`），
  `boot_a` 仍是 `df6d5a18f27054e69a394810e2b4d3452818d428cbed8795ea0b11641c5b1f30`，回读 `ok ESP = ul25-quiet.img`。
- 上面 ul24 那条写的"这台 BOE 在原生 macOS 这条路上 Y 要正向"是错的，作废：这台机器的正解是 Y 翻，
  串口同时打 `this unit's Y reversed by the build (PIANO_TOUCH_INVERT_Y=1)` 与 `flip X 0, Y 1 (piano-touch-flip; panel BOE by gpio100)`。
  判据与前后测量见 [结果](../docs/results-2026-11-29-the-install-set-is-ul25-quiet-and-the-console-was-eating-the-cpu.md)。

## 2026-11-29 下午(4) 的装机集：ul26-shot（面板抓取口），ul27-snap 备着未刷

- `out/persistent/ul26-shot.img` 1073741824 B SHA-256 `17fa24a1aea711431c71361cd6e686a300ec884d1b4876b831b26f3d01ad541c`
  —— ul25-quiet 全部参数 + `native-gop-display-shot=1`（进 ADT 尾，`macos` 条目仍 694 B 逐字节不变，`line_bytes` 没涨）。
  在 mac `~/Codex/piano-esp` 从 `ul25-quiet.json` 出图，`--root-part linux_rootfs --expect-store-part linux_data --expect-store-lba 117735999`，
  带 `PIANO_UNIT_PROFILE=/Users/zhangqi/Codex/piano-unit/piano-7ccdd855-shim.json`。15:40 只写 ESP，备份集
  `persistent-boot-20261129-153347-cgjkazeq`，`boot_a` 仍 `df6d5a18…`，写完 `slot-retry-count:a` 6、`slot-successful:a` yes，
  15:40:31 起来后桌面 58 个标记 md5 全读回。**这是当前装机集。**
- `out/persistent/ul27-snap.img` 1073741824 B SHA-256 `d192ae7a80f0e6410342a9b427dcf14e0cfe1c2f0bff5aa4a1666439166f63ce`
  —— ul26-shot + `piano-dpu-snapshot=1`（`machdep.piano_dpu_snapshot`，以及 `gop-shot` 被拒时的 `EBUSY reason=` 诊断）。已 scp 到本机，**未刷**。
- 面板抓取（不是产物，是判据）：`logs/shots/w1.png` 8584805 B `source=flip format=&BGA`，是真·面板内容（锁屏＋航拍壁纸）；
  `logs/shots/t1.png` 89711 B `source=boot format=BGRA` 是 DPU 目标回到 boot 帧缓冲时的全黑帧（底部中间一个启动进度点）。
  静止连拍 6 张逐字节相同。见 [结果](../docs/results-2026-11-29-the-panel-was-capturable-and-the-display-goes-dark-every-30-s.md)。

## 2026-11-29 下午(5) 的装机集：ul28-gpu（`piano-thermal-adc-s` 改回 5，GPU 脱离硬顶）

- `out/persistent/ul28-gpu.img` 1073741824 B SHA-256 `ca663eb663ca9f98ff9954c45792a1fa63d2802e96eb9044dbd869d52c9e5f13`
  —— `tooling/k273/build-k273-esp.py --base out/persistent/ul27-snap.json --entry macos --arg piano-thermal-adc-s=5`，
  `macos` 条目 694 B 逐字节不变，`--root-part linux_rootfs --expect-store-part linux_data --expect-store-lba 117735999 --split`，
  带 `PIANO_UNIT_PROFILE=/Users/zhangqi/Codex/piano-unit/piano-7ccdd855-shim.json`（不带它按参考机算出 `data-store-lba=117998394`，直接拒）。
  17:00 只写 ESP，备份集 `persistent-boot-20261129-165322-mwbul1_x`，`boot_a` 仍 `df6d5a18…`，pre marker `b925488c…` 跨启动逐字节读回，
  Data seed `b2583ea5…` 不变，首启 `machdep.piano_gpu_state` 的 `cap` 从 1 回到 13（`cap_mhz=1050`，`why=demand`）。**这是当前装机集**。
  见 [结果](../docs/results-2026-11-29-the-thermal-adc-period-was-holding-the-gpu-at-160-mhz.md)。

## 2026-11-29 晚上(8) 的装机集：ul29-smp（命令行多一个 `smp=1`，八个 CPU 上线）

- `out/persistent/ul29-smp.img` 1073741824 B SHA-256 `8d2bba25ce1634c99feeb31913f05790763358b1268aa63c975306c2180f48be`
  —— `build-k273-esp.py --base out/persistent/ul28-gpu.json --entry macos --name ul29-smp --root-part linux_rootfs --split
  --expect-store-part linux_data --expect-store-lba 117735999 --expect-seed b2583ea5 --arg smp=1`；
  `macos` 条目只差这一个词（694→700 B，31 参数），四个 payload 与基线逐字节相同，种子 `b2583ea517732505`，`macos-diag` 748 B 仍在。
- 写入：`maint-session.py map backup boot-a esp-final check maint-exit --boot-image boot-piano-macos-persistent-v6-sealed.img
  --esp ul29-smp.img --esp-final ul29-smp.img --allow-unsigned-boot --new-backup`，21:09:42 exit=0。
  前置是一趟 Android 启动把 `slot-successful:a` 从 `no` 写回 `yes`（否则维护镜像 `Load Error`）。
- 板上读出：`hw.activecpu/logicalcpu/physicalcpu=8`、`machdep.cpu.core_count/thread_count=8`、cpu1..cpu7 `state=running`；
  一个 spinner 1.592 s、八个 3.459 s；boot+2/+3 min `load 8.87/4.69`；`ul28-pre`、`ul28-cold1/2/3`、`ul28-sw1/2-macos`、`ul29-pre`
  全部逐字节读回；DPU `mode: live 120 Hz`；GPU `cap=13 cap_mhz=1050`。见 [结果](../docs/results-2026-11-29-the-smp-knob-was-renamed-and-smp-1-brought-all-eight-cpus-up.md)。


## 2026-11-29 晚上(11) 的装机集：ul30-audio9（命令行把 `piano-audio` 从 8 改成 9，功放上限 160→231）

- `out/persistent/ul30-audio9.img` 1073741824 B SHA-256 `d87195f02b5ae7542c7cce86d7826386f90e78a8c2722796085acdf287887657`
  —— 在 mac `~/Codex/piano-esp` 上 `PIANO_UNIT_PROFILE=$PWD/out/unit-profile/piano-7ccdd855-shim.json
  build-k273-esp.py --base out/persistent/ul28-gpu.json --entry macos --name ul30-audio9 --root-part linux_rootfs --split
  --expect-store-part linux_data --expect-store-lba 117735999 --expect-seed b2583ea5 --arg smp=1 --arg piano-audio=9`；
  `macos` 条目只差 8→9（仍 700 B、31 参数），四个 payload 与基线逐字节相同，种子 `b2583ea517732505`。
- 写入：`maint-session.py --new-backup map backup esp-final check`（`esp-write-round.ps1` 的第一次跑在 `esp-final` 之前
  被"没有构建记录"挡住，ESP 未被改动），22:52 exit=0；`maint-exit` 后 `fastboot reboot`。
- 板上读出：ESP 两条路径回读都是 `d87195f0…`；boot 22:53:08；`piano-audio-live` = `level 9: ...`；
  `piano-audio-levels` = `4 passed, 5 passed, 6 passed, 7 skipped`；`afplay Glass.aiff` 之后
  `machdep.piano_audio_ledger` `written=10`（`fill_before 2880→3600`、`want/got 480/480`）；
  `piano_audio_spk_state` 仍报没有 `spk-prot.bin` / `spk-re25.bin` 的 pin，故增益上限是 231（-9 dB）不是 243。见
  [结果](../docs/results-2026-11-29-the-quiet-speaker-was-boot-level-8-and-ul30-audio9-runs-level-9.md)。

## 2026-11-30 凌晨的装机集：ul31-touch0（`piano-touch-flip=0`）

- `out/persistent/ul31-touch0.img` 1073741824 B SHA-256 `a1cc246a2c76137c1374e25ccf68f741696d304e327ebde8cb3d1559664e4bcc`
  —— 在 mac `~/Codex/piano-esp` 上 `PIANO_UNIT_PROFILE=$PWD/out/unit-profile/piano-7ccdd855-shim.json
  build-k273-esp.py --base out/persistent/ul30-audio9.json --entry macos --name ul31-touch0 --root-part linux_rootfs --split
  --expect-store-part linux_data --expect-store-lba 117735999 --expect-seed b2583ea5 --arg piano-touch-flip=0`；
  可见入口行 700 B 与 ul30 逐字节同，ADT 尾巴 36 个词只差 `piano-touch-flip`（`2`→`0`，换词后落到尾巴末尾，kext 读合并行不看顺序），
  种子 `b2583ea517732505`、store `linux_data` LBA 117735999 不变。
- 为什么是 0：三次手感证据（11-27 构建常量 `PIANO_TOUCH_INVERT_Y=1` 时、11-29 早上装机集、11-30 在 ul30 上）都报"上下反、左右对"，
  而 `flip=0` 这一档从来没被手感实测否掉过——11-29 从 0 改回 2 是照构建常量推的，那次改动的日志里就写着"机主手感确认仍欠"。
- 写入：机子当时已经在 ABL（23:36 自复位），所以走 `esp-write-round.ps1 -FromAbl`（新加的开关，跳过"先上 macOS 写标记"两阶段），
  `maint-session --new-backup maint-boot map backup esp-final check maint-exit` **exit=0**（00:40:03→00:47:53），
  备份集 `retained\backups\persistent-boot-20261130-004138-6r5hs16n\`；A/B 元数据不动：写前写后都是 `retry 6` / `successful yes`。
- 板上读出：boot `00:48:19`；串口 `flip 0 (none)` + `orientation: flip X 0, Y 0 (piano-touch-flip; panel BOE by gpio100)`；
  Data 未动（`/Users/piano/Desktop` 92 个标记，`ul30-hard1.txt` `2c5e3b97dffd65f03d30fad486653071` 与记录一致，
  `ul30-cal-macos.txt` `c91db1202dddd10e37736ee07a284f46`）；`piano-boot-guard: armed; restart reason bootloader`。
- 还欠：机主摸玻璃的方向确认 + `tooling/native/touch-axis-probe.ps1` 两下点按的客观读数（点顶边/点底边各一次）。

## 2026-11-30 凌晨的装机集：ul32-120（补回批准过的 120 Hz 与 clean-skip）、ul33-touch192（触摸 SPI 19200 kHz）

- `out/persistent/ul32-120.img` 1073741824 B SHA-256 `785c2634e6c135c89e8012c020a1afe45fd3771a7bd76ee5469ecb499c7aa073`
  —— 同一 recipe，base `ul31-touch0.json`，`--arg piano-dpu-modes=120 --arg piano-dpu-clean-skip=1`；尾巴 36→38 个词，其余一字未动。
  写入 `maint-session ... --new-backup ... esp-final check maint-exit` **exit=0**（00:57:30→01:05:18），备份 `retained\backups\persistent-boot-20261130-005730-*`；
  写前在 macOS 写 `ul32-pre.txt` `8968275920c4edb50b1bba678261e8dc`，换 ESP 重启后原样读回；A/B `retry 6` / `successful yes` 前后一样。
  板上：boot `01:05:43`，串口 `mode: piano-dpu-modes=120` 与 `piano-dpu-clean-skip=1: strict WC policy`，快照 `skip 83 / passes 3 / underruns 0`；
  `piano-frametime --fps 120 --seconds 90` 实测 119.900 Hz、p50/p95/p99 8.333 ms、最长 18.41 ms、离网格 2、`gpu_errors 0`，WindowServer 73.7 %（ul31 同一发是 107.8 %）。见
  [结果](../docs/results-2026-11-30-the-daily-set-had-lost-its-120-hz-and-the-clean-skip.md)。
- `out/persistent/ul33-touch192.img` 1073741824 B SHA-256 `0d33d2964e5a8ee5e0dc10db0d0afe53c71ac5298a3f3ee880efd30f53c89c24`
  —— base `ul32-120.json`，`--arg piano-touch-khz=19200 --arg native-gop-display-night-shift=1`（触摸 SPI 9600→19200 治串口里近一半校验坏的帧；夜览是 v13.1y12u 日用里带的那条）。判据：串口 `19200 kHz`、`checksum ok >= 99 %`、快照 `dspp0/1 pcc en 1`。

## 2026-11-30 凌晨的装机集：ul34-wb（补上批准过的 M5 写回缓存）

- `out/persistent/ul34-wb.img` 1073741824 B SHA-256 `38c38b91e3718f5a8f1ccd5a7f54d6607bf164f0a6e9463509cd4c9f16b22e55`
  —— 同一 recipe，base `ul33-touch192.json` 的 macos 入口，`--arg data-store-write-back=1 --arg native-ufs-root-part=linux_rootfs --arg data-store-part=linux_data`
  （后两个是把 base 的 UFS 根与 store 显式写回，不是改动：种子 `b2583ea517732505`、`linux_data` 首 LBA 117735999、`data-persist=2` 一字未动）；
  可见入口行 700 B 与 ul33 同，尾巴 52 个词。阶段 0 日用参数闸门 PASS。
- 写入：`esp-write-round.ps1 -ESP ul34-wb.img`（01:36:43 起），`maint-session --new-backup maint-boot map backup esp-final check maint-exit` **exit=0**（01:44:43），
  `boot_a` 不动 `df6d5a18...`，A/B 写前写后都是 `retry 6` / `successful yes`；换盘前在 macOS 写的 `ul34-pre.txt` `d12f95d29958948b508e54c53a94145c` 重启后原样读回。
- 板上（boot 01:45:09）：`machdep.piano_data_io` `write_back=1 dirty=1 cached=13734 flushes=506 forced=0 errors=0`、
  `store_wr=13734/485747us store_sync=506/81702us store_max=10649us`；`machdep.piano_data_concurrent: 0`（M5-queue 仍关，单独一轮）。
  快照 `mode: live 120 Hz`、`clean passes 3 init 3 skip 68 failed 0`；`shot` 5,329,187 B。见
  [结果](../docs/results-2026-11-30-the-write-back-cache-went-into-the-install-set-and-reported-write-back-1.md)。
- 还欠：ul34 上的整条验收链（三次冷启动 / 两轮往返 / 跨写盘硬复位，日志 `logs/ul34x-suite.log`，标记前缀 `ul34x`）、夜览的 `pcc en`、触摸校验率、机主白天四项。

## 2026-11-30 凌晨的装机集：ul34c-nowb（把 M5 写回退回 opt-in），整套无人值守验收零失败

- `out/persistent/ul34c-nowb.img` 1073741824 B SHA-256 `f9dcf04e2b4f446d53340fc2825420f0753335277dec8c54b4e8684d7b36c731`
  —— 在 mac `~/Codex/piano-esp` 从 `ul34-wb.json` 出图，只 `--drop-arg data-store-write-back`，四个 payload 与 ul34-wb 逐字节相同，
  种子 `b2583ea517732505`、store `linux_data` LBA 117735999 不变。
- 写入：`esp-write-round.ps1 -ESP ul34c-nowb.img`（02:36:49 起），`maint-session --new-backup maint-boot map backup esp-final check maint-exit`
  **exit=0**（02:44:50），`boot_a` 不动 `df6d5a18...`；救援之后 A/B 是 `retry 6` / `successful no`，第一轮 Android 启动成功后自己回到
  `retry 6` / `successful yes`。首次启动 02:45:17，`ul34c-pre.txt` `a5664d73cc4270e2adc0df8ee40e3f2d` 读回。
- 板上：`machdep.piano_data_io` = `write_back=0`、`store_wr=14234/1869391us`、`store_sync=0/0us`、`state=2`。
- 验收：`tooling/native/overnight-suite.ps1 -Prefix ul34c -Board 192.168.31.98` → `suite done, failures=0`（02:53:08 → 03:18:55）：
  三次冷启动（shutdown / 控制台 reset / 经 ABL）都在 90/27/33 s 回来并报 `healthy after 180 s, restart reason normal`；
  两轮 macOS↔HyperOS 往返（HyperOS 侧 `OS3.0.309.0.WPYCNXM`、`slot_suffix=_a`、`/data` 挂载、标记写入校验）；
  跨写盘 PMIC 硬复位 62 s 回 macOS、`restart reason: 0`、复位前标记 `cabb545d7c73ae7249de8580eca9d7df` 原样读回。见
  [结果](../docs/results-2026-11-30-the-suite-passed-with-m5-write-back-out-of-the-install-set.md)。
- 还欠：触摸校验率（要新内核集合）、夜览的 `pcc en`、亮屏 120 Hz 的 `gop-shot`、连续播放与单帧硬解、机主白天四项。

## 2026-11-30 凌晨(3)的装机集：ul35-touch（在 ul34c 之上只换内核集合，另加 `piano-touch-flip=2`）

- `out/persistent/ul35-touch.img` 1073741824 B SHA-256 `233dc609b3770a71cd1dbb77157cb8ed0f585722d6a1fb521c5bf61708d2547f`；出图记录
  `/Users/zhangqi/Codex/piano-esp/out/persistent/ul35-touch.json`：macos 条目取自 `ul34c-nowb.img`（`f9dcf04e…`，它本身是这一轮的回滚件），
  唯一的 payload 变化是 `EFI/UniXNU/Payloads/kernel.macho` 从 `d4892e26d367f003c297632acee1e0840b01e1eff5b579dae581ba1b1a25c427` 换成
  `2d239a7d0fe4ea41db519e6e888068087b5b3c67ff1c9f4e49075089e18c4dfa`（= mac `~/Codex/upstream-tip/out/k27/kc-ul35-touch.bin`：ul34c 的集合 + 上游
  `15143ece` 的三个 PianoTouch 文件），ADT 随之 `0d7d8384…` → `b1647507…`；`arg_edits.add` 多一条 `piano-touch-flip=2`（`piano-touch-reread` 保持默认关），
  命令行 700 B / 尾部 784 B / 合计 1463 B（ul34c 是 808 / 1487）。ESP LUN 0 分区 37 LBA 124289792、store `linux_data` LBA 117735999、
  种子 `b2583ea517732505`、`boot_a` `df6d5a18…` 都不动。
- 写入：`esp-write-round.ps1 -ESP ul35-touch.img`（03:59:48 起）→ `maint-session --new-backup … check maint-exit` **exit=0**（04:07:44）；
  写后 `slot-retry-count:a 5` / `slot-successful:a no`（首次 Android 启动成功后应回到 6 / yes，验收里盯）。
- 板上（boot 04:08:10）：`machdep.piano_data_io` `write_back=0`、`state=2`、种子 `b2583ea5` 三项保持；换盘前写的标记 `30e34968079e1a70831af09fa91a117e` 原样读回；
  `gop-shot` 出图 5,131,482 B（`source=flip format=&BGA layout=8-bit`）。
- 触摸 326 s 读数：`reads 5416`、`checksum ok 4172 / bad 1242 / inconsistent 2` = 77 %（门限 99 %）、`counter gaps 1047`、`read 2400 us avg / 2958 max`、
  `types {3:4172}`，见 `logs/usb-console/ul35-first-com.log`。上游 `15143ece` 的坏帧分类（`reread`、`bad on edge/level/blind`、
  `first-diff front/middle/tail/no-whole`）一条都没出现：`note()` 的单行缓冲是 400 字符（`package/PianoTouch/PianoTouch.cpp:286`），
  这些字段追加在恰好占满 400 字符的统计行尾，被 `vsnprintf` 截掉——诊断代码在集合里，只是打印不出来。见随后的 `input:` 拆分提交。
- 还欠：ul35 上的整条验收链（`logs/ul35-suite.log`、标记前缀 `ul35`）、Y 轴方向的客观判定（`tooling/native/touch-axis-probe.ps1`，白天）、
  夜览的 `pcc en`、亮屏 `gop-shot` 的 120 Hz、连续播放与单帧硬解、机主白天四项（音频只在 09:00–22:00 测）。

## 2026-11-30 ??(1)?ul37-no-ns ??????????????????? 120 Hz ??

- `out/persistent/ul37-no-ns.img` 1073741824 B SHA-256 `031b1acab8895a8679c2c83d8c9cd872685023f1b88135b36ae5d92d54642647`????? `out/persistent/ul37-no-ns.json`
  ?? mac `~/Codex/piano-esp` ? `tooling/k273/build-k273-esp.py --base out/persistent/ul36-touch2.json --entry macos --drop-arg native-gop-display-night-shift
  --root-part linux_rootfs --expect-seed b2583ea517732505 --expect-store-part linux_data --expect-store-lba 117735999`?
  ?? `PIANO_UNIT_PROFILE=~/Codex/piano-unit/piano-7ccdd855-shim.json`?`PIANO_DATA_STORE_RELAYOUT=1`?????????? store ?????????
- ? ul36-touch2 ????????? 33 B?805?772?????? `47f1b1a6?`??? `b2583ea517732505`?store `linux_data` LBA 117735999 ????
  ????? `ul36-touch2.img` `5ace7009?`??? `esp-write-round.ps1 -ESP ul37-no-ns.img -Expect 031b1aca? -Tag ul37`?`logs/ul37-flash.log`??
  maint-session ?? `boottime` 06:46 ?????????
- ???`piano-frametime --fps 120 --seconds 60 --load 16`?????? 59.94 Hz ? **118.78 Hz**?p50 17.02 ? **8.333 ms**?`missed_vsync` 3603 ? 74?
  `submitted 7127 / gpu_completed 7127 / gpu_errors 0`??????? `docs/results-2026-11-30-the-night-shift-argument-was-halving-the-desktop-to-60-hz.md`?

## 2026-11-30 ??(4)?????ul36-touch2?ul35 + ??????? + `piano-touch-reread=1`??????? 77 % ? 100 %

- `out/persistent/ul36-touch2.img` 1073741824 B SHA-256 `5ace70095192a1a53e8c516c76ced74f88a8a1be6c3f49780b707602f6eb12f0`????? `out/persistent/ul36-touch2.json`?
  macos ???? `ul35-touch.img`?`233dc609?`??????????????????? `~/Codex/upstream-tip/out/k27/kc-ul36-touch2.bin`
  `47f1b1a688bff333fa95ffd8b78296204fbdf99c6d3783b4916dadfeaf5b68dc`?= ul35 ??? + `9caa0866` ???????`arg_edits.add` ??? `piano-touch-reread=1`?
  ?????? ADT ??? piano ????? `piano-touch-flip=2`?`piano-touch-reread=1` ??????? `b2583ea517732505`?store `linux_data` LBA 117735999?`boot_a` `df6d5a18?` ???
- ??? `docs/kc-space.md` ??? ul35 ????? 3697 ??????2697 ??????981 ????? `-48`??? 19 ???????? PianoTouch ???????
  NativeUfs ? `authenticatesVolume`?`signedVolumeUuid`?`configureVerification`?`_boot_progress_poll`?`_native_ufs_block_authenticates` ??????
  ??????? 245,760 B ??????? `incbin`??? `.quad 0` ???
- ???`esp-write-round.ps1 -ESP ul36-touch2.img -Expect 5ace7009? -Tag ul36`?04:58 ??? `maint-session exit=0`?05:05:21???? A/B `retry 5` / `successful no`?
  ???? 05:05:47?????? `9af6bb673bb1b37e9c95cfdcb6001990` ?????`gop-shot` 5,319,209 B?`source=flip format=&BGA layout=8-bit`??
- **???????**?`logs/usb-console/ul36-first-com.log` 25 s ?? `reads 91 / checksum ok 91 / bad 0 / inconsistent 0` = 100 %??? 99 %??
  ????????? `reread 16 (16 taken back), bad on edge/level/blind 0/0/0, first-diff front/middle/tail/no-whole 0/0/0/0`?
  ? `counter gaps 16` ? `reread 16` ??????? ul35 ?? 23 % ???????????????????????????????????
  `front/middle/tail/no-whole` ? 0 ??????"?????"??????
- ???ul36 ????????`logs/ul36-suite.log`??? `ul36`??Y ???????????????? `night shift: ? base` ?? macOS ???????????????? `dspp pcc en`??
  ?????? 120 Hz???? `tooling/native/daily-checks.ps1`??????????????????????? 09:00?22:00 ???

## 2026-11-30 早：夜览 / 120 Hz 契约的四枚下游集（都从 ul37-no-ns 派生，payload 与 Data store 不动）

构建机 `mac-lan:~/Codex/piano-esp`，`PIANO_UNIT_PROFILE=$HOME/Codex/piano-unit/piano-7ccdd855-shim.json`，
三条 `--expect-seed/--expect-store-lba/--expect-store-part` 每次都带；共同底座 ul37-no-ns
`031b1acab8895a8679c2c83d8c9cd872685023f1b88135b36ae5d92d54642647`，store `b2583ea517732505` 绑 `linux_data` LBA 117735999。

| 集 | SHA-256 | 相对 ul37 的参数 | 状态 |
| --- | --- | --- | --- |
| ul38-ns120 | `d9e5e458dc932acd9fa28a896637c4d97988636a69fe7b0b6d33659ce9e2d1d5` | + 夜览，+ `native-n=1`（驱动不认的键名，无效轮） | 写过一次，59.9945 Hz，已弃用 |
| ul38b-ns120 | `2e029c45caa0ef84a8e1718115e3269e242cd84ac1daf71a6795873b41858fa0` | + 夜览，+ `native-gop-display-120=1`（尾串） | 写过一次，59.9333 Hz：夜览这半边契约救不回来 |
| **ul39-120** | `d5fa97b2e277eb71bab434074298cf9e4e2e90f29cc214851ad8a495bfdc5f99` | + `native-gop-display-120=1`（尾串，头段仍 700 B） | 09:01 起，契约已发布，112.10 Hz / p50 8.333 ms，GPU 0 错 |
| ul40-vbl0 | `3a4fff59ace78439adbc358bd4678d8edeb5150529c1f877a225670a733bf9ad` | + `native-gop-display-vbl=0`（尾串） | 已构建待测，只有 ul39 的掉帧需要压时才用 |

三轮 ESP 写入的证据：`logs/ul38-flash.log`（marker `16deddc7328e2f142e5a5a99a2e85dfc`）、
`logs/ul38b-flash.log`（`9c88768976af8fa68f882239edce65a6`）、`logs/ul39-flash.log`（`ef8c316dfb91576dbe4c524e212222cf`），
写回 ul37 的那轮是 `logs/ul37final-flash.log`（`753bd265ac14b88ed08e9718bfc717b9`）；
`piano-frametime` 原始 JSON 留在板上 `/tmp/ft-ul39.json`、`/tmp/ft-ul39b.json`。

## 板子上跑的探针二进制（不入 git，只记摘要）

| 文件 | 字节 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/native-tools/piano-frametime`（Windows）、mac-lan `~/Codex/upstream-tip/out/piano-frametime/piano-frametime` | 117,280 | `cce0e2db718cae11648a9d7d8064a07a4e6802447dd8555d888775088f73e7c3` | `tooling/native/piano-frametime` 在 Mac 上按 ul39 那轮编的产物（2026-11-30 00:41），macOS/arm64，平板直接跑。`tooling/native/daily-checks.ps1` 第 10 腿在板子上没有它时把这份 `scp` 到 `/Users/Shared/piano-frametime` 并 `chmod 755`，量完把 `presented N Hz … p50/p95/p99/max` 记进 `logs/<tag>-daily.log`。重编注意 Makefile 钉 `macosx27.3`，只有 27.2 SDK 的机器要 `make SDK=macosx`。2026-12-03 起它多报 `counts.backing_surfaces`（探测窗口这 60 s 里见过几种 IOSurface 背面），并需要 `-framework IOSurface`。 |

## 2026-11-30 晚：装机集 ul41-touch0（唯一改动 `piano-touch-flip=0`）

| 集 | SHA-256 | 相对 ul39-120 的参数 | 状态 |
| --- | --- | --- | --- |
| **ul41-touch0** | `cbd00eca3819682ad69966c40ce548d490165ee625d80496d91339ae5d665d60` | `piano-touch-flip` 2 → 0（长度不变，头段仍 700 B） | 19:0x 写盘，构建机 `mac-lan:~/Codex/piano-esp` @`45ef4b3a`，`--base ul39-120 --entry macos --root-part linux_rootfs --arg piano-touch-flip=0` + 三条 `--expect-*` |

`out/persistent/ul41-touch0.json` 里确认 `piano-touch-flip=0` 且 `native-gop-display-120=1` 还在；`check-daily-args.py` PASS。
写盘与首发的证据在 `logs/ul41-flash.log`，写前的分区备份在 NAS 集 `persistent-boot-20261130-185532-leluctsl`。

## 2026-11-30 20:1x 的设备侧切换材料（ESP 现打，合图沿用 11-29 的封签产物）

- `out/persistent/ul42-switch.img` 1073741824 B SHA-256 `d44cb9c217819e756b34ec1c1ce737bdd88bb917e879fa5ebadfee4bff99c248`
  —— `build-k273-esp.py --base out/persistent/ul41-touch0.json --entry macos --root-part linux_rootfs --name ul42-switch --switcher`
  + 三条 `--expect-*`（种子 `b2583ea517732505`、store `linux_data` LBA 117735999）；构建机 `mac-lan:~/Codex/piano-esp` @`45ef4b3a`；
  `macos` 条目 700 B 逐字节不变，条目 `['macos','macos-diag','fastboot'] + switcher + actions`，`piano-bootflag-write=1` 已在 ADT 尾巴（未新增参数）。
  为什么不用 `esp-7ccdd855-k273-ul19.img`：那是 `ul20-flip` 之前的基线，缺 `native-gop-display-120=1` 与 `piano-touch-flip=0`，装它会作废 ul41 的全部验收腿。
- `out/persistent/boot-a-combined-ul18-sealed.img` 100663296 B SHA-256 `624535ffcbb689403b296dffe7866f5834d41364040feb0a069bc329ae6e9cd2`（沿用 11-29 的封签候选，见上第 667 行）。
- 回滚件：`boot_a` 的 macOS `out/persistent/boot-piano-macos-persistent-v6-sealed.img` `df6d5a18...` 与 HyperOS `retained/backups/persistent-boot-20261128-092655-v3k3hmv5/boot_a.img` `7c444a2d...`；
  ESP 回滚 `out/persistent/ul41-touch0.img` `cbd00eca...`。

## 2026-11-30 23:1x ul43：把池外兜底换成 user VM（单变量）

- `out/persistent/ul43-uservm.img` 1073741824 B SHA-256 `f6c69efb9db82e7064bd0465fa87953d84b53d8df6a17482549e5a57a32af400`
  —— `build-k273-esp.py --base out/persistent/ul41-touch0.json --entry macos --root-part linux_rootfs --name ul43-uservm --switcher
  --arg piano-gpu-user-vm=1 --expect-seed b2583ea517732505 --expect-store-part linux_data --expect-store-lba 117735999`；
  构建机 `mac-lan:~/Codex/piano-esp`@`45ef4b3a`；`macos` 条目 700 B 逐字节不变，参数进 ADT 尾巴（817 B），
  条目 `['macos','macos-diag','fastboot'] + switcher + actions`，默认 `macos`。boot_a 沿用 `boot-a-combined-ul18-sealed.img`（`624535ff...`）。
- 首发证据 `logs/ul43-flash.log`、`logs/usb-console/ul43-first-com.log`：marker 跨写盘读回一致，
  `PianoA830: gpu bo backing: user fallback=unmapped-vm; kernel objects=mapped; pool=unchanged; gpuoom-vm1`，
  开机 2.5 分钟 `machdep.piano_gpu_paged` 四条路径 `fails=0`（对照 ul42 同期 `alloc mapped` 每秒 +490）。
  回滚件不变：`ul42-switch.img` `d44cb9c2…`、`ul41-touch0.img` `cbd00eca…`。

## ul44 / ul45 (2026-11-30 late, 2026-12-01 early)

- `out/persistent/ul44-pool1280.img` 1073741824 B SHA-256 `3fb4506c6c81747351a52b800240c104d7c1acd6a1557b805fb4bdeac1240da8`
  —— `build-k273-esp.py --base out/persistent/ul43-uservm.json --entry macos --root-part linux_rootfs --name ul44-pool1280 --switcher
  --arg piano-gpu-pool=1280 --expect-seed b2583ea517732505 --expect-store-part linux_data --expect-store-lba 117735999`。
- `out/persistent/ul45-touchflip.img` 1073741824 B SHA-256 `eb5d80bb8fea291795f87c96c44112f44f2d57c6715048ecba0b2fcada433afb`
  —— 同上，`--base out/persistent/ul44-pool1280.json --name ul45-touchflip --arg piano-touch-flip=2`；构建机
  `mac-lan:~/Codex/piano-esp`@`45ef4b3a`，boot_a 沿用 `boot-a-combined-ul18-sealed.img`（`624535ff...`）。
  首发 `logs/ul45-flash.log`、`logs/usb-console/ul45-first-com.log`：`flip X 0, Y 1`，`pool=839/1280M` 空载，
  ESP 写盘读回 `eb5d80bb...`，boot_a/init_boot_a/boot_b 逐张不变。


## ul46 (2026-12-01 morning)

- `out/persistent/ul46-touchwake.img` 1073741824 B SHA-256 `9f91aa55a94d12d947e952d45328488293519c975926debe9dcca5ddefce1b62`
  —— `build-k273-esp.py --base out/persistent/ul45-touchflip.json --entry macos --root-part linux_rootfs --name ul46-touchwake
  --switcher --arg piano-touch-display=0 --expect-seed b2583ea517732505 --expect-store-part linux_data --expect-store-lba 117735999`，
  构建机 `mac-lan:~/Codex/piano-esp`@`45ef4b3a`，并且带 `PIANO_UNIT_PROFILE=/Users/zhangqi/Codex/piano-unit/piano-7ccdd855-shim.json`
  （不带它按参考机算出 `data-store-lba=117998394` 直接拒）。boot_a 沿用 `boot-a-combined-ul18-sealed.img`（`624535ff...`）。
  `esp-write-round.ps1 -Tag ul46` 只写 ESP：266 段逐段读回一致，ESP 备份集与 `boot_a`/`init_boot_a`/`boot_b` 逐张不变，
  Data marker 写前读后对得上（`logs/ul46-flash.log` 的 phase 1/4/7）。
  首发的串口抓取这次没留下东西：`logs/usb-console/ul46-first-com.log` 是 0 字节，`flip X 0, Y 1`、`pool=793/1280M`
  那几行只存在于轮次当时的输出里，不能当证据，所以首次开机只按 marker 读回记账，内核行由下一轮重抓。改这一位的理由见
  `docs/results-2026-12-01-the-display-off-mute-put-the-pointer-in-a-drag-that-never-ended.md`。

## ul47 (2026-12-01 midday)

- `out/persistent/ul47-backlight.img` 1073741824 B SHA-256 `42f09c8423620107656b9d96f9c75fd2659a1568e0ce1f4dac8666d8703464d3`
  ?? `build-k273-esp.py --base out/persistent/ul46-touchwake.json --entry macos --root-part linux_rootfs --name ul47-backlight
  --kc out/k27/kc-ul47-backlight.bin --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`
  ???????? `out/persistent/ul47-backlight.json`?`macos`/`macos-diag`/`fastboot` ?? entry?store ? LBA 117735999-124027647?
  seed `b2583ea517732505`?`EFI/UniXNU/Payloads/kernel.macho` = `5edaaa9f05fb93ba84e15c913e494bd05b2a60ab520fd724febc543f916f7edf`??
  ??? `mac-lan:~/Codex/upstream-tip`@`2b2f6753` ????? PianoBacklight ??????????? CR ?? sha256
  ?`eae34050?`/`1ef30031?`/`3683ca0b?`?????? `b3816e82`+`791ee943` ??????????????????????
  `esp-write-round.ps1 -Tag ul47` ?? ESP?`logs/ul47-flash.log`??266 ??????`boot_a`/`init_boot_a`/`boot_b` ?????
  marker `77895d33442ffec92dcf82cfc7d228a5` ????????? success=yes/retry=5 ???????
  ?????????? hold?????????? NativeGopDisplay ?????????????
  `docs/results-2026-12-01-the-backlight-hold-left-a-lit-lamp-over-a-dark-panel.md`?

## 2026-12-01 晚：ul50 与 live 包（板子上现在还是 ul47）

| 产物 | SHA-256 | 说明 |
| --- | --- | --- |
| `out/persistent/ul50-displayhold.img` | `f12ae28c5d85351b4c6cb31491543b25115c2e810c8a3745c1abadb47cb3a94a` | 从 `39edb0c4` 编的验收集，kernel `20fc1d04…`。写过一轮（`logs/ul50c-flash.log`，维护会话预检全过、store seed 读回一致），两次 `fastboot reboot` 都在约 50 s 自己回到 ABL fastboot，`slot-retry-count:a` 始终 5、`slot-successful:a` 始终 yes。**已回滚 ul47，别再拿它试错。** |
| `out/userland/live-ul47h/userland-update.tar` | `c0797fa2154d1595b14ee703dd2f624fa0d1d9c40dc18cdbfaa39a9d74e31269` | 993,280 B，`apply-update.sh` 同目录。15:34 板上 `install.sh --live` 跑通，receipt 68 条含 `piano-display-hold`，`--check` = ok；证据 `logs/ul47h-live-daily.log`。 |
| 回滚轮 `out/persistent/ul47-backlight.img` | `42f09c8423620107656b9d96f9c75fd2659a1568e0ce1f4dac8666d8703464d3` | 16:29 重新写入后 27 s 回到 macOS（`kern.boottime` 1796113790），DPU 快照 `mode: live 120 Hz`，`logs/ul47rb-flash.log`。写入前把 `boot_a`/`boot_b` 备份到 NAS `persistent-boot-20261201-162308-ellorq9j`。 |

ul50 与 ul47 逐字节比对：boot args 全集一致（各自 entry 行 + 自己的 `boot_args_split.tail` = 75 个参数、1538 字节，双向差集为空），
`scratch-data.img` `a1d64f60…`、trustcache `12c24bc4…`、两份固件、store seed `b2583ea5…` 全部一致，只有 `kernel.macho`、它的 ADT 和
因此改形的 `unixnu.toml` 不同。`git diff --stat 2b2f6753..39edb0c4 -- package/` 只有 `package/PianoBacklight`，而它只改灯控的
`displayOn_`。过程与判断写在
`docs/results-2026-12-01-the-kernel-rebuilt-at-the-tip-reset-itself-fifty-seconds-in.md`。

## 2026-12-01 - the playback inputs, rebuilt after the Data store was started over

- `piano-play-probe` (from `tooling/native/piano-play-probe.m`) 57,120 bytes
  `5a5ed689e4cd796101ee80af4f1b5dbbd02858ba7706d15e683df077d8206c58` - rebuilt on `mac-lan` the way the 2026-11-28 row records it
  (`xcrun clang -arch arm64 -mmacosx-version-min=14.0 -fobjc-arc`, AppKit/AVFoundation/CoreMedia/CoreVideo/IOSurface, ad hoc
  `codesign -s -`). Same size as that artifact, different bytes: the store restart took the staged copy with the rest of Data, and
  the 11-28 binary is not reproducible on the SDK this Mac has now. Host copy `out/native-tools/piano-play-probe` (not in git);
  `daily-checks.ps1` copies it to `/Users/Shared` when the board has neither input, and the board-side digest is recorded with the
  leg that first runs it.
- `piano-1080p30.mp4` 1,019,562 bytes `5b590221924780946b18b142d6b1a79a5f1b4f41cb6611913bbc4ac808d3b24b` - made by
  `piano-make-clip piano-1080p30.mp4 1920 1080 30 30` (`tooling/native/piano-play-check/piano-make-clip.m`, 900 frames of avc1
  1920x1080 at 30 fps). The 2026-11-28 clip was the same size with different bytes, so the leg now grades what the probe reports
  rather than the clip's digest.

## 2026-12-02 three ESP rounds built on the Mac (`~/Codex/upstream-tip`, PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json)

- `out/persistent/ul48-cadence.img` 1073741824 B SHA-256 `dee315c993a5757fe8d2c0d83c3b208d55bf526f0f920553fa7147c51659c98e`
  -> `build-k273-esp.py --base out/persistent/ul47-backlight.json --entry macos --root-part linux_rootfs --name ul48-cadence --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data --arg piano-dpu-cadence=5`
  written 09:17 this morning by `esp-write-round -Tag ul48cad`: marker `1564d324...` read back, DPU snapshot `mode: live 120 Hz`.
  It is the round that produced `piano-dpu-cadence` (the `cadence N:` lines in `docs/results-2026-12-02-the-desktop-is-pinned-to-58-hz-...`): latch p50 4.75 ms, work p50 0.25 ms, next request arriving p50 13.5 ms.
- `out/persistent/ul49-defer0.img` 1073741824 B SHA-256 `300a6fc3d7778796a849c846d37a667c02f8bf218eacac25fe51a597bec07964`
  -> same builder over `ul49-defer0.json` with `--arg native-gop-display-defer=0`. Written and booted (`esp-write-round -Tag ul49def`, marker `adb19a92...` read back).
  **The argument did not reach the driver**: NativeGopDisplay still logged `native-gop-display-defer=2`, so the round measures nothing about the completion rule. The argument is in the ESP's tail (`boot_args_split.tail` ends with it, `tail_bytes` 906); PianoDpu, which parses the ADT itself, did take its own `piano-dpu-cadence=5` from the same tail.
- `out/persistent/ul50-touchfw.img` 1073741824 B SHA-256 `f3856df86f98bc3058baf31e09d73c0d1a08b063e7909b359a36736d9632336c`
  -> `build-k273-esp.py --base out/persistent/ul49-defer0.json --entry macos --root-part linux_rootfs --name ul50-touchfw --kc out/k27/kc-ul64-touchfw.bin --adt out/persistent/base-ul46-kernel.macho.adt --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`
  `EFI/UniXNU/Payloads/kernel.macho` in it is `kc-ul64-touchfw.bin` (SHA-256 `8c05e96255695f291c8bcccea65461b7b6965013bed6042f2125f4d1947327da`), the first installed collection that carries `novatek_nt36532_piano_fw_csot.bin` and `..._fw_boe.bin` (245760 B each).
  Why: the boot before it logged `PianoTouch: firmware CSOT: not built in` and `firmware BOE: not built in`, so PianoTouch stopped before step 7 and the glass was dead (`daily-checks -Tag ul49def`: `touch: FAIL - PianoTouch is in the IORegistry but published no piano-touch-stage`).

## 2026-12-02 the diagnostic round ul65net: this tree's collection, plus the test-only injection

- `piano-pointer` (from tooling/native/piano-pointer.c) 35168 bytes `4fe48f2d32557b9c43ff0a2b435fc285e2ca1b4940e65f1648c1da33188efc99` - rebuilt on `mac-lan:~/Codex/upstream-tip` (`xcrun clang -arch arm64 -mmacosx-version-min=14.0 -fobjc-arc`, ApplicationServices/CoreGraphics/CoreFoundation/AppKit, ad hoc signed), staged on the unit at `/Users/Shared/piano-pointer`. It reads the pointer the owner cannot see: position and both buttons, and `release` posts the missing button-up.
- `out/k27/kc-ul65-net.bin` 115,130,368 B SHA-256 `e268101e02e364e6cf96f9bda1ca9d48a89dda56017fda9b55e530fa5167cb86` - `PIANO_KC_ONLY=1 bash tooling/k273/build-k273-image.sh` on `mac-lan:~/Codex/upstream-tip` (kernel `kernel-k273-0075-s0001-native.macho`, base `out/inputs/k273/kc/kc273-mac17j.bin`, builder `k27/kc-build273-piano.py`). The tree there sits at `39edb0c4` with `package/PianoTouch/PianoTouch.cpp` replaced by this tree's `8cc83924` copy (SHA-256 `fd49d20d5324dd63375fabd7250089952897fdfbe01e181512b91fcb1d2dd8f2`) and the same `tooling/k27/build-native-piano-touch.sh` / `tooling/k273/build-k273-esp.py`: a GitHub fetch from that Mac does not complete, so the three files were copied and hashed instead of fetched.
- `out/persistent/ul65net.img` 1,073,741,824 B SHA-256 `4e169f45a516b6dbd3f5d9c80bb10ae15ae47a17f9ef0cc080a9f4bb64de4c37`
  -> `build-k273-esp.py --base out/persistent/ul64-touchfw.json --entry macos --root-part linux_rootfs --name ul65net --kc out/k27/kc-ul65-net.bin --adt out/persistent/base-ul46-kernel.macho.adt --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data --arg piano-touch-inject=1` (the tail 859 -> 880 bytes, so the extra word is really in the boot line).
  Written 10:42 by `esp-write-round -Tag ul65net` (`logs/ul65net-flash.log`): pre marker `f822cafc0f88ebb3a9edae1cced9921e` read back after the reboot, boot_a/boot_b/vendor_boot_a/b backed up to NAS `persistent-boot-20261202-103557-093zk37t`, DPU snapshot `mode: live 120 Hz`, gop-shot `source=flip`. Diagnostic only: `piano-touch-inject` never belongs to the daily line.
  What it proved (`tooling/native/touch-inject-slide.ps1 -Axis lr|ud -Tag ul65net`): lr moved the pointer +1505 px with the script, ud +451 px, and the console says `inject: played 1: 169 frames in 1345 ms; drags 1, pointer reports 143`. Everything from the matrix decoder to WindowServer moves the pointer in the right direction on both axes; `frames live:` now reaches the port and reads `decoded 51, peak 8; contacts 0, in use 0, active 0; mode idle buttons 0 at 0,0` at rest.

## 2026-12-02 the diagnostic round ul66-mode1: the controller forced active, so the glass is read continuously

- `out/persistent/ul66-mode1.img` 1,073,741,824 B SHA-256 `5d1c96ccd8ec09bf19554583243eee00b91ab15a83ec7a9c87a66a0c367ce065`
  -> built on `mac-lan:~/Codex/native-main` (a clean worktree at `fork/main 0cea463e`, `out` symlinked to `~/Codex/upstream-tip/out`; Windows has no `mcopy`, so the ESP cannot be assembled there): `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul65net.json --entry macos --root-part linux_rootfs --name ul66-mode1 --arg piano-touch-mode=1 --expect-seed b2583ea5 --expect-store-lba 117735999 --expect-store-part linux_data`. The kernel collection and the ADT are carried over from `ul65net` byte for byte.
  Written 11:32 by `esp-write-round -Tag ul66-mode1 -AllowTouchFlip` (`logs/ul66-mode1-flash.log`): pre marker `f90bade7b79990a9e3272164fd12…` read back after the reboot, `boot_a` untouched at `df6d5a18…`, `mode: live 120 Hz`, `gop-shot source=flip` 5,784,960 B, slot bits unchanged, no FAIL line, `daily-args: PASS`.
  Why: at op mode 2 the controller announces one frame per ~1.5 s, so a finger that the controller does not wake for is invisible for whole minutes at a time. Op mode 1 is the stock driver's active scanning, and the controller's frames stay flow-controlled by the host's reads, so the loop cannot fall behind (docs/drivers/touch.md's frame-handshake row). `decoded` now runs ~1250 frames/min with `max peak 10` at rest: the matrix is being read continuously, and any finger lands inside 2-3 s of `frames live`.
## 2026-12-02 ul68-cadence: the current chain with `piano-dpu-cadence=5`

- `out/persistent/ul68-cadence.img` 1,073,741,824 B SHA-256 `21bc887187a80d91c24d69c7124fb77ab3c8ea5394d839e1407d44a643460a82`
  -> built on `mac-lan:~/Codex/native-main`: `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul66-mode1.json --entry macos --root-part linux_rootfs --name ul68-cadence --arg piano-dpu-cadence=5 --expect-seed b2583ea5 --expect-store-lba 117735999 --expect-store-part linux_data` (collection and ADT carried over from `ul66-mode1`).
  Written 11:50 by `esp-write-round -Tag ul68-cadence` (`logs/ul68-cadence-flash.log`): `daily-args: PASS`, slot `successful:a: yes`, `gop-shot source=flip`, no FAIL line.
  What it measured: the latch wait, the clean check, the CPU part and the arrival percentiles during one 30 s `piano-play-probe` (`rate=0.96`, `stalls=0`) and the glass's negative control - numbers and reading in `docs/results-2026-12-02-the-latch-wait-eats-half-a-period-at-120-hz-and-the-glass-is-still-quiet.md`.## 2026-12-02 ul69-raw: the current chain on a fresh collection, with the plane's own numbers on the console

- `out/persistent/ul69-raw.img` 1,073,741,824 B SHA-256 `95763381c54027991712edef3a8ea5e08c976e4d296feba0198e3101fb391581`
  -> built on `mac-lan:~/Codex/upstream-tip` (the tree that owns `out/`; `native-main`'s symlinked `out` is not a build source):
  `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul68-cadence.json --entry macos --root-part linux_rootfs --name ul69-raw --kc out/k27/kc-k27-native.bin --adt out/adt/piano-k27.adt --drop-arg piano-touch-inject --arg piano-touch-raw=2 --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`.
  The collection is `out/k27/kc-k27-native.bin` `d7f7295c1eea1d2f7a202185b8b093e97c5447f4e1485781695bd6327bff51c1` (`tooling/k273/build-k273-image.sh`, kexts 12:57, collection 12:58) and the ADT `out/adt/piano-k27.adt` of the same build, so `--kc` and `--adt` travel together.
  Written 13:17 by `esp-write-round -Tag ul69raw` (`logs/ul69raw-flash.log`): store resumed as bound (seed `b2583ea517732505`, generation 6), ESP read back, pre marker read back, `mode: live 120 Hz`, `source=flip`, slot bits unchanged, no FAIL line.
  Why: `piano-touch-raw=2` (one line every 2 s: `raw N: min max mean at row col | delta lo..hi | type, 40 x 60`) is the first thing that reports the controller's plane rather than the driver's interpretation of it, and `piano-touch-inject` had to go first: with the slide still playing, every `frames live` line in the log would have been synthetic. The judge is `tooling/native/touch-raw-envelope.ps1`; the idle glass measures `delta -14..+14` (`docs/results-2026-12-02-ul69-raw-prints-the-controllers-own-plane-and-the-glass-rests-at-delta-14.md`).

- `ul73-cadence.img` `7997db08882e60149beb1122faf8b08fc3ffdf00342465e5f1bd79f8b25d3a86` (1073741824 B): the installed `ul72-censuslog` set with one added word, `--arg piano-dpu-cadence=10`; store still `linux_data` LBA 117735999-124027647 bound to seed `b2583ea517732505`, `boot_a` untouched `df6d5a18...`.
  Built with `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul72-censuslog.json --entry macos --name ul73-cadence --out out/persistent --root-part linux_rootfs --expect-seed b2583ea517732505 --expect-store-part linux_data --expect-store-lba 117735999 --arg piano-dpu-cadence=10`. The first attempt (`out/recipe-ul73.log`) failed for a missing `PIANO_UNIT_PROFILE`: without this unit's profile the store window is computed from the default `DATA_LAST` and the binding check refuses the other place.
  Written 04:21 by `esp-write-round -Tag ul73` (`logs/ul73-flash.log`): pre marker `37006fcd044324d24d399c4fe8531e08` read back after the first boot, `slot-retry-count:a` 5 and `slot-successful:a` yes unchanged before and after, no FAIL line.
  Why: `piano-dpu-cadence=10` prints the driver's own `cadence N:` lines (`package/PianoDpu/DpuFlip.h:870`, `:879`) - latched-flip interval, clean, latch wait, work, arrive - and they reach the unified log, so `log show --predicate 'eventMessage CONTAINS "PianoDpu: cadence "'` reads them without a serial capture. This is the set that produced `docs/results-2026-12-03-the-display-thread-waits-in-our-own-commit-and-nothing-on-the-dpu-side-is-late.md`.

## 2026-12-03 08:30 ul76-hold: a trust cache that carries both plugins, and the hold's render-server fix

| artifact | size | sha256 / CDHash | note |
|---|---|---|---|
| `out/persistent/ul76-hold.img` | 1073741824 | `cc193c467efb54c776afd2e1bbd0475e73964ec8098b658f7d881f42220f9335` | base `ul75-hold.img`, only `kernel.macho.trustcache` replaced; boot line byte for byte the base's |
| `out/turnip-a830/update2/kernel.macho.trustcache` | 451856 | `3fa5ded9de01ee7c…` (first 16) | `merge-trust.py` over the cache read out of `ul75-hold.img`: adds `0a382abc…`, keeps `d9d2f97d…` and dylib `abf4a177…` |
| `out/metal-stage/ul76/NativeAdrenoMetal` | 23337584 | sha256 `0e15d59ae23fb5c0a2a27c4094f4c4a849693277c8fbc364b8b3eef4cd12f964`, CDHash `0a382abcac9ab05df529130822a7c2f0e17f1f59` | frontend 0001..0014; 0014 accepts `WindowServer` as the render server in `displayhold::available()` |
| `/tmp/ul75-installed.trustcache` (Mac) | 451804 | `22dfc4e4a40016fa…` | the cache the installed ESP really carries, read with `common.fat32_read`; `out/installed/kernel.macho.trustcache` is stale (no plugin module) and must not be the base |

## 2026-12-03 09:05 ul77-hold: the same line with a trust cache that walks module by module

| artifact | size | sha256 / CDHash | note |
|---|---|---|---|
| `out/persistent/ul77-hold.img` | 1073741824 | `44fb40b879651bf541edb6864160625db76321d03e0c7b96ddab5cf953450600` | base `ul75-hold.img`, only `kernel.macho.trustcache` replaced; boot line byte for byte the same, kc/adt/seed unchanged, store `linux_data` LBA 117735999, seed `b2583ea517732505`; built on the Mac and checked after `scp` |
| `out/turnip-a830/update3/kernel.macho.trustcache` | 451856 | `a894a014fa972a92?` (first 16) | `merge-trust.py` after f91f57c4 over `/tmp/ul75-installed.trustcache`: 7 modules, 18,815 hashes, `d9d2f97d` and `0a382abc` both present; `update2` (`3fa5ded9?`) is the off-by-four cache that went into `ul76-hold.img` and is not to be used |

## 2026-12-03 23:1x ul85-kctime: the installed line with only the kernel collection changed

| artifact | size | sha256 / CDHash | note |
|---|---|---|---|
| `out/persistent/ul85-kctime.img` | 1073741824 | `b6affdc7c2c16c9a0651b3b321c51d8d22315c96f00c377e314bff5fa8010c98` | base `ul84-nocontract.img` `c5d688bdb9dbc865eb3afd8061879dc7dbbf0d93b4e549ce06aa1ea51f2aa299`; of the ESP's files only `EFI/UniXNU/Payloads/kernel.macho` (`70e4ea69` to `7990bc4b`) and the `unixnu.toml` header differ, so ADT, seed, trust cache and the 700-byte boot line are the installed set's byte for byte; store `linux_data` LBA 117735999 bound, seed `b2583ea517732505`; built on the Mac with `--entry macos --root-part linux_rootfs` and `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json`'s geometry, and re-hashed after `scp` |
| `out/k27/kc-k27-native.bin` (Mac) | 115130368 | `7990bc4bfe41de817898f42aa99105dd020b0a4e893b31bb204a6910687565f3` | the 27.3 collection with fba90903's swap-info time write (`native-gop-display-swap-time`, default on); it changed nothing a client could see (docs/results-2026-12-03-a-positive-presentation-time-did-not-move-the-glass-and-never-reached-the-client.md) |
| `out/persistent/ul85-swaptime.img` (Mac) | 1073741824 | `eaeb6129…` (first 8) | do not flash: built without the unit profile, so its line carries `data-store-lba=117998394`, the reference unit's window for this seed rather than this unit's 117735999 |

## 2026-12-03 24:2x ul86-swapblob and ul87-nocensus: the set now under acceptance

| artifact | size | sha256 / CDHash | note |
|---|---|---|---|
| `out/k27/kc-k27-native.bin` (Mac) | 115130368 | `42c4e907cfdfb568faa18191a03d0fa37a8f07ce18245b2b45edb145426c9999` | the 27.3 collection with the swap-info counters and the caller's-blob fill (`native-gop-display-swap-blob`, default on); it says swap info has no subscriber (docs/results-2026-12-03-no-client-asks-for-swap-info-so-the-presentation-time-has-nowhere-to-go.md) |
| `out/persistent/ul86-swapblob.img` | 1073741824 | `7d04b9586a9bcc49a1b1a04ac53e62156c912e481672d18f331c61a1cd4f54fe` | base `ul85-kctime.img`, only `kernel.macho` (7990bc4b to 42c4e907) and the `unixnu.toml` comment differ |
| `out/persistent/ul87-nocensus.img` | 1073741824 | `eeadc5c573662e4d948fb6ec5565b8a214f4f37be2ee5b8066d780cf109a816d` | base `ul86-swapblob.img`, kc/adt/seed unchanged, only `kernel.macho.trustcache` replaced (`01ea41e1…` by `merge-trust.py`, holding both plugin CDHashes); boot line byte for byte the base's, store `linux_data` LBA 117735999 bound, seed `b2583ea517732505` |
| `out/bundle-stage/ul87/NativeAdrenoMetal` | 23338016 | sha256 `6800e8fe12b079b46518209a03be0d203b56e69198be29d5779795b8d457fc1b`, CDHash `11b97fe9a4a1c919c4b8dd040cad08b1188c4921` | frontend 0001..0017 with 0012 (import census) retired to `frontend/not-on-this-frontend/`; on the tablet since `logs/ul87bundle-bundle.log` (`PASS swap`, back after 60 s), replacing `7fdff98d…` with `.prev` as the way back |
| `out/bundle-stage/ul87/libvulkan_freedreno.dylib` | 17667296 | `534acdc8e45aaa38c5b487f12fa35e1792acfc9e3dd44f2f3c71111082db43e1`, CDHash `abf4a177…` | unchanged from the installed bundle; pushed anyway so the pair is one unit |

## 2026-12-04 05:5x ul95-holdend, ul96-restartword and ul97-failover: the three sets the records had not caught up with

`ul87-nocensus` was the last ESP written into this file; three more were built after it and the set now under acceptance is the
last of them. Each was built on the Mac in `/Users/zhangqi/Codex/upstream-tip` with `tooling/k273/build-k273-esp.py`, base
recorded per build, unit profile `out/unit-profile/piano-7ccdd855-shim.json`, store `linux_data` LBA 117735999-124027647 bound
and seed `b2583ea517732505` unchanged through all three; each was copied to Windows and re-hashed with `Get-FileHash`.

| artifact | size | sha256 | note |
|---|---|---|---|
| `out/persistent/ul95-holdend.img` | 1073741824 | `ecf61390452576a090a0c44e060f4697cbe938658da1ae52d5bfca265b1ff7be` | base `ul94-holdask.img` `2054676abae6baa9...`; kernel `b7970706b799` and ADT `ea6f92034c89` as they were, only `kernel.macho.trustcache` replaced (`34a59d67fa19`, holding both plugin CDHashes so the 0021 frontend loads); the set that measured 120.00 Hz with `tickets==ends` 38972/38972 (docs/results-2026-12-03-three-leaked-holds-cost-every-frame-the-whole-fence-budget.md) |
| `out/persistent/ul96-restartword.img` | 1073741824 | `9b3b55b70a8d1af514a996e70af93c6c64efaab3fc9f2522179bf5efceb3781c` | base `ul95-holdend.img`; kernel `3c9eb28ba80f`, ADT `7fb282efd827` from `piano-k27.adt` `ac8881a4fef5`, trust cache `688a1a9b35b5`; the retained reset record learned to carry a requested restart, which is what the failover below reads |
| `out/persistent/ul97-failover.img` | 1073741824 | `8a398af62f94ee6eddc70a685f85ec78ffcd3dee472fb8c1c3195be27ba71501` | **the set under acceptance from 2026-12-04 05:5x** (`resume-and-accept.ps1 -Tag ul97failover`). Base `ul96-restartword.img`; of the ESP's files only `kernel.macho` (`3c9eb28b` to `185b100062dc75aaf74db5052c95317c7f7e8fbe759db53c9c90995a7222e3b3`, the 27.3 collection with k27 0079 `piano-restart-failover`) and the ADT (`2883e7f363645f9e` in, `edf0b0e9a6ab5bef` placed) change; trust cache byte for byte the base's `688a1a9b35b5`; the 700-byte macos line keeps the base's arguments and its tail gains `piano-restart-failover=120`, with `piano-touch-flip=2` as the finger verdict had set it; built per `logs/esp-ul97-failover.log` on the Mac, and the Windows copy hashes to the same value |

All three records (`out/persistent/ul9{5,6,7}-*.json`) still carry `status = OFFLINE_BUILD_NOT_DEVICE_TESTED`: ul95 and ul96 each
booted and were graded on the tablet, ul97 has not been flashed yet as of this entry, and its acceptance is what
`logs/ul97failover-acceptance.md` will say.

## 2026-12-04 06:5x ul98-haltwatch (k27 0080) and a diagnostic RAM image that carries the injector

| file | bytes | sha256 | what it is |
| --- | --- | --- | --- |
| `out/persistent/ul98-haltwatch.img` | 1073741824 | `bf40bbb14de3e38ac3ad699a42aa4f890e31a7f8cc213d956f74cf0d4ca71abc` | candidate only, not installed: base `ul97-failover.img`, the `macos` entry's 700-byte line byte for byte (so the boot arguments are identical to the set under acceptance), Data store bound at `linux_data` LBA 117735999 with seed `b2583ea517732505`, dropped 0 of the base's files. What changed is the kernel collection: `kernel-k273-0080-s0001-native.macho` (`653cde69e8881b870fcb`, k27 0080 on 0079's base) into `out/k27/kc-k27-native.bin` (`4444ee6bc82623b4d53b`), ADT `out/adt/piano-k27.adt` (`ad8b7b83a96338730b9e`), trust cache byte for byte ul97's `688a1a9b35b5` - the same kext set, so ul98 and ul97 differ by the kernel and nothing else. Built on the Mac (`logs/esp-ul98-haltwatch.log`, esp exit=0) and the Windows copy hashes the same (`Get-FileHash`). |
| `out/ram-dump/boot-piano-macos-ram-diag-bundled.img` | 160735232 | `4549232a8a6ea399251255abb46aee0daa9c9be5cb229b6f76fdfa66efe5b24e` | the diagnostic RAM boot for the two open questions, built from ul98's collection with `data-persist=0` (volatile seed `7e9bd39b`, so it cannot touch the installed store): `piano-restart-failover=120 piano-restart-failover-panic=1` hands a parked restart to a panic, which prints every thread into the pstore console the next boot's witness reads, and `piano-touch-inject=1` lets `tooling/native/flicker-catch.ps1` drive the pointer without a finger. Built on the Mac at `out/ram-diag/` and copied to this host under its own name, because `out/ram-dump/` holds the forensic image the witness legs use. |

Neither is installed: ul97-failover (`8a398af6...`) is still the set whose acceptance is running, and an acceptance pass grades one locked set.

## 2026-12-04 10:0x the kernel half that gives the console reset its reason back

| Artifact | Size | SHA-256 | Note |
|---|---|---|---|
| `kernel-k273-0081-s0001-native.macho` | 27671936 | `c81abfbde0b6eeda4b36be7e5f4cc62ea117e64216e972f4b93759c31762c971` | k27 0081 on 0080's base (`machdep.piano_restart_started` writable from the kernel and claiming the restart word, so `reset fastboot` keeps ABL fastboot). Built on the Mac in `~/Codex/upstream-tip/out/k273/k27-tree` (`/tmp/k27-0081-build.log`, relink clean), copied by hand from `mach.development.bcm2837.unstripped` as 0078-0080 were. Host test `tooling/k27/piano-halt/test_piano_halt_policy.c` on the same host: all checks passed (PSCI mapping, restart word sequences, the reason taken and claimed, 20000 races). **Built, to be run**: no ESP carries it yet, and an ESP write needs ABL, which is the very thing this patch repairs. |


## 2026-12-04 10:5x ul99-ablentry (k27 0081): the set the burnt retry budget is buying a door for

| file | bytes | sha256 | what it is |
| --- | --- | --- | --- |
| `out/persistent/ul99-ablentry.img` | 1073741824 | `0096b4dfe6bf73412291a43796e1245809323e05ce4b4591f1bddb179d227eb8` | base `ul97-failover.img`, the `macos` entry's 700-byte line byte for byte (so the boot arguments are identical to the set that has never been flashed, `piano-restart-failover=120` and `piano-touch-flip=2` included), payload `Payloads/` carried, store bound at `linux_data` LBA 117735999-124027647 with seed `b2583ea517732505`, dropped 0 files of the base, trust cache byte for byte ul97's `688a1a9b35b5` (the same kext set). What changed is the kernel collection: the 0081 kernel `c81abfbde0b6eeda` into `out/k27/kc-k27-native.bin` (`a7bd4f5b74ff5e3a605eed77`) with ADT `out/adt/piano-k27.adt` (`1ccd87ec54e96af34bece868`), built on the Mac (`logs/build-ul99-0081.log`, `logs/esp-ul99-ablentry.log`, esp exit=0) and the Windows copy hashing the same. |

ul97 and ul98 were never flashed: the ABL door closed (`reset fastboot` loses the reason twice over,
`docs/results-2026-12-04-the-console-reset-lost-its-reason-twice-over.md`) between their builds and their write. ul99 carries what
both of them carried (0081 sits on 0080's base, which sits on 0079's), so it is the one set worth spending the door on: it is the
only patch in the tree that repairs the door itself. The road in is `tooling/native/burn-retries-to-abl.ps1`, which spends
`slot-retry-count:a` - `slot-successful:a` is `no` on this unit, so a native macOS boot spends one - until ABL gives up on the slot
and waits for a host, and `esp-write-round.ps1 -FromAbl` then writes this image. **Built, not yet installed as of this entry.**

## 2026-12-04 12:1x ul102-rootuuid, and the harness that churns fullscreen without a hand

| file | bytes | sha256 | what it is |
| --- | --- | --- | --- |
| `out/persistent/ul102-rootuuid.img` | 1073741824 | `fbd8683f353d893fef8f855ce79929a5ca69ffd600e89326ed4b070228324b9e` | ul99-ablentry's 0081 kernel collection with ul96's ADT, so `/chosen/root-matching` and `/chosen/owner-systemos-uuid` answer for this unit rather than for the author's machine (`docs/results-2026-12-04-the-adt-generated-from-the-stock-config-asked-for-another-machines-volumes.md`), on ul99's boot line; built with exit 0 (`logs/esp-ul102-rootuuid.log`) and the Windows copy hashing the same. The locked set from this entry on; `ul99-ablentry` and `ul100-gpuboost` are void for booting. |
| `out/fs-loop/piano-fs-loop` | (see below) | `61a86d4ddd7f790b938093b7910cdbdc246b8f66523bfe5f75389186b4a03f7f` | the fullscreen harness built from `tooling/native/piano-fs-loop.m`: it owns the window, asks AppKit for real fullscreen every `-p` ms `-n` times, beats out the client-side presentation cadence from a `CVDisplayLink`, plays a looping audio element with `-s`, and writes its own `-o` log because a redirect through ssh + sudo + launchd loses the output. Runs as the console user (`launchctl asuser 501 sudo -u piano`). |

## 2026-12-04 22:3x ul104-restartpanic：同一个装机集，多一条 `piano-restart-failover-panic=1`

| 产物 | 大小 | SHA-256 | 说明 |
|---|---|---|---|
| `out/persistent/ul104-restartpanic.img` | 1,073,741,824 | `b3a75cc57bedc91454438d7c03467172a479bdbe04ebfd114d2ecbbfc09bba4c` | 基 `ul102-rootuuid.img`（`fbd8683f...`），构建机 `mac-lan:~/Codex/upstream-tip`，`build-k273-esp.py --base out/persistent/ul102-rootuuid.json --entry macos --name ul104-restartpanic --arg piano-restart-failover-panic=1 --root-part linux_rootfs --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`，exit 0（`logs/esp-ul104-restartpanic.log`）。kc/ADT/trust cache/seed 与基线同一套（`grep -c piano-restart-failover-panic` 在镜像里 2 处，走 ADT 启动词尾）。诊断轮：k27 0080 在 deadline 上先 `piano_watchdog_hold(PIANO_WDT_RESTART)`（30 s bark / 32 s bite）再 freeze pings，`piano-restart-failover-panic=1` 让它在那一步 panic，于是每个线程的带符号回溯进 pstore，下一次开机的 `console-witness` 读得回来；PSCI 若不理，未喂的 Gunyah 看门狗 32 s 后咬。装完把这一条记成诊断集，判明停点之后回到不带该参数的日常线（慢重启走 panic 而不是干净复位，不是日常该吃的东西）。 |

## 2026-12-05 00:5x ul105-restartwdt：k27 0082，看门狗交给重启自己

| 产物 | 大小 | SHA-256 | 说明 |
|---|---|---|---|
| `out/persistent/ul105-restartwdt.img` | 1,073,741,824 | `1536c2cce9ba4d98d2fceb4bf7504fc5d85e5cea05d19a09bcd84362418a079f` | 基 `ul102-rootuuid.img`（`fbd8683f...`），构建机 `mac-lan:~/Codex/upstream-tip`，命令 `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul102-rootuuid.json --entry macos --name ul105-restartwdt --root-part linux_rootfs --kc out/k27/kc-k27-native.bin --adt out/adt/piano-k27-ul96identity.adt --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`，exit 0（`logs/esp-ul105-restartwdt.log`）。唯一变量是内核集合：`kernel.macho` 从 `a7bd4f5b...` 换成 `935c0ea810a110c21d2deae21442fcc48b3cbf7344dc29adce4fba686a115740`（k27 0082，`kernel-k273-0082-s0001-native.macho` `f5727b66be57ef4fb0cfb74a3df473e2a6ea4b5a966aa6bd3ed3fe942ebd29dd`，27,672,248 B，`K27_TREE_TOP=0081 tooling/k273/prepare-k27-tree.sh 0066` + `build-k273-image.sh`，`logs/build-ul105-restartwdt.log`）。`kernel.macho.adt` 与装机集逐字节相同（`ece24fd1...`：`piano-k27-ul96identity.adt` 重切同一份启动词尾巴，本机 root-matching/owner-systemos-uuid 不变），trust cache 仍是 `688a1a9b35b5`（kext 集未动），700 B 启动行逐字节相同，store `linux_data` LBA 117735999-124027647、seed `b2583ea517732505` 绑定不变。scp 回 Windows 后 `Get-FileHash` 一致。主机侧 `test-piano-halt.sh`/`test-piano-guard.sh`/`test-piano-pm.sh` 全绿；板上未跑。`ul104-restartpanic` 作为诊断线保留：0082 已经把「停住 32 s 自动复位」变成默认，ul104 不再需要刷。 |


## 2026-12-04 14:5x fullscreen harness with the animation instruments

| File | Size | SHA-256 | Notes |
|---|---|---|---|
| `out/fs-loop/piano-fs-loop` | 99,600 | `c8708fd5eba146dfc3095cf1416d7fdc0d696e71e670b53726fcd3a996502e1b` | Built on `mac-lan` (`Darwin 27.2.1`) from `tooling/native/piano-fs-loop.m` with `clang -fobjc-arc -framework AppKit -framework AVFoundation -framework QuartzCore -framework CoreVideo -framework CoreMedia -framework WebKit` (CoreMedia is needed for `CMTimeGetSeconds`/`kCMTimeZero`), scp'd back and hashed the same. Adds `-P` (20 x 100 ms buckets of the display link after each mark, against the machine's own median), `-F` (the page's own `fullscreenElement`, polled at 250 ms - element fullscreen tells AppKit nothing), `-T <s>` with repeatable `-E <js>` (ask the page for a control's computed style), and `fs: transition <kind> <ms> frames <n> of <owed>`. Supersedes `61a86d4ddd7f...`; `tooling/native/fullscreen-leg.ps1` and `pulse-controls-check.ps1` now read the expected hash from `out/fs-loop/piano-fs-loop.sha256` and redeploy by hash. Judged on `mac-lan` (buckets `min 5 med 6` at 60 Hz, `-C` reaching the page's own handler); on the tablet not yet run. |

## 2026-12-04 15:3x ul106-touchinject：ul105 的启动词尾多一条 `piano-touch-inject=1`

| File | Size | SHA-256 | Notes |
|---|---|---|---|
| `out/persistent/ul106-touchinject.img` | 1,073,741,824 | `4024e9077b92ae94b594b6f29265e7133c0bbad921202665b56351d2519f3383` | 基 `ul102-rootuuid.img`（`fbd8683f...`），构建机 `mac-lan:~/Codex/upstream-tip`，命令与 ul105 同、只多一个 `--arg piano-touch-inject=1`：`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul102-rootuuid.json --entry macos --name ul106-touchinject --root-part linux_rootfs --kc out/k27/kc-k27-native.bin --adt out/adt/piano-k27-ul96identity.adt --arg piano-touch-inject=1 --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`，exit 0（Mac 侧 `logs/esp-ul106-touchinject.log`）。与 `ul105-restartwdt.json` 逐字段对比只有一处实质差异：`EFI/UniXNU/Payloads/kernel.macho.adt` 由 `ece24fd1...` 变 `8043b44e...`，启动词尾巴 962 B→983 B（多出的正是这一条参数）；kernel.macho（k27 0082 `935c0ea8...`）、trustcache `688a1a9b...`、seed `b2583ea5...` 与 store `linux_data` LBA 117735999-124027647 绑定全部同哈希。用途：PianoTouch 只在 `piano-touch-inject=1` 时登记 `machdep.piano_touch_inject`（`package/PianoTouch/PianoTouch.cpp:248`、`:884`；脚本格式 `package/PianoTouch/TouchInject.h`，面板像素 kPanelW=3200、kPanelH=2136），这是没有人按玻璃时进入 Safari 元素级全屏的唯一手段（`docs/results-2026-12-04-a-wkwebview-hands-out-no-requestfullscreen-for-a-div-so-element-fullscreen-needs-the-glass.md`）。诊断集，不接替日常线：`daily-checks.ps1` 见到注入活着就把触摸轴判据判 FAIL。scp 回 Windows 后 `Get-FileHash` 一致。未刷、未上板。 |


## 2026-12-04 16:5x harness ??????? epoch???????? `control-on-panel-check.ps1`?built, to be run?

| File | Size | SHA-256 | Notes |
|---|---|---|---|
| `out/fs-loop/piano-fs-loop` | 100,000 | `a8a833d8d554441545af885e9a060aa693867a21842fc89b571ef37f80276578` | ? `mac-lan`?Darwin 27.2.1?? `tooling/native/piano-fs-loop.m` ?????????`-fobjc-arc` + AppKit/AVFoundation/QuartzCore/CoreVideo/CoreMedia/WebKit??scp ?????????`out/fs-loop/piano-fs-loop.sha256` ???????`fullscreen-leg.ps1`?`pulse-controls-check.ps1` ????????????? `c8708fd5?` ?????? `-E` ???? `fs: view backing x= y= w= h= top= scale= screen=`?web ?????????????`top` ??????????????????`fs: start` ??? `fs: click issued` ?? `epoch=`?????????????? shots ??????????????????`fs: start` ???????? build Mac ?????`x=400 y=276 w=2200 h=1400 top=124 scale=2.00 screen=2880x1800`???????? css `502,501 36x22` ?????? `(1404,1126)-(1476,1170)`?????? `tooling/native/tests/test_control_box.py` ???**????????** |
| `tooling/native/control-box.py` + `tooling/native/tests/test_control_box.py` | - | - | ??????????????????harness ???????????????? shown/hidden ???????????????**?????????**???????????? bar ????? `rgba(0,0,0,0)`?`backdrop-filter: none`???????????????????????????? = PASS????????? = FAIL???????????????????????????? = FAIL?bar ???????????? = UNKNOWN???????????? 7 ?????? |
| `tooling/native/control-on-panel-check.ps1` | - | - | ???????? layout?? `-E` ????? `BAND`/?? `BTN` ? css ??`CLICK`????????? view ???????? `-C`???????? ? ???bar ??????????????????????shots ???????`gop-shot` ? 800 ms???? `date +%s`??1-3 s ? shown?5-7 s ? hidden?`-Fullscreen` ??????????????? `-H` ???????????????????????????????????????????????????? 09:00-22:00 ???`daily-checks.ps1 -Controls` ????????? `page bar on the panel (window|element fullscreen): PASS|FAIL`???????????? parked???? |

## 2026-12-04 18:1x ul108-damage0：ul105 的启动词尾多两条（注入 + 关掉 damage 拷贝）

| File | Size | SHA-256 | Notes |
|---|---|---|---|
| `out/persistent/ul108-damage0.img` | 1,073,741,824 | `31f0d961cefb592f668c791c9eaa2a5cee7906ea12d3b0a7ba7061a7ca223a01` | 基 `ul105-restartwdt.json`（内核集合已是 k27 0082 `935c0ea8...`），构建机 `mac-lan:~/Codex/upstream-tip`，命令 `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul105-restartwdt.json --entry macos --name ul108-damage0 --root-part linux_rootfs --kc out/k27/kc-k27-native.bin --adt out/adt/piano-k27-ul96identity.adt --arg piano-touch-inject=1 --arg native-gop-display-damage=0 --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`，exit 0（Mac 侧 `logs/esp-ul108-damage0.log`）。700 字节 macOS 启动行逐字节不变，`/chosen` 尾巴 962 B→1011 B，两条参数都在（macos 与 macos-diag 两个条目各一次）；kernel.macho、trustcache、seed、store 绑定与 ul105/ul106 同哈希。scp 回 Windows 后 `Get-FileHash` 一致。用途：白色控件不悬停不上屏的第三种解释——damage 拷贝只重算脏区（`NativeGopDisplay.cpp:960`，2026-11-12 起默认开），脏区没带上的那一块就永远不会被写；这一集把该规则关掉，A/B 只此一个变量。`tooling/native/chain-damage-ab.ps1` 跑这一臂，并在计时之前先要求驱动自己那条规则行（`damage copies off (native-gop-display-damage=0)`，`NativeGopDisplay.cpp:1063`）出现。诊断集，不接替日常线：带 `piano-touch-inject=1`，触摸轴判据按注入集判 FAIL。未刷、未上板（板子停在一个用户态应答通道已死的启动里，解开的唯一动作是长按电源键）。同一提交把 `ul49-defer0` 的旧结论改正：那条参数其实被解析了，是 flip 模式在 `NativeGopDisplay.cpp:1032` 覆盖 `fDefer`，被读成"参数没到驱动"的统计行打印的是覆盖后的值（`docs/results-2026-12-04-the-defer-arm-did-not-fail-to-land-because-flip-mode-picks-the-completion-rule.md`）。 |

上一节（16:5x harness 三行）的中文正文在写入时按本机 ANSI 代码页落盘，汉字已变成 `?`，无法从文件里恢复；那三行只剩 ASCII 部分可读，引用前先看 `tooling/native/control-box.py`、`control-on-panel-check.ps1` 与对应的 results 文件。

## 2026-12-04 18:1x ul109-damage0：damage 臂换成三条参数（多钉一条 `native-gop-display-vbl=2`，ul108 撤回）

| File | Size | SHA-256 | Notes |
|---|---|---|---|
| `out/persistent/ul109-damage0.img` | 1,073,741,824 | `9b22e90cd6352ebf7b898cec429a32327f4b3b5f1d12b874c2d54f5577b4454c` | 基 `ul105-restartwdt.json`（k27 0082 `935c0ea8...` 内核集合），构建机 `mac-lan:~/Codex/upstream-tip`，命令同 ul108 那条但多 `--arg native-gop-display-vbl=2`：`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul105-restartwdt.json --entry macos --name ul109-damage0 --root-part linux_rootfs --kc out/k27/kc-k27-native.bin --adt out/adt/piano-k27-ul96identity.adt --arg piano-touch-inject=1 --arg native-gop-display-damage=0 --arg native-gop-display-vbl=2 --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`，exit 0（Mac 侧 `logs/esp-ul109-damage0.log`），700 字节 macOS 启动行逐字节不变，尾巴 962→1036 B，三条参数在 macos 与 macos-diag 两个条目各出现一次；scp 回 Windows 后用 .NET SHA-256 核对一致。为什么要多发这一发：`native-gop-display-vbl` 的默认值是 `fDamageMode ? 2 : 1`（`NativeGopDisplay.cpp:972`），所以只加 `damage=0` 会顺手把 VBL tick 的空闲停摆（`fVblIdleStop`，`:977`）也关掉——那一臂就不是单变量了，卡顿要是好了也说不清是谁的功劳。多钉一条 `vbl=2` 之后，与 ul106（damage 开、vbl 默认也是 2）只差 damage 一条。`ul108-damage0`（`31f0d961...`）因此撤回：从未刷写，两侧文件已删，只在本节与 18:1x 那节留下记录；`tooling/native/chain-damage-ab.ps1` 的默认集已经指向 ul109。诊断集，不接替日常线。未刷、未上板。 |
| `out/persistent/ul112-damage0.img` | 1,073,741,824 | `0507920dc1749ed0db118c4da15f7a55b4881897928f19dcc3be47a1ca666886` | 基 `ul110-audioguard.json` 的 `macos` 条目（payload 逐字节），加 `native-gop-display-damage=0`：白色控件那一臂，同时仍带音频保护。store 在 `linux_data` LBA 117735999，seed `b2583ea517732505`。构建在 Mac（`logs-ul112-build.log`），未上板 |

## 2026-12-05 01:5x ul113-budget：k27 0083 的重启预算 + damage 臂 + 音频保护，第一次三道门都过

| File | Size | SHA-256 | Notes |
|---|---|---|---|
| `out/persistent/ul113-budget.img` | 1,073,741,824 | `9f0af4137cecd1c25956804a42829524fb5340caa82db09bbdbaeaac757b3a1a` | 基 `ul112-damage0.img`（`0507920dc1749ed0...`）的 `macos` 条目，构建机 `mac-lan:~/Codex/upstream-tip`（tip 对齐后重建的 kc），`--root-part linux_rootfs`、`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json`，store 仍绑 `linux_data` LBA 117735999-124027647、seed `b2583ea5...`，`line_bytes=700`、`/chosen` 尾巴 1018 B。覆盖两处：kc `kc-ul113a.bin` `f8af85060b3e113c6add106c4962cf79b837bcbecefea79e20a9bf37cec64c99`、adt `piano-k27-ul113a.adt` `ff5b2e2367105afa583ea577493c2939473bf718b81e5e4ee7728a28d59a914a`；进镜像后 `kernel.macho=f8af85060b3e113c...`、`kernel.macho.adt=e19d21f991941be7...`、trustcache `688a1a9b35b521de...`（与 ul110/ul112 同）。尾巴里 `native-gop-display-damage=0` 与 `piano-audio-guard-recover` 都在；没有 `piano-restart-wdt*` 参数是设计如此：0082 的自持看门狗与 0083 的重启预算（`patches/k27/0082-*`、`patches/k27/0083-*`，预算=piano-restart-failover 秒数，超了就停止喂狗让 32 s 咬）都是默认开，`piano-restart-wdt=0` / `piano-restart-wdt-budget=0` 才是退路。三道门：`check-daily-args.py` PASS（含新加进 required 的 `piano-audio-guard-recover=3`）、`check-image-carriers.py` 三条全 CARRIED（audio-guard-verdict、audio-charger-hold、damage-copies-off）、`Get-FileHash` 与 Mac 侧一致。状态：未刷，由 `flash-on-arrival -Esp out\persistent\ul113-budget.img -Expect 9f0af4137cecd1c25956804a42829524fb5340caa82db09bbdbaeaac757b3a1a -Tag ul113` 盯 fastboot，写完之后 `chain-after-write -Tag ul113 -Prefix ul113acc` 接验收。它要治的那件事本机第一手复现过两次：一次 shutdown 重启把内核留在「活着但没有用户态」，0082 的无界喂狗让 park 一直不被 32 s 看门狗咬断（`docs/results-2026-12-04-midnight-a-restart-asked-for-on-ul110-parks-the-board-twice-and-no-watchdog-bites.md`）。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。

## 2026-12-05 02:0x ul114-touchinject：注入集重建在当前 payload 上（ul106 缺音频保护，不再用来判分）

| File | Size | SHA-256 | Notes |
|---|---|---|---|
| `out/persistent/ul114-touchinject.img` | 1,073,741,824 | `7cc00e8af2e1d9e3ea8c5ed1af2630b55810eac0793bcf5018d9d9aac406a839` | 基 `ul113-budget.img`（`9f0af4137cecd1c2...`）的 `macos` 条目，构建机 `mac-lan:~/Codex/upstream-tip`，命令 `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul113-budget.json --entry macos --name ul114-touchinject --root-part linux_rootfs --kc out/k27/kc-ul113a.bin --adt out/adt/piano-k27-ul113a.adt --arg piano-touch-inject=1 --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`，exit 0（Mac 侧 `logs/esp-ul114-touchinject.log`）；scp 回 Windows 后 `Get-FileHash` 一致。与 ul113 只有 `2 个文件不同`：`EFI/UniXNU/Payloads/kernel.macho.adt`, `EFI/UniXNU/unixnu.toml`；macOS 启动行逐字节相同，`/chosen` 尾巴 1039 B，里面 `piano-touch-inject=1`、`native-gop-display-damage=0`、`piano-audio-guard-recover` 三条都在；store 仍绑 `linux_data` LBA 117735999-124027647、seed `b2583ea5...`。门：`check-daily-args.py` PASS、`check-image-carriers.py` 三条 CARRIED。用途：PianoTouch 只在 `piano-touch-inject=1` 时登记 `machdep.piano_touch_inject`（`package/PianoTouch/PianoTouch.cpp:248`、`:884`，脚本格式 `package/PianoTouch/TouchInject.h`），这是没人按玻璃时进入 Safari 里 B 站自己那个全屏键的唯一无人值守手段（`tooling/native/hid-tap.ps1` + `element-fullscreen-round.ps1`）。**为什么重发一份**：`ul106-touchinject.img` 是 ul105 payload，镜像级检查读它两枚 guard needle 全 MISSING，在它上面跑全屏轮只会读一个说不出静音在哪一侧的驱动（`docs/results-2026-12-05-the-image-is-what-carries-a-fix-so-the-bytes-are-now-checked-before-the-cable-is.md`）；ul106 从未刷写，留档不判分。诊断集，不接替日常线：`daily-checks.ps1` 见到注入活着就把触摸轴判据判 FAIL，`tooling/native/chain-ul106.ps1` 跑完会把日常集（ul113）写回。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。


## 2026-12-05 03:4x ul115-failover??????????? loader ?????????????

????? `docs/results-2026-12-05-ul113-did-read-its-restart-budget-and-still-parked-without-an-arm-line-what-the-console-actually-says.md`?
k27 0066 ? ADT ????? boot-args?`PE_parse_boot_argn` ???????? `MERGED_MAX` 4095??1023 ?????? sysctl ??????
`logs/usb-console/ul113-first-com.log` ???????? ul113 ???? `piano-restart-failover=120`???????????
????? `ul113-budget.img`????????????????????

| File | Size | SHA-256 | Notes |
|---|---|---|---|
| `out/persistent/ul115-failover.img` | 1,073,741,824 | `dd60b0af88e1710f2d60ddd0c07d7a5ae719d0a14d9eee121e97858fde21ac76` | ? `ul113-budget.img`?`9f0af4137cecd1c2...`?? `macos` ?????? `mac-lan:~/Codex/upstream-tip`????? `--arg`?`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul115 ???? ul113-budget.json ... --name ul115-failover`???? `logs/esp-ul115-failover.log` ??????exit 0?builder ? payload `Payloads/` ?????????????????loader ? 700?727 B??? 1018?991 B????? 1697 B?`piano-restart-failover=120` ????????? 1194??? loader ??? 618???????`check-daily-args.py` PASS?`check-image-carriers.py` ?? CARRIED?scp ? Windows ? `Get-FileHash` ???`dd60b0af88e1710f2d60ddd0c07d7a5ae719d0a14d9eee121e97858fde21ac76`??`NOT_FOR_INSTALL`? |


## 2026-12-05 04:5x 流式 clip：给“白色控件”这一条准备的第二份 fixture 素材

| File | Size | SHA-256 | Notes |
|---|---|---|---|
| `out/native-tools/piano-1080p30.m4s` | 1,018,940 | `7327026b413bb4d2c383b7917031e554c8be7fb17c6074cbff73b26fa6562fcc` | 由 `out/native-tools/piano-1080p30.mp4`（1,019,562 B）在 `mac-lan:~/Codex/upstream-tip/out/native-tools` 上 `ffmpeg -v error -y -i piano-1080p30.mp4 -c copy -an -movflags frag_keyframe+empty_moov+default_base_moof -f mp4 piano-1080p30.m4s` 出，同帧同流（`h264 High@4.0`，无音轨），只换容器形状。用途：`tooling/native/assets/video-overlay-repro.html?mse=1` 用 MediaSource 喂同一段画面，`overlay-controls-check.ps1 -Mse` 把两条 bar 的像素和 `<video src>` 那一臂对比，判决“控件没上屏”是视频通路还是 alpha。构建产物，不进 git；板端落 `/Users/Shared/piano-1080p30.m4s`，由脚本一次 scp。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。 |


## 2026-12-05 04:4x 0084 内核链好了，集合没出：布局重排后指针检查先拦住

| File | Size | SHA-256 | Notes |
|---|---|---|---|
| `out/k273/k27-tree/out/k27/kernel-k273-0084-s0001-native.macho`（在 `mac-lan:~/Codex/upstream-tip`） | 27,672,584 | `0af9ef4d0438950cef3ceed28c5c74c0c5672e58cae342e7c8afd79b7c002f7c` | 0084 的 park 诊断内核：`reboot_kernel` 入口打 `howto`、`arm()` 三条早退各打一行。构建机上的 `out/k273/k27-tree/out/k27/xnu` 就是装机的 0083 那棵树（`.piano-series`=0066 之后是工作区改动，`osfmk/arm64/machine_routines.c` 里有 0083 的 `armed for the`），0084 早在上一轮就 `git apply` 进去了，所以这次只是增量重链（`K27_VARIANT=native JOBS=8`）。链好的 macho 里 `reboot_kernel entered`、`armed for the`、`already started by` 各命中 1 次。比 0083 大 72 B，`k27/kc27-layout.py` 因此把 `__TEXT_EXEC` 从 `0x49d0000` 挪到 `0x49c0000`、`__KLDDATA`/`__DATA` 各挪一页；按新地址重链后 `PIANO_KC_ONLY=1 K273_KERNEL=... bash tooling/k273/build-k273-image.sh` 在 `pointer at 0xfffffff00c8a0018 is outside __DATA_CONST/__DATA` 处停下，`out/k27/kc-k27-native.bin`（Dec 5 00:37）与装机用的 `kc-ul113a.bin` 逐字节未动。**`segaddrs.sh` 已改回 `0x49d0000` 原值**，日常线的输入没被这次尝试污染。下一发要么用 0083 的地址直接链 0084（多出的 72 B 走 `ok` 余量），要么先查那条指针检查是不是本来就对重建的 kext 报。`NOT_PACKAGED_NOT_FOR_INSTALL`。 |


## 2026-12-05 04:5x ul120-armtrace：日常线 + 注入 + 0084 的 park 痕迹，三道门全过

| File | Size | SHA-256 | Notes |
|---|---|---|---|
| `out/k273/k27-tree/out/k27/kernel-k273-0084-s0001-native.macho`（`mac-lan:~/Codex/upstream-tip`） | 27,672,584 | `c71fe3d0c6206731c6c9b344328df06408ed92154026eb6d3f2698ae12e17ce5` | 装机的 0083 内核 + 0084 的两处打印，`K27_VARIANT=native JOBS=8`、`segaddrs.sh` 用装机原值（`__TEXT_EXEC 0x49d0000`）。第一次跑用 `kc27-layout.py` 重排出来的新地址链，`PIANO_KC_ONLY=1` 的集合构建停在 `pointer at 0xfffffff00c8a0018 is outside __DATA_CONST/__DATA`；改回原地址后同一内核 `exit=0`，哈希也和第一次未重排那次一致（可复现）。比 0083 大 72 B，原地址的余量吃得下。 |
| `out/k27/kc-ul120-armtrace.bin`（同一台） | 115,130,368 | `20eecfb91598b2fa016b3854d5e4216236fc5b1f48ec71ebca19f862e4095385` | 与装机的 `kc-ul113a.bin` 同尺寸；needle：`reboot_kernel entered`=1、`armed for the`=3、`charger blips held`=1、`live: speaker: STOPPED:`=1、`already started by`=1（最后一枚是 0084 新加的）。 |
| `out/persistent/ul120-armtrace.img` | 1,073,741,824 | `3f1e2b7971c4a23ce0be98700808765b1e2c64b3283b9f7209f088936a0cdc97` | 基 `ul113-budget.img` 的 `macos` 条目 + 新 kc + `--arg piano-touch-inject=1`，命令 `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul113-budget.json --entry macos --name ul120-armtrace --root-part linux_rootfs --kc out/k27/kc-ul120-armtrace.bin --adt out/adt/piano-k27-ul113a.adt --arg piano-touch-inject=1 --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`（Mac 侧 `logs/esp-ul120-armtrace.log`）；macOS 启动行 700 B 与 ul113 逐字节相同，store 绑定与 seed 不变。门：`check-daily-args.py` PASS、`check-image-carriers.py` audio-guard-verdict / audio-charger-hold / damage-copies-off 全 CARRIED，新增的 `restart-arm-trace`（`reported`）在 ul120 上 CARRIED、在 ul113 上 MISSING。scp 回 Windows 后 `Get-FileHash` 一致。用途：长按电源让 ABL 出现后由 `flash-on-arrival -Tag ul120`（PID 79652）写进去，一发自带注入（真页面全屏轮的前提）与 park 痕迹。为什么不是 ul114：ul120 是 ul114 的超集（同基、同注入、多 0084 打印）。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。 |

## 2026-12-05 05:4x ul121-resetdoor：日常线 + 注入 + 0084 痕迹 + 控制台 reset 的看门狗兜底（构建完成，待发）

| 产物 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/k27/kc-ul121-resetdoor.bin`（Mac） | 115,130,368 | `8413ac8acc4aace329c2200011f0a095acbfc82a4a3d649caaa1abf490552bb0` | 与 ul120 同一棵树、同一内核（`kernel-k273-0084-s0001-native.macho` `c71fe3d0…`），只多 PianoDwc3 的 reset 兜底。`usb-console reset` 在集合里 1 处命中（0x906f5e5 那枚字符串），即 `piano_watchdog_hold/holders/enabled/freeze_pings/ping` 与 `piano_restart_failover_arm` 在 KC 链接期全部解析——这一发把"door 编进去了但链不上"的风险消掉。Mac 侧 `logs/kc-ul121-resetdoor.log`（`PIANO_KC_ONLY=1`）。 |
| `out/persistent/ul121-resetdoor.img` | 1,073,741,824 | `39984e1ae45c73e9a63078fe9db30b16ded8350308c78e688344d637040225ce` | 配方与 ul120 逐字相同（`--base out/persistent/ul113-budget.json --entry macos --root-part linux_rootfs --adt out/adt/piano-k27-ul113a.adt --arg piano-touch-inject=1 --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data`），只换 `--kc`；构建记录说 macos 条目 700 B byte-for-byte、store 绑定不变、dropped 0 files。Windows 侧 `out\persistent` 里的这份与 Mac 同 sha（已回传校验）。carrier 检查：`audio-guard-verdict`、`audio-charger-hold`、`damage-copies-off`、`restart-arm-trace`、`console-reset-door` 全 CARRIED；同一检查在 `ul120-armtrace.img` 上对 `console-reset-door` 如实 MISSING。 |

装机顺序：ul121 是下一次 ABL 窗口要写的那一发（flash-on-arrival -Tag ul121，预算到约 11:15），ul120 留作回退。理由记在
`docs/results-2026-12-05-the-consoles-reset-took-the-command-and-nothing-ended-the-boot-now-the-driver-takes-the-watchdog.md`
末段：door 只在 reset 路径上生效，不参与 0084 那些行的产生，也不会自己动健康启动的看门狗，所以两件事在一发里没有互相掩盖的风险，省一次长按。



## 2026-12-06 03:3x ul132-normalreset / ul133-failoverreset??????? boot guard?120 s ???? psci reset????????

| ?? | ?? | SHA-256 | ?? |
| --- | --- | --- | --- |
| `out/persistent/ul132-normalreset.img` | 1,073,741,824 | `7f747c18aeb3d50c8544ed5242ceb5a79e54f96a92405417bb58c37a4142b3ae` | ul130 ? macos ???? `piano-reset-to`?0057 ?????boot guard ???????? SDAM ????? bootloader????? `machdep.piano_boot_guard`?`healthy ... restart reason bootloader (kept: piano-reset-to)`????????????? ABL????????? normal???????????? macOS?`macos-diag`?240 s?? `fastboot` ???? `piano-reset-to=bootloader`?? ABL ??????? |
| `out/persistent/ul133-failoverreset.img` | 1,073,741,824 | `ab6df823e93a8e3aee642db223ff58fc70abf8193c29b8d8d72ba01e0e6cb187` | ? ul132 ????? `piano-restart-failover-panic=1`?0080 ? panic ???????????? nested panic?????????????`docs/results-2026-12-06-reboot-kernel-is-reached-panics-before-its-first-halt-stage-and-the-parked-boot-keeps-printing.md`???????? `piano_psci_reset()` ?????????????????????????2026-12-04 ?? 72 s/73 s?????????`cmdlines/macos` ?? `piano-boot-guard=180`?700 B??`boot_args_split/tail` ? `piano-restart-failover=120`? |

???? `mac-lan:~/Codex/upstream-tip` ? `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul130-failoverdiag.json --entry macos --switcher --root-part linux_rootfs --out out/persistent`
??????? profile ? store ??????????? LBA 117998394?????? GPT ? 117735999???? 12-05 ??"?? LBA"???????
?????? parked restart?????????????? ABL ???? ul133?

## 2026-12-06 07:1x kernel 0085 (stackshot gives up instead of panicking the shutdown)

| 产物 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/k273/k27-tree/out/k27/kernel-k273-0085-s0001-native.macho`（`mac-lan:~/Codex/upstream-tip`） | 27,672,576 | `4af0dbcf7b90563ed2e99e08d03bb65abba93bf417c36f3e46671f2ef3c24d31` | 0084 装机内核 + 0085 的 stackshot 弃权路径（`patches/k27/0085-...stackshot...patch`，`git apply` 进 `out/k273/k27-tree/out/k27/xnu`）。`K27_VARIANT=native JOBS=8 bash build-k27-piano.sh` 增量重链（`logs/kernel-0085.log`），未剥符号的 macho 里 `piano-stackshot` 命中 2 次（两条弃权 printf）。比 0084 小 8 B，段地址沿用 0084 的原值，`segaddrs.sh` 未动。KC 输入：`PIANO_KC_ONLY=1 bash tooling/k273/build-k273-image.sh`（`logs/kc-ul134-stackshot.log`）。`BUILT_NOT_ON_DEVICE`。 |
| `out/k273/k27-tree/out/k27/kernel-k273-0086-s0001-native.macho`（`mac-lan:~/Codex/upstream-tip`） | 27,672,784 | `22652ea72fd63f9f3200a3581ec5415552dac6fb74e842efc5256b9e51057a65` | 0085 内核 + 0086 的门（`patches/k27/0086-*`，`a092cc7a`）：`machdep.piano_restart_started=2` 先 claim 再用内核自己的 `piano_set_restart_reason` 写 bootloader。重链走 0085 那套手工流程（`/tmp/kernel-0086.sh`、`logs/kernel-0086.log`；`prepare-k27-tree.sh` 按"每 patch 一提交"认账，我们的树是暂存态，0067 因此报 `does not apply`）。比 0085 大 208 B，`kc27-layout.py` 量过不抱怨，needle `piano-stackshot:` x2 与 `piano-restart-word: the bootloader reason` x1 都在。`BUILT_NOT_ON_DEVICE`。 |
| `out/k27/kc-ul135-0086.bin`（`mac-lan:~/Codex/upstream-tip`） | 115,130,368 | `5c4b43c465cd0805c41cf1c0523050056a740e2c3835b0b29d46f6d595a45076` | `PIANO_KC_ONLY=1 bash tooling/k273/build-k273-image.sh`（`logs/kc-ul135-0086.log`，选中的 kernel 就是 0086）；PianoDwc3 的门改走内核 writer（`package/PianoDwc3/PianoDwc3.cpp` monitorReset），KC 里 `written by the kernel (ABL fastboot after this reset)` 命中 1 次，已进 `configs/image-carriers.json` 的 reported（`kernel-writer-door`）。`out/adt/piano-k27.adt` 没被这一步重写，所以沿用 `piano-k27-ul113a.adt`。`check-kext-imports` 剩下的 unresolved 全是 IOHIDDevice/IONetwork* 这类 family 库符号，`kernel_sysctlbyname` 不缺货。 |
| `out/persistent/ul135-doorwriter.img` | 1,073,741,824 | `39cb1cfbc33129c0ec34cbe73af22db5da52bb6e18e0e71fcd1f9eb9f3773986` | 基 `ul133-failoverreset.img`（`ab6df823...`）的 `macos` 条目逐字沿用，只换 kc/adt：`--base out/persistent/ul133-failoverreset.json --entry macos --root-part linux_rootfs --kc out/k27/kc-ul135-0086.bin --adt out/adt/piano-k27-ul113a.adt`，`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855.json` 必须给（不给 `common.DATA_LAST` 停在参考机的 124552186，`check_store_size` 就会把窗口算成 117998394 而不是 117735999 并拒绝）。store 仍绑 linux_data LBA 117735999-124027647、seed `b2583ea5...`、`line_bytes=700`。`check-daily-args` PASS，七条 carrier 全 CARRIED。回退是 `ul134-stackshot.img`（`eef05ab8...`，只带 0085）。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。 |

## 2026-12-06 09:3x kernel 0087（重启途中的 panic 走实测可用的复位）与 ul136

| 产物 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/k273/k27-tree/out/k27/kernel-k273-0087-s0001-native.macho`（`mac-lan:~/Codex/upstream-tip`） | 27,673,520 | `1c8806dbf3d0276e1a37460d78ed8c9056bca3a1dc250fb94c16b8c57af7acf5` | 0086 内核 + `patches/k27/0087-*`（`dbeed289`）：`piano-panic-reset-ms`（默认 0，装机集给 1500）让 `panic_spin_forever()` 在重启已开始且超时后调用 `piano_psci_reset()`，而不是永远自旋。函数必须放在 `osfmk/arm64/machine_routines.c` 里 `static uint32_t piano_psci_halt_on` 之后：早先插在 0086 函数尾（约 1541 行）编译报 `use of undeclared identifier 'piano_panic_reset_ms'`，因为 TUNABLE 在 1554 行之后。重链仍是 0086 那套手工流程（`/tmp/kernel-0087.sh`、`logs/kernel-0087.log`）。比 0086 大 736 B。`BUILT_NOT_ON_DEVICE`。 |
| `out/k27/kc-ul136-0087.bin`（`mac-lan:~/Codex/upstream-tip`） | 115,130,368 | `0f5b62326860eee8b741377c4148be880da037160260147aa22c1f849ce8e12a` | `PIANO_KC_ONLY=1 bash tooling/k273/build-k273-image.sh`（`logs/kc-ul136-0087.log`，选中的 kernel 是 0087）；沿用 `out/adt/piano-k27-ul113a.adt`。 |
| `out/persistent/ul136-panicreset.img` | 1,073,741,824 | `eac13b6bb780e9c845f186eed9f15c24ff2e59b28ed223601146fb4ec5afadf6` | 基 `ul133-failoverreset.json` 的 `macos` 条目，只换 kc/adt：`--entry macos --root-part linux_rootfs --kc out/k27/kc-ul136-0087.bin --adt out/adt/piano-k27-ul113a.adt`，`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855.json`。`configs/daily-boot-args.json` 的 opt_in 加了 `piano-panic-reset-ms=1500`，`check-daily-args` PASS，`check-image-carriers` 的 `panic-reset-during-restart`（首命中 `0xe392b9e`）与 `kernel-writer-door`（`0x906f6ad`）全 CARRIED，`test-image-carriers.py` 全绿（两条都进了 `restart_only`：只有重启才打印）。Windows 副本同 sha 已校验。回退是 `ul135-doorwriter.img`（`39cb1cfb...`）与 `ul134-stackshot.img`（`eef05ab8...`）。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。 |

## 2026-12-06 10:0x ul137-switcher：ul136 少了平板端菜单的三个动作

| 产物 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/persistent/ul137-switcher.img` | 1,073,741,824 | `ffa1f769da624d8b9f303793a6b0882d254c3b71f0b9fb64969a994a1b18bed6` | 与 ul136 同一 KC（`0f5b6232…`）与 adt，只差 `--switcher`：`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul133-failoverreset.json --entry macos --root-part linux_rootfs --kc out/k27/kc-ul136-0087.bin --adt out/adt/piano-k27-ul113a.adt --arg piano-panic-reset-ms=1500 --name ul137-switcher --switcher`（`mac-lan:logs/esp-ul137-switcher.log`）。ul135/ul136 那条命令没带 `--switcher`，`config_text(...)` 因此没拼上 `SWITCH_ACTIONS`：ul133 的 `unixnu.toml` 3435 B 里有 `android` / `android-default` / `macos-default` 三条 action（15 行），ul136 的 3134 B 里没有（逐行 diff 只见这一段）。刷 ul136 会把平板端菜单的三个动作抹掉，`device-switch-round`（设备内切换那一行）必红，所以刷之前换成 ul137。`check-daily-args` PASS、九条 carrier 全 CARRIED；第一遍重建漏了 `--arg piano-panic-reset-ms=1500`，`check-daily-args` 把它报成 `opt_in (unset)` 才发现——这条 opt_in 的报法救了一次。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。 |

| `out/native-tools/piano-metal-devices`（`mac-lan:~/Codex/upstream-tip`） | — | `a4b3d7bf051bf7a9c8f5e66ef77cdbb68c73b13c20dceefbeb9f0199f2c70d3e` | `clang -framework Foundation -o out/native-tools/piano-metal-devices tooling/native/piano-metal-devices.m`。把 SkyLight 选合成器那一问变成一行读数：`MTLCopyAllDevices` 里第一台设备的 `-acceleratorPort`（0 就是软件合成，`docs/drivers/soft-metal.md:1`）。Metal 用 dlopen、两个 selector 用运行时查，所以不需要私有头也不需要链 Metal。在 Mac 上自测：`device name=Apple M1 registryID=4294968943 acceleratorPort=answered 11267`，verdict 说硬件合成可达——也就是这台工具对"0 = 软件"的判法是真在数端口，不是永远报软件。板子上该由 `tooling/native/gpu-device-probe.ps1` 跑它，先 scp 到 `/Users/Shared/piano-metal-devices`（与 piano-pointer 同一套路）。`BUILT_NOT_ON_DEVICE`。 |

## 2026-12-06 15:0x ul138-restartlock：重启不再死在自己的重启闹钟上（k27 0088）

| `out/persistent/ul138-restartlock.img` | 1,073,741,824 | `5c7a0030f20c4532beeda48cea4b0156ff064c1d0f88d3dbc43517f37624e5b7` | 基 `out/persistent/ul137-switcher.json`，构建机 `mac-lan:~/Codex/upstream-tip`。内核 0088 = `out/k273/k27-tree/out/k27/kernel-k273-0088-s0001-native.macho` `9b6e6f87eecd1cce...`（0087 是 `1c8806dbf3d0276e...`；`logs/kernel-0088.log`，build-k27-piano.sh 直连 0088 的机器码），KC `out/k27/kc-ul138-0088.bin` `d3bc85d83136d319...`（`PIANO_KC_ONLY=1`，`logs/ul138-build.log`），ESP `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul137-switcher.json --entry macos --root-part linux_rootfs --kc out/k27/kc-ul138-0088.bin --adt out/adt/piano-k27-ul113a.adt --name ul138-restartlock --switcher`（同 log，STEP_EXIT=0）。启动行与 ul137 逐字不动：`check-daily-args.py` PASS、九条 carrier 全 CARRIED（`restart-arm-trace` 0xe3e1dcf、`console-reset-door` 0x906f7a5）、`piano-panic-reset-ms=1500` ok。只换内核这一件事：0088 把 `kernel_thread_start` 从 `piano_failover_lock` 里搬出来，因为 ul137 的 `shutdown -r` 每次都死在 `lock_mtx.c:184`（`docs/results-2026-12-06-a-restart-on-ul137-panics-on-its-own-failover-thread-and-the-host-cannot-reach-the-board.md`）。Windows 侧 `Get-FileHash` = `5c7a0030...`，与 Mac 一致。装机窗口：`flash-on-arrival.ps1 -Esp out\persistent\ul138-restartlock.img -Expect 5c7a0030f20c4532beeda48cea4b0156ff064c1d0f88d3dbc43517f37624e5b7 -Tag ul138 -Minutes 240`（15:09:44 起守 fastboot，`logs\ul138-arrival.log`）。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。

## 2026-12-06 17:0x ul139-swapwait：0089 让 reboot_kernel 里两处静默开口说话，swapfile 那一等有了尽头

| 产物 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/k273/k27-tree/out/k27/kernel-k273-0089-s0001-native.macho`（`mac-lan:~/Codex/upstream-tip`） | 27,673,648 | `c2fbf56bec8b5ae863eb06cb96282535fd9610f8cf14dde3d9fefad9df3f33dc` | 0088 装机内核 + `patches/k27/0089-...patch`（repo `e5ba74fa`）：`reboot_kernel` 里 `system_inshutdown` 被占时那个静默 `return EBUSY` 现在说话；等 swapfile 建/GC 线程的 `THREAD_UNINT` 循环改成十轮一秒 `msleep`，每轮 `piano_watchdog_ping_stage()`，超时打印并继续，前面加 `piano_reboot_stage_begin("stop swapfile work")` 作证人行。增量重链 `/tmp/kernel-0089.sh`（`logs/kernel-0089.log`），needle `piano-restart: waiting for swapfile work` 与 `stop swapfile work` 各 1。`BUILT_NOT_ON_DEVICE`。 |
| `out/k27/kc-ul139-0089.bin` | 115,130,368 | `17cae9e20a1db5c7c51f697e2d1deb31915bbf446626c33c8017f22b93bff126` | `K273_KERNEL=out/k273/k27-tree/out/k27/kernel-k273-0089-s0001-native.macho PIANO_KC_ONLY=1 bash tooling/k273/build-k273-image.sh`（`logs/kc-ul139-swapwait.log`，日志首行点名 0089 那枚 macho），与 ul138 的 `d3bc85d8…` 不同。**KC 里搜不到任何内核字符串**：对照 `piano-restart: reboot_kernel entered`（0084，板上确实在跑）在 macho=1、KC=0，说明内核在 KC 里是压缩的，所以"KC needle"不能当门，只能验 macho。 |
| `out/persistent/ul139-swapwait.img` | 1,073,741,824 | `3309a6e7b8cc74d376fa13ce7fbd7a6b6c4de29db58202c52604e82672fb3e32` | 配方与 ul138 逐字相同、只换 kc：`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855.json python3 tooling/k273/build-k273-esp.py --base out/persistent/ul138-restartlock.json --entry macos --root-part linux_rootfs --kc out/k27/kc-ul139-0089.bin --adt out/adt/piano-k27-ul113a.adt --name ul139-swapwait --switcher`（`logs/ul139-build.log`，ESP_EXIT=0）。启动行与 ul138 逐字不动（`macos` 条目 700 bytes byte for byte，store 绑 `linux_data` LBA 117735999-124027647、seed `b2583ea517732505`）。Windows 副本 `Get-FileHash` 同 sha。**第一次构建是废的**：`K273_KERNEL` 写成相对 `$D` 的 `out/k27/...` 而 macho 在 `$T/out/k27/...`，KC 步 `KC_EXIT=1` 之后脚本仍把上一份 `kc-k27-native.bin`（ul138 的 `d3bc85d8…`）复制成 `kc-ul139-0089.bin` 并建出发 sha `7e777591…` 的镜像——SHA 与 ul138 KC 相同才暴露；那一发已删，表里这发重做。装机窗口（等 ul138 的验收链跑完再用）：`esp-write-round -ESP out\persistent\ul139-swapwait.img -Expect 3309a6e7b8cc74d376fa13ce7fbd7a6b6c4de29db58202c52604e82672fb3e32 -Tag ul139`。`OFFLINE_BUILD_NOT_DEVICE_TESTED`。 |


## 2026-12-06 19:1x ul140-failover600: 0079's deadline to 600 s, which turns the two FAIL-4 restarts into a clock artefact



| artifact | size | SHA-256 | notes |

| --- | --- | --- | --- |

| `out/persistent/ul140-failover600.img` | 1,073,741,824 | `279a36192d8fa71a59291a9371440a4492528b27a9b06c8a2949c6cb31d51fcf` | `ul139-swapwait.img` with one boot argument changed: `piano-restart-failover=120` to `=600`. Kernel and KC untouched (macho `c2fbf56b...`, `kc-ul139-0089.bin` `17cae9e2...`), `boot_a` still `df6d5a18...`, the `macos` entry 700 bytes byte for byte, store bound to `linux_data` LBA 117735999-124027647 seed `b2583ea517732505`, entries `macos`, `macos-diag`, `fastboot` plus switcher and actions. Built at `mac-lan:~/Codex/upstream-tip` (`out/persistent/ul140-failover600.json` beside it, which `esp-write-round` requires), pulled to Windows and `Get-FileHash` equal to the Mac copy. Installed at 19:09 with `esp-write-round -ESP ul140-failover600.img -Expect 279a3619... -Tag ul140`: first boot reported `live args: MATCH` and `mode: live 120 Hz`, post `slot-retry-count:a 7`, `slot-successful:a yes`, marker `c4c898d155aa0e07dae3eac9038ce2e5` read back. Restart verdict on it: two normal restarts self-healed in 146 s and 99 s (`logs/ul140nr2-normal-restart.log`), so 100-150 s is the board's own restart time and the earlier FAIL-4 readings came from the round's fixed 100 s floor (`docs/results-2026-12-06-a-normal-restart-self-heals-in-about-two-minutes-and-the-round-had-never-waited-for-the-board-to-go-down.md`). Cold boots and the two switch rounds are still owed on this set. |


## 2026-12-06 22:3x the fullscreen harness takes its JavaScript from a file, and the cold round stops waiting for a bite that cannot come



| artifact | size | SHA-256 | notes |

| --- | --- | --- | --- |

| `out/fs-loop/piano-fs-loop` | 100,192 | `21374b07e05265fa20889928a9689c4b8d2171751e37e9a017ea77f07d272215` | Supersedes `a8a833d8d554441545af885e9a060aa693867a21842fc89b571ef37f80276578`: `-E` accepts `@path` as well as a literal script, so a multi-line page probe no longer has to survive ssh plus a nested `sh -c`, where the quotes around a `"..."` script are lost on the way and the graded pass came back without a single view line (the layout pass of `control-on-panel-check.ps1` on 2026-12-06 21:5x). Built at `mac-lan:~/Codex/fsloop-build` (Darwin 27.2.1) from `tooling/native/piano-fs-loop.m` with `-fobjc-arc` and AppKit/AVFoundation/QuartzCore/CoreVideo/CoreMedia/WebKit, scp'd back, `out/fs-loop/piano-fs-loop.sha256` rewritten to this hash. `tooling/native/control-on-panel-check.ps1` now stages `tooling/native/assets/control-rect-probe.js` at `/Users/Shared/control-rect-probe.js` and passes `-E @/Users/Shared/control-rect-probe.js` in both the layout pass and the graded pass. `tooling/native/tests/test-leg-paths.ps1` passes. Built, to be run: the real-page white-control verdict still needs the tablet. |

| `tooling/native/cold-boot-round.ps1` | (source) | - | `-Mode door` now reads `sysctl -n machdep.piano_boot_guard` before it waits and closes at once when the line reports pings: a boot that reached healthy pets its own 32 s bite every 10 s, so the door cannot open on it and `ul141acc-cold2` (22:27) spent the whole `-DoorWait` 1500 s learning that again. Verified on the tablet at 22:43 on the installed set, which answers `healthy; restart reason normal; ... holders guard; 118 pings, longest gap 10.0 s`; the round exits 1 in about 2 s with that line as the reason. |



## 2026-12-07 07:1x the sealed selector is the installed boot_a, and both tablet-menu legs came back

| artifact | size | SHA-256 | notes |
| --- | --- | --- | --- |
| `out/selector/selector-ul145.bin` | 12,528 | `63909e8c438acd61829bbdb5519987d620cff44b210783c47b838e31f0069822` | Pre-UEFI reader for the one-shot boot flag, built from the openarmboot fork on `mac-lan`; `make test` green (no FP/SIMD, all-PC-relative addressing, version tag after the 80-byte metadata). Supersedes the 11-29 selector `a93b1fa8`, which predates the `bootflag.h` v2 encoding and would read every v2 byte as foreign. |
| `out/persistent/ul145-selector.img` (unsigned container) | 40,853,504 | `565e78607feffdb51209a4c2a4d55d34e68322af588f005e7850efea90cc6a05` | The container the selector is embedded in before signing; ESP pair rule read back from the media (boot_a + 13,310 MiB), store seed and LBA matching the installed set. |
| `out/persistent/ul145-selector-sealed.img` | 100,663,296 | `a3dd49b06cefa8e9b78c478735baf7a459ddfec7f44d5171b38925b930102d3d` | The signed image now installed on `boot_a`. FD byte-identical to `out/fd/mac-nov28.fd` (the installed one), so ABL and the fastboot channel are unchanged; `pack-selector.py --check-signed` PASS against the local self-consistent key `aae7ce67628a4ef3252be20bc507be682ae98750` (the same key as the installed v6), rollback 1788220800. Written at 06:52 and proven by a real disk boot plus both tablet-menu directions - `docs/results-2026-12-07-the-sealed-selector-went-onto-boot_a-and-the-tablet-chose-its-own-os-both-ways.md`. Rollback stays at `out/persistent/ul141-gpuview.img` (`26069e64...`). |

| `out/persistent/ul183-contract120.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `682cbaad5bd17b48ed3d4f8caf42c6ce713add8e9aac0079e1f987658ee2b10e` | `ul182-cursor-flip` plus `native-gop-display-120=1` on the entry's merged boot-args line: the fixed refresh contract, so the family's timing slot and the VBL tick stop answering 1/60 s on a panel the DPU already scans at 119.93 Hz. Store and seed unchanged (`linux_data` 117735999-124027647, seed `b2583ea517732505`); built on mac-lan, `docs/results-2026-12-08-the-panel-latches-at-120-hz-while-clients-present-at-57-hz-because-the-refresh-contract-is-not-armed.md` |
| `out/persistent/ul184-diag120.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `38563c01e2743845d12b61763d9a03f9953ad9122c92efedc78b20fe24ee635a` | The diagnostic arm: the same contract plus the TEST-ONLY `piano-touch-inject=1`, which is what the flip-rate A/B and the tap-driven element-fullscreen legs need (`docs/drivers/touch.md` keeps it out of a daily profile), and the daily leaf goes back on after the legs |
| `out/persistent/ul185-nogl.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `c74b0c8b62b469d026407b238a56be1038c0c7e6906615801750e798dc7b25fb` | `ul182-cursor-flip` plus `piano-gpu-gl=0` on the ADT tail: the accelerator publishes no `IOGLBundleName`, so libGFXShared enumerates zero GL renderers, `gldCreateDevice` is never reached and no CGL client - Safari or our own `piano-fs-loop` - can trip Apple's Unknown GPU assert. Store and seed unchanged (`linux_data` 117735999-124027647, seed `b2583ea517732505`); built on mac-lan, docs/results-2026-12-08-our-own-page-host-is-a-cgl-client-too-so-the-safari-gate-blinded-six-legs.md |

## 2026-12-08 22:1x ul187-metal / ul188-contract120: the guarded bridge on the unit, and the refresh contract armed

| 项 | 大小 | SHA-256 | 说明 |
| --- | --- | --- | --- |
| `out/persistent/ul187-metal.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `5c796e1d5baebba781857bf44b18ff27964cc1d6fe548010674a50d113634034` | `ul185-nogl` with one change: the trust cache (`f0446bda...`) is the cache the panel was running (`out/turnip-a830/stage/kernel.macho.trustcache`, `688a1a9b...`) plus the guarded plugin's CDHash, so `NativeAdrenoMetal.prev` stays admitted. Built on `mac-lan:~/Codex/upstream-tip` with `tooling/k273/build-k273-esp.py --base out/persistent/ul185-nogl.json --entry macos --root-part linux_rootfs`; store and seed untouched (`linux_data` 117735999-124027647, seed `b2583ea517732505`). Written and proved: `logs/ul187-flash.log` 21:49:44 `live args: MATCH` |
| `out/persistent/ul188-contract120.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `0dbfff265865f3eed854f0ed040eb8dd92a40a050697798ccd41c5910845dbbf` | `ul187-metal` plus `--arg native-gop-display-120=1`: the fixed refresh contract, so the family's timing slot and the VBL tick stop answering 1/60 s. Built the same way on the same bound store; on the panel by 22:18:01 (`logs/ul188-flash.log`) with the client target measured at 119.05 Hz. `docs/results-2026-12-08-the-window-server-survives-the-churn-on-the-guarded-bridge-and-the-refresh-contract-reaches-the-family-at-120-hz.md` |
| `NativeAdrenoMetal` (the guarded plugin, in `out/turnip-a830/NativeAdrenoMetal.bundle/Contents/MacOS/`) | 22,208,288 | `0e8cef0006682aebeac28c06b33e68c491cd5a913d9f10db7b0dc52406406809` | CDHash `1b91e2afeaad7b10292fde068bb3a9e06b60a41c`. metal2vulkan c17.8 inputs (`m2v-624bab39.tar.gz`, `recover-c178.patch`, which carries `CopiedBuffers::retire_overlapping`) relinked by `tooling/metal/turnip-a830/relink-plugin.sh` against `bridge.a` `3599bcaa883e364b6a388bd8ead14b98ee2e132cbc835dae1d4e9f7ae43fe867` and the unchanged `libvulkan_freedreno.dylib`; built on `mac-lan:~/Codex/metal-c178` in worktree `~/Codex/wt-metal178` (= `08b74067`), Rust `nightly-2026-11-15` with `rust-src`. Live on the unit since 21:56:20 |

| `out/persistent/ul189-cursorstats.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `6c956b090f1bbd751ff6380561c1d23957f363e13613fae29a2c07c361b5768b` | `ul188-contract120` with only the kernel collection swapped (KC `5443ef4d...`, ADT byte-for-byte the base's `85cfb0bd...`, trust `f0446bda...`): `machdep.native_gop_cursor` reads the cursor plane's counters whole and names every refusal that fits (`63f47471`). Written 02:43 and proved by its first boot (`logs/ul189-flash.log`, `live args: MATCH`, the pre-write marker `747d37d6...` read back identical). Acceptance `ul189acc`: cold1 (detached) and cold2 (shell) exit=0, cold3 (abl) and both switch pairs exit=1 with the legs unable to learn the board's address (`before: tablet side = none`) |
| `out/persistent/ul190-pointercadence.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `cfa8fc21d37c55ceb319c0097f1953a060b2789c117b51e2f29db02b6e7a490f` | Same base and same ADT (`85cfb0bd...`), KC `165690926801bd24...` at `d76ffda7`: the cover keeps its 4 ms poll while its reports flow instead of waiting the 500 ms interrupt-time cap, `machdep.piano_keyboard_pointer` answers the last 64 report gaps, and the cursor sysctl also carries the flip counters. Built 03:41 on `mac-lan:~/Codex/upstream-tip` (`build exit=0`, args gate 222 rows 0 failed), staged by `stage-ul190.sh`; written 04:12 with `-FromAbl -ViaFastboot` (the unit was waiting in fastboot, two ABL retries from refusing the slot; `--set-active=a` refilled it to 7) and proved by its first boot (`logs/ul190-flash.log`, `live args: MATCH`, `machdep.piano_keyboard_pointer` answering at 04:16) |
| `out/persistent/ul191-defer0.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `1e609c8ba53d107f819884c5872f7cd89d1f26ddafc9fe875577d7c5133e271b` | Same base, same KC `165690926801bd24`, its own ADT (`070b38d1...`): `native-gop-display-defer=0` to ask whether completing a swap at once rather than after the copy thread moves the animation. Written 05:01 (`logs/ul191-flash.log`, first boot 05:03 `live args: MATCH`, `--set-active=a` refilled the ABL retries to 7) and graded on the churn: S3 `326 presentations = 14.27 Hz` against the 327 baseline, so the argument buys nothing and stays at its default (`logs/ul191cad.out`). |
| `out/persistent/ul192-notimed.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `7be43d25280fad9e4c51beac059315cb7eb5d66b5498abd48d79ba5ffa5e8c09` | Same base and KC, ADT `fcf9ed7b...` with `native-gop-display-timed-present=0` in the ADT tail. Written 05:09, first boot 05:12 `live args: MATCH`, board hash equal to the Mac hash. Its churn: S1 as installed `343 presentations = 14.88 Hz`, transition p50 792 ms, S2 (all copies) 0 Hz - the timed-present estimate was never the limiter, so ul193 dropped the argument again (`logs/ul192cad.out`). |
| `out/persistent/ul193-inject.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `273b13d7be19562641df32953ae603848adc770e1c8a14d936f6b9807529f817` | **Diagnostic, not a daily set.** The base line of ul188-contract120 plus TEST-ONLY `piano-touch-inject=1`, so `machdep.piano_touch_inject` answers and a scripted contact or a HID report can drive the pointer with nobody at the tablet; KC `165690926801bd24`, ADT `f090e5e3...`, staged by `mac-lan:~/Codex/stage-ul193.sh`, hash equal on both hosts. Written 05:48 and proved by its first boot (`logs/ul193-flash.log`, `phase 5` diagnostics, `shot: source=flip format=&BGA`). `check-daily-args.py` arms `piano-touch-inject` (`daily-boot-args.json:100`), so `acceptance-summary.ps1` must not be run against this ESP and the daily set returns on its own round. |
| `out/persistent/ul190-pointercadence.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `cfa8fc21d37c55ceb319c0097f1953a060b2789c117b51e2f29db02b6e7a490f` | Same base and same ADT (`85cfb0bd...`), KC `165690926801bd24...` at `d76ffda7`: the cover keeps its 4 ms poll while its reports flow instead of waiting the 500 ms interrupt-time cap, `machdep.piano_keyboard_pointer` answers the last 64 report gaps, and the cursor sysctl also carries the flip counters. Built 03:41 on `mac-lan:~/Codex/upstream-tip` (`build exit=0`, args gate 222 rows 0 failed), staged by `stage-ul190.sh`; written 04:12 with `-FromAbl -ViaFastboot` (the unit was waiting in fastboot, two ABL retries from refusing the slot; `--set-active=a` refilled it to 7) and proved by its first boot (`logs/ul190-flash.log`, `live args: MATCH`, `machdep.piano_keyboard_pointer` answering at 04:16) |
| `out/persistent/ul194-directcomp.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `e4f7388d45d681805f25679c80d132f743c161ec22b93993462c167e1f43e0ac` | **Diagnostic, not a daily set.** Same base, ADT `f090e5e3...`, KC `d1755c7b7ee2599e` at `58a20733` with the direct path's compression term behind `native-gop-direct-compression=2` (plus the inherited TEST-ONLY `piano-touch-inject=1`). Built on `mac-lan:~/Codex/upstream-tip` (`build exit=0`, args gate 222 rows 0 failed, GOP host tests green), staged by `stage-ul194.sh`, hash equal on both hosts. Written 06:37 and proved by its first boot (`logs/ul194-flash.log`, `live args: MATCH`, marker `2ff4dc9c...` read back): `machdep.piano_dpu_direct_scanout` reads `format=0 lease=4075 hits=0`, where ul193 read `format=9252 hits=0` (`docs/results-2026-12-09-one-boot-argument-removed-9252-format-refusals-and-direct-scanout-still-took-no-base-because-the-a830-producer-lease-is-the-term.md`). No visual grade: `gop-shot` refused a moving frame. |
| `out/persistent/ul195-daily.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `4f26a13da548333cc2350131ffe29dcbb6ebbe1e7cdbd6b4e2de54366439f773` | **The daily set.** Same base (`ul188-contract120`) and the base ADT (`85cfb0bd...`), KC `d1755c7b7ee2599e` at `58a20733`, and nothing added to the line but the two store arguments: `check-daily-args.py` reads PASS, so this is the ESP an acceptance record may be graded on. Built by `mac-lan:~/Codex/stage-ul195.sh`, hash equal on both hosts. Written 06:49 and proved by its first boot (`logs/ul195-flash.log`: `phase 5`, `live args: MATCH`, pre-write marker `9f8729ce...` read back identical). Its daily pass (`logs/ul195-daily.log`): `shot: source=flip format=&BGA`, panel 120.09 Hz on both links, `piano-touch-frames=24600`, `touch flip configured: piano-touch-flip=2`, Data `persist=2 state=2` on `linux_data` seed `b2583ea5`, Wi-Fi `192.168.31.98` with `https=200`, boot guard healthy, class A policy PASS. Cadence row still red as expected: 56.22 Hz presented against a 120 Hz panel with WindowServer idle. |
| `kbuild-0148`/`kbuild-0149` linked kernels (build host, outside the repository) | 27,681,048 / 27,690,352 | `bf127d4dd508efd0b20f...` / `71424d21b80f46baf709...` | the first kernels this repository's clean recipe produced: k273 top 89, `K27_SERIES_CAP=89`, WC tier, built by `tooling/native/ul205-clean-build.sh` on `mac-lan:~/Codex` after `a7c60aab` re-planned the relink from the linked kernel. Receipts `kernel.build-record.json` in each root, two `layout_passes` each, patched sources confirmed by `strings -a` (0063/0073/0085/0086-0088 markers). Built 22:01 and 22:05, not flashed, not booted |

| `kbuild-0153` linked kernel (build host, outside the repository) | 27,717,176 | `1ceae75ff82ca0739f345ffccaba857ac334ec331a82052c0d937160cad31dad` | the first clean k273 train to 0130 (`K27_TREE_TOP=130 K27_SERIES_CAP=130`, armcpu series on); ten native kexts link against it |
| `out/persistent/ul206-net188.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `80d00d7b0c6719f95f4079a55f61c5b169686b6458f09d60fe1ebb627ccf9947` | The first image with the clean 0130 kernel and the 27.3 network headers: base `ul204-haltwatch` and its ADT, KC `926f523848976fe1` (`out/k27/kc-ul205.bin`, 135,872,512 B, linked against `1ceae75ff82ca073`), args `native-gop-direct-compression=2 piano-wifi-haltwatch=1 piano-halt-trace=1 piano-restart-failover=120` on top of the two store rows, so it differs from the installed set by the collection and the kext objects only. Built by `mac-lan:~/Codex/stage-0153.sh ul206-net188` at head `b54f41a3`, scp-verified hash-equal on Windows. Written 01:58 through the ABL door (`erase esp`, then `flash esp` of the 273.3 MiB span `17be018b...`), and `slot-retry-count:a` was still 6 after the write (`logs/ul206-flash.log`). First boot at ~01:59 reached the drivers: `piano_dpu_direct_scanout hits=1 fallbacks=20 disabled=0`, `native_gop_cursor plane=on shown=1 swaps=1 moves=0`, `piano_touch_native native=1 published=1`, `piano_touch_mt mt=1 published=1`, Wi-Fi joined and answering 2222 on `192.168.31.98`. WindowServer and loginwindow were running; a logged-in session, the pointer cadence, and the touch axis direction are not graded yet. |
| `out/persistent/ul216-unionfix.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `3a40afb0f31fb0d666836348ce23ec890a7bf506975319fffdeb069ef40f94fb` | base `ul206-net188`, `kc-ul215.bin`, `piano-union-trace=1` plus 0142's refusal: the boot that measured every multi-linked name on the root volume answering ENOENT |
| `out/persistent/ul217-unionfix.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `48c677be5c29d355cdfc543c0d79172ad608730c3230d13d5c1c4743dc207acd` | ul216's line with 0143's printf: 12,396 union trace lines and zero `compound refused`, which is how the three open paths that bypass `namei_compound_available` were found |
| `out/persistent/ul218-unionfix.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `05ba90972aea9343a74ca05fb8bb595b4707159f9c7b3d62ef1ab52fb3ca764f` | 0144 (`45ca2ee1`) routing those three sites through `namei_compound_available`; withdrawn with the patch, because the refusal was never the term |
| `out/persistent/ul219-volgrp0.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `4c93d7cdf68a1a94f6fd6d7cebf5dde63c95c408ccdcc9f68856064578a25550` | ul216's kernel (`kc-ul215.bin`) and one argument, `k27-volgrp-ids=0`: grep/stat/rm exec, Dock and Finder run, so the folded file-id space was the term behind the multi-linked ENOENT |
| `out/persistent/ul220-directreopen.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `28bc62fc532bd05512ba47a1de1e41a154e78a9e8d5c7d597bced44cddc1447b` | ul219's line plus `63ea8f80`'s naming: the route closed on one shadow-handoff underrun and term 4 (`slots.shown >= 0`) held it closed for 480,825 frames, every one of them copied by CPU |
| `out/persistent/ul221-directflip.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `8eecc2069836d76b68b0c19ac10b1c03a98ee759e62ddf974a03a3348d771510` | **The daily candidate.** Same base (`ul206-net188`), ADT and arguments as ul220, `kc-ul220.bin` (`63edba25...`) with `92908704`'s reopen gate: the route reopened 5,027 ms after the hold, DPU flips went from 9.8/s to 57.7/s, CPU copies from 204 to 0, and the desktop renders widgets, Safari and Finder |
| `out/persistent/ul231-tlbi.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `34f757732f7e742207fc61abc128e8d14db0bbb0cbeb70babad70c66b5ad2103` | ul206-net188 base, kc-ul231.bin (`0b713e7c`), PianoDpu with `piano-dpu-tlbi` (bank-wide TLBI for a window of 64 pages or more) and the map/wire/check split in the driver report; installed 2026-12-11 08:00 |
| `out/persistent/ul232-attronce.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `0d27d94e8592d28417b12ac469816480a26076394ee8fd3878ce5aaefacffcb7` | ul206-net188 base, kc-ul232.bin, PianoDpu with the attribute proof once per wiring, the attr/clean/fence split in the report and the inert `piano-dpu-direct-clean` knob; installed 2026-12-11 08:15 |
| `out/persistent/ul234-initverify.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `266e39dc12d83dc2d44d2db46e21737b38bbc07a81fb196739dede63097d1daf` | ul232-attronce base, kc-ul234.bin, PianoDpu with `CleanEpoch::prepare(verifyFirst)`: a new epoch proves its pages instead of cleaning 26 MB first (`piano-dpu-clean-init`, default 1; `clean: ... verified N`); panel 14.259 Hz against 10.527 on the same probe; installed 2026-12-11 09:18 |
| `out/persistent/ul236-prove.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `c65d26bf50f1e83bf27a2a5032c7ff8a8a45b1bff92e92cc6cc39e67619962e4` | ul232-attronce base, kc-ul236 (the direct-window proof skip, `machdep.piano_dpu_direct_prove`, `machdep.native_gop_display_defer`); installed 2026-12-11 10:35, graded in docs/results-2026-12-11-both-proofs-spare-the-pixels-... |
| `out/persistent/ul237-flip0.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `3ededa7b9e9076665a6910e35ba8f4d8d00f7b0cc0ad6755cc6d3f2429257384` | ul236's kernel cache with `piano-touch-flip=0`; installed 11:09, axis hand-verified (`logs/touch-axis-ul237-flip0.json`) |
| `out/shots/ink-ref-mac.png`, `out/shots/icon-ref-mac.png` | 185,583 / 165,459 | `e784c8285f7eccac82f7594eb8e14d6e4f94fc20a26c4a0aee51165c250a0980` / `68c8a9153ee6ecf237e69d7d3b1c686e1b39932665df692af071e993596e5c2b` | WebKit offscreen reference of ink-ladder.html and icon-ladder.html rendered on mac-lan (macOS 27.2.1) by tooling/native/mac-ink-reference.swift; the numbers the board produced on the same probes |
| `out/persistent/ul238-motion.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `13c577fcfff48cdcb0431300e40fea9e8f44bb3c3e56d40eaae7501f88c637ba` | ul237-flip0 base, `kc-ul238.bin` (`74aaad1d…`), PianoDpu + NativeGopDisplay rebuilt with the motion snapshot (`machdep.native_gop_display_shot_motion`, `source=torn`); installed 2026-12-12 04:05 through the android door, live arguments matched the record. Its own DPU rule was too strict - a presenting page keeps a slot pending, which `quiet` read as unsafe - so it is superseded by ul239 |
| `out/persistent/ul239-motion.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `0ae37b2fb30eef09c4f9fb9992ca583a8f32f9b4d5147d78447731bd8b7e2a58` | ul238 base, `kc-ul239.bin`, DpuFlip split into sound and quiet and `piano-dpu-snapshot=1` added so a refusal names itself; installed 2026-12-12 04:25 by the maintenance fetch (3.5 min) and hashed back byte-identical. Its diagnostics named the remaining blocker as NativeGopDisplay's own capture epoch, so it is superseded by ul241 |
| `out/persistent/ul244-relbuf.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `03e44c34fe134b19a6464fb96b1ca02f558dd4543e41589788e74b23dbcf1ec3` | `ul243-vbl` base plus the rebuilt kexts of `05f30aa0` (`kc-ul244.bin` `920f29189cec75a3...`) and one argument, `native-gop-relbuf-direct=1`, so `SupportRelbufInfoCb` is published with the direct route on and WindowServer's release-buffer callback - the per-drawable presentation time - exists. Built 10:26 on `mac-lan:~/Codex/tip-main` by `~/Codex/ul244-relbuf-all.sh` (PianoDpu and NativeGopDisplay host tests green, the `.o` gate wants the opt-in string); written 10:36-10:44 by `esp-write-round.ps1 -Tag ul245-relbuf`, first boot `1797043509` at 10:45:09, `live args: MATCH`, `shot: source=flip ... allzero=0`, `ioreg -rc NativeGopDisplay` answers `SupportRelbufInfoCb`, and `log show --last 35m --predicate "eventMessage CONTAINS \"relbuf info\""` counts **0** `enable failed` where every earlier boot logged `Display 1 relbuf info notification enable failed: 0xe00002c7`. Graded in `docs/results-2026-12-12-the-release-buffer-callback-with-the-direct-route-raises-the-client-link-to-37-5-hz-and-1710-of-2250-frames-now-carry-a-time.md`; this is the installed set |
| `out/persistent/ul245-control.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `258c212ee8289135fd0830167315f1061aaac8c8f4a3b791680d97b1fe89c9d8` | The control for the release-buffer A/B: the kexts of `05f30aa0` and the daily arguments of ul244-relbuf without `native-gop-relbuf-direct`, so the release-buffer callback stays unpublished. Built 11:14 on `mac-lan:~/Codex/tip-main` by `~/Codex/ul245-control-all.sh`, fetched and sha-verified here, installed 11:43 by `esp-write-round.ps1 -Tag ul246-control` (daily-args PASS, touch-flip 0 as measured good): first boot `1797047024` at 11:43:44, `live args: MATCH`, DPU snapshot `mode: live 120 Hz`, and `ioreg -rc NativeGopDisplay` answers **0** `SupportRelbufInfoCb` where the treatment answers 1. Reinstalled twice since - 12:25 by `-Tag ul248-control-daily` (boot `1797049510`) and 12:58 by `-Tag ul250-control-back` (boot `1797051529`, the installed set) - and both times `live args: MATCH`, `ioreg` 0, no `native-gop-display-defer` in `kern.piano_bootargs`, and the idle band reproduced (2268 and 2310 submissions, link 37.83 and 38.51 Hz, 100.0% of presents unstampable) |
| `out/persistent/ul246-defer0.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `38a330558b3eb6e119bab5c905d3550d5d31b72732829256f908add7deee5389` | `ul245-control.img` with one boot argument added, `native-gop-display-defer=0`, and the same kernel cache `kc-ul245.bin` - no kext recompiled. Built 12:21 on `mac-lan:~/Codex/tip-main` by `~/Codex/ul246-defer0-all.sh`, daily-args PASS; written 12:30-12:39 by `esp-write-round.ps1 -Tag ul249-defer0`, first boot `1797050316` 12:38:36, `live args: MATCH`. Three idle probe runs matched the control to 1% on submissions and link, so the deferral mode is not what paces presentation: graded in [results-2026-12-12-defer-is-not-the-present-pacer-and-the-dpu-latches-120hz-while-the-link-sits-at-37hz.md](../docs/results-2026-12-12-defer-is-not-the-present-pacer-and-the-dpu-latches-120hz-while-the-link-sits-at-37hz.md) and not adopted; the board went back to `ul245-control.img` at 13:07 |
| `/Users/Shared/piano-frametime` on the unit, built as `out/piano-frametime/piano-frametime` | 118,608 | `4209f153f27290f30239a8b93937a76e74001585cca08b29ea797b8965ed1c0b` | The frame-time probe at `9f507c6b`, which adds `--width`/`--height` so a band can be taken with a small drawable. `make` clean under `-Werror` and `make test` rc=0 on `mac-lan:~/Codex/tip-main`; installed 13:2x beside the previous binary, kept as `piano-frametime-full`, and the full-screen `run.sh` kept as `/Users/Shared/p17/run.sh.full`. Full-screen behaviour is unchanged (`sized == false` takes the old inset rect), so the bands taken before this binary still stand: graded in [results-2026-12-12-a-drawable-five-times-smaller-presents-no-faster-so-a-present-costs-a-round-trip-not-a-copy.md](../docs/results-2026-12-12-a-drawable-five-times-smaller-presents-no-faster-so-a-present-costs-a-round-trip-not-a-copy.md) |
| `out/persistent/ul247-nobase.img` (1 GiB ESP, unsigned container) | 1,073,741,824 | `eb18c8f61b20bb59d49cf5baba834e70d40360a6d245f040fa12515d24f4a4ef` | `ul245-control.img` with one kext change: `NativeGopDisplay` with `planJob` refusing a cursor-only job on a flipped panel when the job carries no layer 0 (`GopCompose.h:663`), so a bare pointer move neither composes a frame from no base nor asks for `bootBack`. Built 15:42 on `mac-lan:~/Codex/tip-main` (head `72525c21`) by `~/Codex/ul247-nobase-all.sh` from the `ul245-control` record; the gate confirms `DpuFlip.o` unchanged and `NativeGopDisplay.o` moved. ESP span 286,539,776 B (sha `5630bf96469df9a0c4b3c074242faa97f8fded3984626650d6236cc5981c38ab`), written 15:57 by `esp-write-round.ps1 -Tag ul247 -FromAbl -ViaFastboot`: first boot `1797062302` 15:58:22, `live args: MATCH`, DPU snapshot `mode: live 120 Hz`, and `gop-shot` answers **`source=flip ... allzero=0`** where the same capture on `ul245-control` answered `source=boot` with a black desktop and one cursor |
