# 2026-12-06 - the GPU sandbox was the one door between Safari and the Adreno

Two symptoms that looked like one glass defect turned out to share one cause, and the cause was not the panel, the display path or
CoreGraphics. `com.apple.WebKit.GPU` was refused `file-map-executable` on
`/Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/...`, so Safari's render server never loaded our Metal plugin, while
every unsandboxed process - WindowServer, a plain uid-501 binary, our own probes - loaded it and answered `Adreno (TM) 830`. That is
why the same group painted correctly in `ink-host-check.ps1` (`all 16 primitives reach the panel`, `docs/results-2026-12-06-a-native-app-reaches-the-glass-and-every-coreanimation-group-arrives.md`)
and disappeared in the browser: the four cells that never arrived (`2 opacity .6`, `3 parent .6`, `10 mask-image`, `15 blend screen`)
are exactly the primitives WebKit rasterises offscreen in its GPU process. Owner-visible, it is bilibili's control bar and every white
glyph that only appears when the pointer touches it: drawn, composited nowhere.

## The door, and the switch the author already built for it

IOGPU's `+[IOGPUMetalDevice registerAcceleratorService:]` looks for `<MetalPluginName>.bundle` in `/Library/GPUBundles` first, then in
`System/Library/Extensions` (`docs/data-store.md` section on the Metal plugin). GPUProcess.sb allows
`file-map-executable (subpath "/System/Library/Extensions")` and has no such rule for `/Library/GPUBundles`, so the first search path is
the one a sandboxed helper cannot use. k27 0002/0038/0039 give the kernel the answer: with the boot argument `sheng-gpu-addon=1` it
mounts `/private/var/ngpu/addons` read-only as a bindfs union view over `/System/Library/Extensions` after the Data mount
(`kern_exec.c: native_gpu_addon_prepare`, described in `tooling/userland/stage.py`'s `GPU_ADDONS` block), and 0074 adds the App
cryptex twin for Chrome's profile. The strings `sheng-gpu-addon`, `ngpu/addons` and `ngpu/app-library` are all present in the
installed collection `kc-ul139-0089.bin`.

## What was put on the tablet

- `cp -c` of the seed's own bundle to `/private/var/ngpu/addons/NativeAdrenoMetal.bundle`, root:wheel, xattrs cleared: its
  `Contents/MacOS/NativeAdrenoMetal` is `sha256 630786a49a455274...`, byte for byte the plugin whose CDHash is already in the ESP trust
  cache, so no new material and no new trust cache.
- `ul141-gpuview.img` (`sha256 26069e64dc73c0ce...`), `ul140-failover600.img` with exactly one argument added (`added:
  ['sheng-gpu-addon=1']`, `dropped: []`, the line 700 to 718 bytes), payload and KC carried, entries `macos`, `macos-diag`, `fastboot`
  plus the switcher and the actions. Installed with `tooling/native/esp-write-round.ps1 -Tag ul141`, which reported
  `live args: MATCH` and `mode: live 120 Hz` on the first boot (`logs/ul141-flash.log`).
- `mv /Library/GPUBundles /Library/GPUBundles-seed-hidden` on the persistent store, which is the `move` mode stage.py describes: the
  bundle now exists for IOGPU only through the view, so WindowServer, Safari and Chrome all take the allowed path.

## Verdict

`tooling/native/gpu-view-check.ps1` (new, `logs/ul141-gpuview4-gpu-view.log`) reports all five legs green: the argument is live, the
view is mounted (`/private/var/ngpu/addons on /System/Library/Extensions (bindfs, local, nosuid, read-only, union, nobrowse)`), the
23,338,752-byte plugin answers at the view path, the seed copy is hidden, and no `file-map-executable` refusal naming the plugin
appears in the window. `ink-ladder-check.ps1` then says `verdict: all 15 primitives reach the panel` on that boot
(`logs/ul141-ladder1-ink-ladder.log`), again after a `normal-restart-round` that took the board down for 202 s
(`logs/ul141nr1-normal-restart.log`, `logs/ul141-ladder3-ink-ladder.log`), and the bilibili front page shows its white header icons
without any pointer on them.

## Two things this round found that are not the same bug

The ESP builder could not rebuild the installed set at all: `common.check_store_size` places a 24 GiB store's window at LBA 117998394,
where every installed line says 117735999. The tablet explains the gap - its ESP is partition 37 appended at the end of LUN 0
(`esp=sda37 994318336 2097152`, first LBA 124289792), so `linux_data` ends at 124289791 and the bound window is
124289791 + 1 - 262144 - 6291649 = 117735999, while `common.DATA_LAST` still describes the older layout whose ESP was carved inside
`linux_rootfs`. Rather than move a store that the tablet already has, `build-k273-esp.py` gained `--carried-store`: the line must open
the window, size and seed the base record itself records, and the collection must carry the data-store guard (24b63d0d, covered by
`tooling/persist/test-k273-only.py`).

Desktop widgets stay a content-host gap and not a paint gap: `chronod` asks for `com.apple.clock.WorldClockWidget`, logs
`[com.apple.chrono:placeholder]`, and never starts a renderer because `FuseBoard.framework` and `WidgetRenderer` are not on this
system volume - `PlugInKit.framework` is. That is a system-volume question, and `widget-host-check.ps1` keeps the row open.
