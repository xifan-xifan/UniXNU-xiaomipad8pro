# The upstream read, item by item: the issues, the PRs, the assets, and the one take still open (2026-12-07)

The question asked was what upstream has that we do not. Answer: source-wise nothing, one kernel-side take from issue 8, and two
facts worth writing down (the GPU assets are identified by CDHash, and upstream itself has not fixed the overlapping-stream
hardware-decode fallback). Everything below was measured against our tree at `d013d026`.

## 1. Ref-level state: there is nothing left to merge

`git merge-base --is-ancestor upstream/main HEAD` is true - `lenzhang/UniXNU-xiaomipad8pro` `main` sits at `f51637c9`
(NativeUfs IRQ race test, 12-07 07:30 UTC) and that commit is an ancestor of our HEAD, so every published path is ours. The
`v0.2.2` tag peels to the same `f51637c9`; our local annotated tags `v0.2.1`/`v0.2.2` (`f1b0811e`/`9c3c811f`) wrap upstream
commits `1bcbbfaa`/`f51637c9`, which is why `git rev-parse --short` shows a different hash from the tag report in issue 13.
No tag was rewritten.

`lenzhang/openarmboot`: tip `64a50606` (12-04), which is exactly the commit `unixnu.lock:162` pins, so the boot-flag codec and
spec suite are at upstream tip. The most active community fork, `hlf1997/UniXNU-xiaomipad8pro` (`main` tip `56684681`, the
login-window install probe), is also an ancestor of our HEAD: `git rev-list --count d013d026..refs/hlf/main` is 0. The other
forks fetched 12-07 (`365code365`, `441599828`, `alghiffaryfa19`, `hiandy168`) are at or behind the published tip.

## 2. The open issues and PRs, each with the row that decides it

| item | what it asks | verdict here |
| --- | --- | --- |
| PR 14 (hlf1997) | serialize the concurrent `spiIpiConfigure()` RMW on shared `GICD_IGROUPR[31]`/`GICD_ICFGR[63]`, which leaves one core in a ~3M IRQ/s storm on piano | carried: `patches/armcpu/0008-serialize-spi-ipi-configure.patch` |
| PR 12 (mccding) | comma-separated `NativeSandboxGrantProcess`, opt-in `kShengGrantMulti` | carried in the slot upstream itself named: `patches/k27/0090-k27-native-sandbox-grant-list.patch` |
| PR 11 (mccding) | package the pinned software AppleKeyStore as an inert-by-default kext | carried: `package/AppleKeyStoreState/` (`PianoKeyStore.cpp`, `tests/test_closed_boundary.py`) |
| issue 6 (yzddmr6) part 1 | a Bluetooth release must not withdraw a rail Wi-Fi still needs | carried: `package/include/PianoWcnRails.h` (owner bits in `piano_wcn_rails_state` bits 7:0, added-enables bits 15:8, only the last owner takes rails down), host test `package/include/tests/wcn_rails_host.cpp`; both radios go through it (`package/PianoBluetooth/PianoBluetooth.cpp:740`, `:775`) |
| issue 6 part 2 | AMC completion must be the TCS own IRQ_STATUS bit, never CMD_STATUS | carried: `package/PianoA830/adreno830/platform/sm8750/Sm8750Rpmh.c:428-431`, `package/PianoBluetooth/BtRpmh.h:5-6`, `package/PianoPower/PianoAdsp.cpp:663-673`, `package/PianoCamera/CameraRpmh.h:4-5`, all behind `PianoRpmhIrqOnly.h` with `piano-rpmh-irq-only=0` kept as the A/B |
| issue 7 (yzddmr6) | DPU/video/GPU decide managed DRAM from constants; ask the kernel per page instead | not applicable as filed, and the underlying worry is already handled our way: the GPU filters by the boot-published runs, not by a constant - `package/PianoA830/adreno830/NativeAdrenoCpu.cpp:52` feeds `pianoxram::loadAcceptedRuns(..., gPhysBase, gPhysSize, ...)`, the host fixture names the real board runs in `tests/test_cpumaintain.cpp:61`, and video has its own arena rule (`package/PianoVideo/VideoHw.h:253` `extraArenaPa`). Our `dts/piano.dts:24` declares exactly `0x8c0000000 + 0x340000000`, so the DTS window, the kernel window and the kext checks agree on this part |
| issue 9 (yzddmr6) | LLVM 21 `OSMemberFunctionCast` returns the shared vfpthunk, so override checks always compare equal | not applicable: our kernel and kext builds use Apple clang from `xcode-select`, which answers `__builtin_load_member_function_pointer`, as the maintainer also says |
| issue 8 (yzddmr6) | on a native build with fixed user PAC keys, `vm_shared_region` still remaps the shared cache AUTH ranges per exec; the patch signs them once in the shared pager and adds four read-only counters (12,223 unnests per boot on their board) | **the one take we do not carry** - see section 4 |

