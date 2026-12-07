# Upstream read 2026-12-07: the 529-path public sync, what it unblocks, and what it costs

`lenzhang/UniXNU-xiaomipad8pro main` moved from `1bcbbfaa` (v0.2.1) to `e6b67916` - *"Sync the public tree with the
tree v0.2.1 was built from (529 paths missed by the export since 11-27)"*. 529 paths, 221 of them under `package/`,
167 under `tooling/`, 29 new files under `firmware/`, 13 under `patches/`. Merged into `main` as `dbe2cff5` (conflicts
listed below) and into the build tree `mac-lan:~/Codex/upstream-tip` as `eb461182`, whose content is now exactly
`main`'s. This is the read, not a re-listing of upstream's own docs.

## Three of our open blockers were upstream export gaps, and this sync closes them

- **`package/NativeUfs/StoreWindow.h`.** `NativeUfs.cpp:64` has included it since upstream `ed84c31f`, and no revision of
  either repository had the file, so `main` and `upstream/main` could not build the collection at all
  (docs/results-2026-12-07-upstream-nativeufs-includes-a-header-no-revision-has-and-ul150-builds-on-the-old-line.md).
  The sync ships it (plus `StartupDiskEsp.{h,cpp}`); `NativeUfs` and `NativeRamBlock` compile again on this host.
- **`tooling/k27/build-native-apple-keystore-state.sh`.** `configs/k27-native-kexts.txt` lists `AppleKeyStoreState` and
  `build-native-image.sh` maps it, but the script was missing from the export, so every collection build stopped at
  `no build script for AppleKeyStoreState`. The script, the descriptor and the kext-list row are together now, which is
  the precondition for the widget gate (the calendar, weather and photos plates).
- **`package/NativeGopDisplay/CopyRows.h` and the seventh `gopshot::BusyReason`.** Our `NativeGopDisplay.cpp` includes
  `CopyRows.h` (line 78, `gopcopy::kMaxWorkers`) and reports `BusyReason::copyLock` (lines 5307, 5336); neither existed
  in the export, so the file that was in the repository could not compile. Same class of defect as `StoreWindow.h`.

## The private k27 tree is no longer a build input

Upstream finished the migration our lockfile could not express. `unixnu.lock` drops `[pin."k27"]` - the
`Droid-VM/macOS-DroidVM` tree with the maintainer-only `local = 11ac316b...` that we could never obtain - and pins
public sources instead: `xnu` `ac9718fb` (xnu-12377.121.6, declared again in `tooling/kernel/xnu.json`), `libdispatch`,
`libplatform`, `AvailabilityVersions`. `tooling/repro/k27-baseline-patches.json` pins baseline patches 0001-0049 byte by
byte with `abcbc18f` as their origin commit, and that commit is present in this host's `~/Codex/k27-tree` and
`~/Codex/k27-tree-dp2`, so no fetch is needed. `tooling/repro/pins.json` pins both Apple KC bases and
docs/k27-tree-audit.md records the check that mattered: the 27.0.1 `kernelcache.release.vma2` member, fetched from
Apple's 26A434 IPSW by its `vma2macosap` erase identity, decompresses to the 81,444,864 bytes of the `kc27.bin` we
already had, and the 27.3 mac17j fixture matches its 124,518,400-byte pin. Apple's collection payload, which our docs
called "never published", is now a pinned download. `docs/ci.md` marks phases 1, 2 and 4 complete and phase 3 (the
standalone `K27_BUILD_ROOT` kernel recipe) implemented.

That changes the build contract we run under. `tooling/k27/k27_tree.py` now refuses unless asked, and
`prepare-k27-tree.sh` routes to the standalone recipe unless `PIANO_K27_TREE` is exported: a legacy relink has to name
its tree, so the collection build on this host is
`K273_TREE=$PWD/out/k273/k27-tree PIANO_KC_ONLY=1 K273_ROOT=k27 tooling/k273/build-k273-image.sh`
(`K273_TREE` used to default to `out/k273/k27-tree`). `K27_RECIPE_DIR` is the supported replacement for the tree's
compile recipes, and `build-native-kext.py` gained `--recipe-dir`.

