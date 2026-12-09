# 2026-12-09 - a kernel recipe that stops at 0089, and a cursor that moves without a hand

Two things had to become true before the pointer complaint could be chased to the end: the kernel on the tablet had to be
reproducible from this repository, and a laggy pointer had to become a number the board can produce while nobody is touching it.

## 1. The capped series, and why `--top 89` used to mean "everything"

The installed kernel declares `kernel-k273-0089-s0001-native.macho` (`out/persistent/ul188-contract120.json`, kernel sha
`d9091abf3d5e7966`), but a k273 train is `patches/k27 0053..K27_TREE_TOP` + `patches/k273` + **every later `patches/k27` patch**,
so `K27_TREE_TOP=89` still carried 0090-0141 and stopped at 0130 exactly the way the uncapped build did
(`docs/results-2026-12-09-the-clean-k273-series-stops-at-0130-because-the-tail-was-authored-on-the-prepared-tree.md`).
`K27_SERIES_CAP` (`tooling/repro/k27-inputs.py:series_cap`) caps that tail, and `tooling/kernel/build-kernel.py` puts the cap in the
build-root name, so a tree built at a different cap cannot be mistaken for this one. A `--dry-run` plan at top 89, cap 89 lists
98 patches, none of them 0090 or newer, and the root is `k273-native-wc-0089-cap0089`.

Host tests on the macOS build host: `tooling/repro/test-k27-inputs.py` and `tooling/kernel/test-k27-kernel.py` both pass.

## 2. The KDK the build was silently not using

`tooling/ci/stage-kdk-headers.sh` looked for `*Payload/Library/Developer/KDKs/*.kdk`. Kernel_Debug_Kit_27.2 (26C5035r) has no
`.kdk` wrapper at all, so staging failed with "no KDK payload in the verified DMG" and `tooling/native/ul205-clean-build.sh`
quietly reused the set staged here for the 27.0.1 line. That tree has no `System/Library/KernelSupport`, and the kernel's own
`libkern/libkern/amfi/amfi.h` includes `CoreEntitlements/V2/Kernel.h`: the build ran for minutes and then died in `pmap.o`.
With KernelSupport staged, the next misses were `CoreEntitlements/V2/API.h` and `TrustCache/API.h`, which are not in `KDK.pkg`
at all - they are in `KDK_SDK.pkg`, under `Kernel.framework/Versions/A/PrivateHeaders/platform`, and the kernel's own include
line names `.../Versions/A/Headers/platform`, `.../PrivateHeaders` and `.../PrivateHeaders/platform`. So a 27.2 header set has to
merge **both** payloads, which is what the finder does now, and the staging step refuses a set that has no headers under either
of those two paths instead of letting a build discover it twenty minutes later. Staged set: `kbuild-0146/kdk-notb`,
tree sha `d7c923e907c2f457`.

Baseline patches 0001-0049 are read from `~/Codex/k27-baseline-49` (`K27_BASELINE_DIR`) rather than fetched: the HTTPS fetch dies
mid-transfer from this host (`urlopen SSL UNEXPECTED_EOF_WHILE_READING`), and every file is still verified against the pinned
manifest before it is applied.

## 3. What the board said when the pointer moved without a hand

Boot of 18:37, installed set, read over Wi-Fi ssh.

- `machdep.piano_keyboard_pointer` reads `reports=0` for the whole boot while the cover's pad is attached (`attached=1`,
  `hall=0`, `piano-keyboard=2`) - and the IORegistry shows `Piano Keyboard Cover Multitouch` and `Piano Keyboard Touchpad`
  (vendor 6900, product 20555). The pad's pointer goes out through the multitouch route, so the wheel-path counter counts
  nothing on the installed set. It cannot grade this complaint.
- `piano-pointer drag` posts 90 `kCGEventLeftMouseDragged` events and the cursor does not move at all (`cursor 10.0 10.0`
  before and after). A posted event that WindowServer ignores is not an instrument.
- `piano-pointer sweep` (new) warps the cursor with `CGWarpMouseCursorPosition`: 720 steps in 12 s, 719 read back at a different
  x, ending at 1143,534. The cursor really moved on the desktop's own coordinates.
- Beside that sweep: `clean: shown 1348 skip 1344` did not change by one, in `piano_dpu_clean_skip=1` *and* `=0`, while
  `intf1` frame counter advanced 3987 frames in 8 s - the panel keeps scanning and the DPU puts up no new content.
  `gop-shot` says `no readable scanout`. `machdep.native_gop_gpu_presenter` is all zero (`offered=0`), and
  `machdep.piano_dpu_idle_state` refuses to run at all: `why="direct scanout owns the flip path (piano-dpu-direct-scanout)"`.
- So the pointer complaint still has two live halves, and the warp settles neither: a warp is not a device, so the input side
  needs a finger on the pad (`sh /Users/Shared/pt-skip-ab.sh 8` measures both legs around a real swipe), and the display side is
  the wall already named on the morning of 2026-12-09 - one swap per pointer report, presented at the two-frame interval, with
  WindowServer at 50-84 % of a core, and no static base for the A830 producer lease to cover.

## 4. Where this leaves the build

`ul205-clean-build.sh` at top 89 / cap 89 is running against the merged 27.2 headers in `kbuild-0146`. The kernel objects it
produces are the first ones since 2026-12-01 whose recipe can be written down and repeated: pinned XNU `ac9718fb1af6`,
baseline 0001-0049 by hash, `patches/k27 0053-0089`, the three `patches/k273` relink patches, and the eight `patches/armcpu`
entries the standalone recipe adds.

The kext objects are a separate gap: the four header sets the kext recipes read (`inc-hid`, `inc-net-piano`, `inc-gfx`,
`storage-abi/include`) went with the prepared tree that was deleted, and nothing in `~/Codex` carries them any more.
`inc-hid` re-derives from the 27.2 SDK (`rsync` of `IOKit.framework/Headers` plus `libkern`, `mach`, `sys` from the SDK's
`usr/include`) into `~/Codex/kext-headers/out/x12377/inc-hid`, and the compile recipes come from the same build root as the
kernel (`out/x12377/build/xnu/k27-native-obj/DEVELOPMENT_ARM64_BCM2837`). `package/PianoKeyboard` includes only `IOKit/...`
paths, so that one kext can be rebuilt on its own; the graphics and storage wrappers need `inc-gfx` and `storage-abi/include`
filled from their feeds first.