## 3. What `v0.2.2` announces, and where it already lives here

The 12-07 release is the sync release (286 commits / 529 paths that never reached the public export, per issue 13) plus four
fixes upstream lists as merged but not yet board-verified. All four are source-present here, and the config-level ones are
already on our daily line: the early-boot freeze answer is `piano-cpuidle-pd=0` in the daily profile (`docs/power.md:241-244`),
the auto-brightness answer is the `AppleARMBacklight` name match across
`package/PianoBacklight/PianoBacklight.cpp`, `package/PianoSensors/PianoSensors.cpp`, `tooling/native/piano-brightness-sync/`,
and the DP answer is documented in `docs/drivers/displayport.md` with `B8` on by default.

The release assets are the three GPU files a trust cache identifies by CDHash: `NativeAdrenoMetal`
`09a67a76559999b6d66a1cf4c49d0dfbdf7ff62b300599bbec5dad630524a28a`, `nam-gl-compiler`
`4d83ebe23bb74713e206ac13ef87a118e9e0207fe4fb1dde14bc1a2de27aa05d`, `libvulkan_freedreno.dylib`
`8a49a71d514ef88d8c118b482e5ac092a39489e592858fee63cb31e614ceccd8`. We build the same three from
`tooling/metal/` (see `docs/drivers/gpu-userspace.md:59-60`), and upstream states in the release notes that a source rebuild
gets a different runtime ID, so a rebuilt Metal only matches a trust cache that was built for that rebuild. Worth remembering
before swapping either side alone.

`v0.2.2` also states, in the author own words, that the dynamic wallpaper crash fix is v2 and that hardware decode still falls
back to software decode when two streams overlap (他们正在修). Our own bilibili observation - a few fullscreen/windowed switches
and the stream goes silent while frames keep moving - lands on that same row, so we keep our repro rather than treat it as a
regression we introduced.

## 3b. A row for the record: the published tag does not build the audio kext

The collection build reached `package/PianoAudio` for the first time tonight, and two things in `v0.2.2` as published cannot compile:
`AudioLog.h:11` declares `piano_audio_dsp_link` with seven arguments while `PianoAudio.cpp:530` calls it with six, and
`AudioDsp.cpp:337` plus three `tests/live_host.c` rows read `AudioLive::late_run`, which `AudioLive.h` never declared. Both are the
same export gap issue 13 reports, so a build from the tag stops there as well; we carry the missing halves now (`5a648c2f`,
`6089ad59`) and the audio kext builds and passes its host suites here. We have not posted this upstream - it belongs as a comment on
issue 13, which is the maintainers' call to open.

## 4. The take still open, and the gate before we take it

Issue 8 is a kernel-side change (`osfmk/vm/vm_shared_region.c`, `bsd/vm/vm_unix.c`) gated on
`BCM2837 && !XNU_VM_GUEST && !HAS_PARAVIRTUALIZED_PAC`. Nothing like it is in our tree:
`rg -c SHARED_REGION_COMMON_AUTH patches/k27` finds no match. Before writing a piano-gated version of it we need two facts,
neither of which costs the tablet anything:

1. whether our native kernel keeps one fixed set of user PAC keys (i.e. does not switch them per task), because that is what
   makes the per-exec AUTH remap pure overhead rather than a security requirement, and
2. a unnest count for one of our boots, so we can tell a 12,000-per-boot tax from a zero one.

The lane constraint is the reason it is not in this build: our reproducible kernel lane stops at `0089`
(`kernel-k273-0089-s0001-native.macho`), so any kernel patch means a kernel rebuild, not the kext-collection rebuild that is
running now. It stays queued behind the collection that carries the touch reference rule and the GPU boost default. A note for whoever
picks it up: neither `out/k273/k27-tree` nor `out/k273/k27-tree/k27` holds XNU sources on this Mac (they are the staging and recipe
trees: `README.md`, `configs`, `overlay`, `build-kernel27.sh`), so the two facts above need a kernel source fetch before they can be
measured - the same missing clone that stopped the standalone kernel build at `patches/k27/0058`.