## What is worth taking from the rest, by area

- **The in-device menu.** `firmware/bootmenu/uefi_picker_glue.{c,h}`, `pogo_uefi_kb.{c,h}` with a host test and mocked
  UEFI headers, and `firmware/patches/unixnu/0004-0009` (graphical picker, pogo keyboard core, SM8750 GENI I2C backend,
  platform wiring, a pre-XNU boot-loop guard, hide the empty tools option). Userland side:
  `userland/piano-startup-disk` (Swift `StartupDiskCore` with `BootTargetProbe` and `StartupMenuConfig`, android/macos/ubuntu
  icons) and `NativeUfs/StartupDiskEsp.{h,cpp}`. docs/uefi-keyboard-input-analysis.md is explicit that this is host-only:
  live input and the boot handoff are pending, and the shipping menu still needs native clock and rail operations plus the
  pinned MCU image. It is the shape of the second switching path we still owe, not that path.
- **Unattended parking.** `firmware/patches/0003-0006` (silent fastboot banner, skip the legacy Android fallback,
  fastboot USB yield, clean clang FD build) and `firmware/selector/bootguard_sdam.h` with its host test - the pre-OS
  guard with a rollback payload that spec 02 5.3 states and our ESP lacks (docs/upstream-openarmboot-2026-12-07.md).
- **Composition diagnostics.** `tooling/metal/ws-ledger/` (a CPU-side composition ledger with `analyze-ws-ledger.py`),
  `frontend/0012-frontend-drawable-completion.patch` (present a drawable only after completion) and
  `mesa/0016-0017` (preserve Darwin fences, propagate transport failures, opt-in coherent raster-ordered colour feedback
  under `TU_DEBUG=a830fbcoherent`). These are the tools for the group-alpha question the ink ladder opened
  (docs/results-2026-12-06-group-alpha-is-what-disappears-element-opacity-masks-and-blend-isolation-reach-the-panel-as-nothing.md):
  they instrument and reorder presentation, they do not claim to fix the missing group buffers.
- **Video.** `PianoVideo/vt/PianoVideoHevcRandomAccess.h`, the hevc-mixed fixture with `hevc_mixed_verdict_host.py`, and
  the E2/G2 encode wire headers - directly the shape of the Bilibili full-screen switch fault.
- **Kernel series.** `patches/k27/0078-0089` upstream copies (noJOP DWARF unwind, `k27-data-systemdata` marking the owner
  Data mount as the volume group's Data volume, orderly-reboot restart reason, paired-boot-volume capability,
  `machdep.piano_sleep_max_next`, volgrp ids, volfs file ids, the RPMh sleep/wake sets, scheduled wakes, GPU tier region0
  write-combining) and `patches/k273/0002-0003` (pipe2 return-value ABI, `FD_CLOEXEC` on `F_GETFD`). The Data/volgrp/volfs
  three and the sleep set are the ones our own gates would exercise.
- **Also in the sync, not yet triaged:** `PianoWifi/WifiAvailRetry.h` and `WifiScanRefresh.h`, `SoftwareAES/AesRequest.h`,
  `PianoSensors/SensorsExtra.c` plus the read-only ext4 `persist` calibration pack, `PianoPower/ReverseVbus.h` with the
  PPS buck audit test, `PianoA830/adreno830/NativeAdrenoFenceSeq.h`, `PianoWifi`/`PianoDwc3` flow-control work,
  `tooling/bootimg/darwinboot/packed_ramdisk.py` with darwinboot patches 0003-0004, `tooling/firmware/bake-splash-logo.py`,
  the Bluetooth audio L2CAP capture tooling with docs/drivers/bluetooth-audio-analysis.md, and 39 new host test files.

## What the sync costs

