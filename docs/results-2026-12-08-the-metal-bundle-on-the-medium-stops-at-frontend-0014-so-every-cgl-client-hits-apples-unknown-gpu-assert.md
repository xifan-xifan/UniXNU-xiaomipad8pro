# 2026-12-08 - the Metal bundle on the medium stops at frontend 0014, so Apple's GL-on-Metal renderer takes its "Unknown GPU!!" assert in every CGL client

## The assert, read off the same function

`out/crashes/Safari-165500.ips` aborts in `AppleMetalOpenGLRenderer GLDDeviceRec::initWithDisplayMask(unsigned) +2484`
through `Metal MTLReleaseAssertionFailure`. The same binary on the macOS 27.2.1 host
(`/System/Library/Extensions/AppleMetalOpenGLRenderer.bundle/Contents/MacOS/AppleMetalOpenGLRenderer`, arm64e) places that
function at `0x6184`-`0x6b5c`, with `bl _MTLReleaseAssertionFailure` at `+0x9b0` and the `brk #1` that raises SIGABRT at
`+0x9b4` - the crash's `+2484`. The block that reaches it is a vendor/family gate, not a display lookup:

- `strstr(vendorName, "AMD"/"ATI"/"NVIDIA"/"Intel")` picks the x86 vendor row and returns;
- otherwise `supportsFamily:` is asked with `0x3ef` (MTLGPUFamilyApple7), then `0x3ed` (MTLGPUFamilyApple5);
- neither YES: `NSLog`, then `MTLReleaseAssertionFailure("initWithDisplayMask", 405, "0", 0)` and `brk #1` - process fatal,
  before any window exists.

So the abort answers one question: the Metal device handed to the renderer said NO to both Apple7 and Apple5.

## What is on the board

The bundle is `/Library/GPUBundles/NativeAdrenoMetal.bundle` on the Data volume. The last swap was 2026-12-03 23:12
(`logs/ul95fix-bundle.log`: "pushed plugin CDHash acbc2022a955cc1b2f707734cf46fac91e2994a9", "PASS swap"), and nothing has
swapped it since - the ESP images since then carry their own kexts but the bundle is a file on Data.

That CDHash is `out/turnip-a830/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal` on the build host
(2026-12-03 22:31, `codesign -dvvv` CandidateCDHash `acbc2022...`), and:

- `strings -a` on that binary finds no `AppleMetalOpenGLRenderer` at all;
- the source it was compiled from, `out/turnip-a830/plugin/frontend.mm`, has no `FamilyCallerGLD` and no `gldRendererImage`.

`tooling/metal/turnip-a830/frontend/0015-frontend-gld-apple7.patch` is what adds that caller class and the YES for Apple7, and
`0020-frontend-gld-command-queue.patch` is the other GLD patch; neither is in the installed bundle. `0011` is (its
`browserGpuImage`/`FamilyCallerBrowserGPU` rows are in the same file), which is why WebGL through ANGLE works and Safari paints
at all - only the CGL path is fatal. The same file also accepts `0013-frontend-apps-answers` and `0022-frontend-ml-apple5` as a
dry-run patch, so treat any device-side claim about those two as unverified on this bundle.

This is the whole explanation for `docs/results-2026-12-08-safari-aborts-in-the-opengl-on-metal-device-init-while-webkit-asks-for-the-screen.md`:
WebKit's ordinary screen-property collection creates a GL device in every new web process, and on this bundle that device init
cannot pass the gate.

## What a rebuild needs, measured on the host rather than assumed

`tooling/metal/build-turnip-a830.sh --check-inputs` plus `build-kernel.py --hash-tree` on the mac-lan host, 2026-12-08:

- Bridge: every copy on the host (the one under `k27-tree/out/metal/bridge/`, its `target/` copy, and the two under
  `dp2-main`) is `83c29eaf...`, which is the locally built staticlib; the script's pin is the historical `81d46fae...`.
  The override the flow expects is `PIANO_METAL_BRIDGE_SHA256`, with `check-bundle-paths.py` as the gate that refuses a
  build which leaks host paths. The Rust toolchain the bridge wants is present
  (`/Users/zhangqi/rust-nightly/bin/cargo`, the path `tooling/metal/build-metal-bridge-macos-host.py` defaults to); a
  non-login ssh just does not have it on `PATH`.
