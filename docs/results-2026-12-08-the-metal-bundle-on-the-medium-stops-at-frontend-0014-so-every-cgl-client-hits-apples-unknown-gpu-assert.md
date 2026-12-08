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

## Moving the bundle is blocked on inputs, not on the patch

`tooling/k273/recipes/metal-bundle-update.sh` (rebuild, extend the trust cache, then `tooling/native/metal-bundle-swap.ps1`) is
the documented path, but `tooling/metal/build-turnip-a830.sh --check-inputs` on the mac-lan host refuses every pin with the
trees that are present (bridge `83c29eaf...` vs the pinned `81d46fae...` at `/Users/zhangqi/Codex/k27-tree/out/metal/bridge/
libnative_metal_bridge.a`, Mesa `9af87599...` vs `72651a5e...`, and no Rust toolchain on that host), so the bundle cannot be
rebuilt until the pinned inputs are put back per
`docs/results-2026-11-27-metal-bridge-inputs-pinned-to-one-line.md` and `tooling/metal/build-metal-bridge-macos-host.py`.

## The cheap A/B that is not applied

`piano-gpu-gl=0` (`package/PianoA830/board/PianoA830.cpp:3394`) removes `IOGLBundleName`/`IOGLESBundleName`, so libGFXShared
enumerates no renderer, `gldCreateDevice` is never called, and the assert path disappears for every CGL client. The cost is
legacy GL only (VLC's `caopengllayer`, mpv `vo=gpu`, `cgltest`); Metal and ANGLE-backed WebGL are untouched. Kept as the
fallback if the pinned inputs cannot be restored.