- **The k27 patch numbers now collide.** Both lines wrote `patches/k27/0078` through `0089`: upstream's are the ten
  listed above, ours are the `piano-restart-*` family the installed kernel runs. Twelve prefixes are duplicated, which is
  what `scripts/ci/test-repo-manifests.py::test_patches` has been red about, and `package/include/tests/region0_allow_check.py`
  globbing `patches/k27/0089-*.patch` for the kernel's write-combining list got two files. Fixed in the same round: upstream
  keeps its numbers, because its own files name them (`README.md` links the ten, `scripts/ci/privacy-scan.allow` hardnames
  `0083-k27-volgrp-ids-...patch`, `tooling/kc/UPSTREAM` names `patches/k27-kc/0002`, and the kexts' comments read 0086/0087/0088
  as the sleep series), and our twelve go after the shared 0129 tail as 0130-0141 - which is also their chronology. The map and
  the reason are in `patches/k27/README.md`; `patches/k27-kc/0002`'s second owner became `0003`. What is left for the next
  kernel build is the content: our restart chain now applies after upstream's `0080` orderly-reboot guard in the same
  `machine_routines.c` path, so the relink is a review, not a `git am` of the two sets.
- **`NativeGopDisplay` hit kalloc's 16 KiB instance ceiling on the 27.3 line.** The sync's driver is 3798 lines larger
  than the one the board runs, and with the 27.3 `IOMobileFramebufferLegacy` at 9120 bytes the instance measured 16392,
  so `OSDefineMetaClassAndStructors` failed `sizeof(NativeGopDisplay) <= KALLOC_SAFE_ALLOC_SIZE`
  (`kalloc.h:1603`; the 27.0.1 base at 7640 is why this never tripped on the k27 line). Fixed by moving the layer-kind
  census out of the instance: `LayerKind *fKinds` allocated in `ensureBuffers`, freed in `releaseDisplayResources`, the
  census skipped without it. Instance now 15760, measured with the real flags (`NATIVE_GOP_IOMFB_ABI=2`), which leaves
  624 bytes for the diagnostics that keep growing here. The ceiling is worth remembering before adding instance state.
- **One install now carries two changes.** The keystore kext and a display driver the board has never run. The display
  gates (frametime, gop-shot, the ink ladder, `control-on-panel-check.ps1` including the `-Fullscreen` arm, the flip-drain
  leg) have to be read as the newer driver's baseline, not compared against ul141's numbers as if only the keystore moved.
- **Conflicts taken by hand (7).** `build-native-kext.py` keeps `--target` and `--compiler` next to upstream's
  `--recipe-dir`; `PianoDwc3/tests/run.sh` runs `bootguard_sdam_host` and `usbnet_txflow_model_host` next to our
  `reset_door_host`; `PmicAdc.h` keeps the `phasePin` cadence mark inside upstream's before/after pin bracket;
  `piano-frametime` keeps the backing-surface census next to the DPU flip ring; the boot-quiet job keeps
  `LaunchOnlyOnce` and its install note; the `AppleKeyStoreState` descriptor keeps the `IOBSD` match and probe score
  taken from the author's closed PR 11 rather than the export's `IOKit`; the lock keeps our `openarmboot` pin.
  Three upstream `.patch` files carry CRLF lines of their own and are now `-text` in `.gitattributes` (`a6ac71c1`), which
  is what made two of them read as permanently modified.

## Adoption audit: nothing upstream is left unread, and three capabilities were still unused

`upstream/main` is still `e6b67916` and `main` is 0 commits behind it, so there is no upstream content left to fetch.
Two checks back the claim that the merge kept what it carried:

- Every line the sync added (529 paths, added lines of 24 characters or more) was compared against the blob at `main`.
  None is absent, including the four files resolved by hand during the merge: `package/PianoDwc3/tests/run.sh`,
  `package/PianoThermal/PmicAdc.h`, `tooling/k27/build-native-kext.py`, `tooling/k27/kext/AppleKeyStoreState.json`.
- 30 sync-touched paths still differ from upstream, and each difference is a choice: 9 under `docs/`, plus
  `package/PianoTouch/TouchMatrix.h`, `package/PianoAudio/AudioDspLink.c` and its tests,
  `tooling/native/piano-frametime/*`, `tooling/native/pianousb-shell/*`, `tooling/k273/build-k273-image.sh`,
  `tooling/k27/build-native-kext.py`, `tooling/userland/com.unixnu.piano-boot-quiet.plist` and `unixnu.lock`.