- Mesa: the default `TURNIP_MESA_DIR` (`UniXNU-turnip/.cache/mesa-work`) hashes `9af87599...` against the pin
  `72651a5e...`. `out/turnip-inputs/mesa-cecc0e9.tar.gz` is a partial tree - the darwin patches report
  `No file to patch` for `src/freedreno/vulkan/tu_knl_darwin.cc` against it - so it hashes `8a6a494a...` clean and
  `d913035b...` with this series forced onto it, and neither can be the pin. The pin is the full Mesa at base
  `3effa3d53bbee7898091761fc21714a50dc5f467` with MR !31388 head `a60a98b0438f8c27a269c50705d1ab3d8ecacae2`
  (`tooling/metal/UPSTREAM:66-71`).
- Frontend: `UniXNU-turnip/drivers/AdrenoMetal` hashes `1c25c426...` against the pin `8a4ba451...`; that tree is
  `UniXNU/AdrenoMetal` (NativeMetal `fb063de` in the VM's recipe, `tooling/metal/UPSTREAM:105`).

So this is a fetch-to-the-pin job, not a patch job: Mesa at the revision above, `AdrenoMetal` at the pinned tree, then
`tooling/k273/recipes/metal-bundle-update.sh` (rebuild the bundle, put its CDHashes in front of the installed trust
cache, ship it with `tooling/native/metal-bundle-swap.ps1`, which keeps `NativeAdrenoMetal.bundle.prev` as the way back),
and the host gate `tooling/metal/turnip-a830/test-family-host.sh` - its `as-gld` run is precisely the case the installed
bundle fails.

## The cheap A/B that is not applied

`piano-gpu-gl=0` (`package/PianoA830/board/PianoA830.cpp:3394`) removes `IOGLBundleName`/`IOGLESBundleName`, so libGFXShared
enumerates no renderer, `gldCreateDevice` is never called, and the assert path disappears for every CGL client. The cost is
legacy GL only (VLC's `caopengllayer`, mpv `vo=gpu`, `cgltest`); Metal and ANGLE-backed WebGL are untouched. Kept as the
fallback if the pinned inputs cannot be restored.

## Measured on the build host at 19:0x, after the fetch attempt

- The released asset is not the way out. `NativeAdrenoMetal` from release v0.2.1 (23,506,512 B, downloaded on the Windows host) carries
  patch 0015's sampler clamp (`sampler maxAnisotropy`, `clamped to 16`) but neither half of its GLD gate: `AppleMetalOpenGLRenderer.bundle`,
  `gldRendererImage` and `metal: family Apple7 answered` are all absent. Swapping the upstream bundle cannot pass Apple's gate.
- The Mesa pin is a different source than the tree we can build. Every prepared work tree on mac-lan hashes
  `9af85799...`-class `9af87599d18e27c677ef249706f9e687fbf8b6b773a7d86fcce68d4227f5a9e2` - `UniXNU-turnip/.cache/mesa-work`,
  `mesa-pinned`, `turnip-native`, `turnip-rebuilt`, `turnip-mesa-check`, and a fresh `build-mesa-work.sh` run from
  `out/turnip-inputs/mesa-cecc0e9.tar.gz` plus `patches-mesa` (22 of 23 applied, `turnip-gmem-mutable-swap.patch` left over, which
  `--expect-left` does not suppress) plus `k27-tree/patches/mesa-macos`. The pin is
  `72651a5e...`, and `tooling/metal/UPSTREAM` ties that digest to Mesa MR !31388 head `a60a98b0` on base `3effa3d5`, not to the
  Droid-VM `cecc0e96` snapshot the local tarball is. So this is not a patch-selection problem: the base has to change.
- The frontend pin is an unlabelled intermediate. `drivers/AdrenoMetal`, the `fb063de` tarball, and the `main` HEAD tarball
  (671,625 B, fetched on the Windows host and scp-ed over) hash `1c25c426...`, `1c25c426...` and `d45af347...`; the pin is
  `8a4ba451...`. Walking `AdrenoMetal`'s history for the tree that hashes to the pin is the only honest way to close it.
- What that leaves, in order: (1) Mesa at the MR revision plus the same patch set, and the `AdrenoMetal` commit that hashes
  `8a4ba451`; (2) if the fetches cannot be made, the declared-override route that `tooling/metal/UPSTREAM` already documents
  (`TURNIP_MESA_DIR_SHA256`, `TURNIP_FRONTEND_DIR_SHA256`) - a named alternate snapshot, recorded in `artifacts/ARTIFACTS.md`
  with both digests, and a full re-acceptance of the machine because the GPU userspace changed under it.