What had not been adopted was usage rather than content. The upstream suites now have a local record:

| Upstream capability | Entry point | Local result on the desk Mac |
| --- | --- | --- |
| Device picker logic | `make -C firmware/bootmenu test` | first run here: 8 suites pass, including the AArch64 check that the picker and keyboard disassembly use general registers only |
| Standalone kernel contract | `python3 tooling/kernel/test-k27-kernel.py` | first run here: 5 tests, OK |
| Pinned Apple base kernels | `python3 tooling/repro/k27-inputs.py fetch-k27` | vma2 member fetched and decoded: 81,444,864 bytes, fileset `ca55ea8c4c86170e870380ae5501b8b43adb2d2d3db28be4531b3040653be203`, the digest pinned in `tooling/repro/pins.json` |
| Kernel build without a private tree | `K27_BUILD_ROOT` with `tooling/ci/k27-kernel.sh` | started here; `K273_TREE`, the override our builds had been passing, is upstream's deprecated legacy path and is no longer needed |

Two differences from the author's environment belong in writing. The CI job `kernel-kexts`
(`.github/workflows/build.yml:66`) takes `PIANO_KEXT_HEADERS_URL` from a maintainer-hosted artifact, so the four kext
header sets (`inc-hid`, `inc-net-piano`, `inc-gfx`, `storage-abi/include`) arrive prebuilt there; here they have to come
out of our own build, and `build-kernel.py --check-kext-headers` is the check that they do. And
`tooling/ci/stage-kdk-headers.sh` looks for the headers under `*Payload/Library/Developer/KDKs/*.kdk`, while our verified
27.2 KDK image expands to a different payload path and reports `no KDK payload in the verified DMG`. The staged subset is
the same set of files (`System` and `usr`, `*.h`, `*.modulemap`, `*.plist`, Tightbeam pruned); only the search path
differs, and the digest recorded by `--hash-tree` is computed here instead of copied from the author's tree.
## The exported series does not rebuild from the public baseline

The standalone route is the point of the sync, so it was run end to end rather than assumed. Every input came out
right: the pinned vma2 base from `k27-inputs.py fetch-k27` (decoded fileset digest matches `tooling/repro/pins.json`),
the 49 baseline patches at the pinned `abcbc18f` verified by `k27-inputs.py baseline` with exit 0, and the XNU content
pin `ac9718fb1af618d5ce8678d0dc6e8a58f252216f` fetched as a shallow tree. `baseline 0001-0049`, the repository's
`0050-0052`, and `patches/k27` `0053`-`0057` all apply with `git am`. `0058` does not:

```
error: patch failed: osfmk/console/serial_console.c:534
k27 kernel: k27/0058-k27-pstore-console-header-stored-11-times-too-DBGR.patch: patch does not apply to pinned XNU
```

The reason is in the exported pair itself. `0058` carries context lines from the older wording of the k27-0055 comment
(`default 2 MiB; piano runs use 7 MiB`, and a closing `No boot arg: nothing changes.`), while the exported `0055` says
`the piano default 7 MiB` and closes with the 2026-12-01 args-governance sentence. Both files are byte-identical to
`upstream/main`, so this is upstream's own inconsistency and not a local edit: the private tree already had `0055`
applied in its old form when `0058` was written, and the re-export was never rebuilt from scratch. With `0058` skipped
the remaining 66 patches fail as a cascade, so the true first break is one patch and the rest is unmeasured until it is
refreshed.

Two consequences for us. The device line keeps the legacy relink tree (`out/k273/k27-tree`, whose applied series tops
at the old `0089`, i.e. the renumbered `0141`), which is how the running 27.3 kernel was built. The standalone refresh
becomes its own branch: regenerate the context of `0058` from the state after `0055`-`0057`, keep the `DBGR` header
change and the new `PSTORE_HDR_BYTES`, re-measure the rest of the series, and only then retire `PIANO_K27_TREE`.
Reproduce with: shallow XNU from a local mirror at the pinned commit, the verified 49-patch baseline directory, the
repository overlay, then `git am` in patch order.