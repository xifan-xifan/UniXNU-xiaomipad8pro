# 2026-11-30: the idle desktop starves the GPU fallback path, and the panel loops three frames

Owner report at 22:1x was Safari fullscreen on bilibili freezing and flicking between a few pictures; at 23:0x the same
flicker was still there on the desktop with Safari quit. The 22:4x pass (see
`results-2026-11-30-fullscreen-video-loops-three-frames-because-the-gpu-pool-is-full.md`) pinned the panel as innocent. This
pass pins the fault to one code path: every GPU buffer request that the shared BO pool will not serve is dead, and it stays
dead for the rest of the boot.

## What the panel and the compositor were doing

`tooling/native/display-watch.ps1 -Tag deskloop` (`logs/display-watch-deskloop-224331.log`), desktop only, no player:

    22:43:37 hz=119.9  frame=327755 layer=3200x2136 surf=6.0.0.0 (cyc) skip=36936+47 failed=0 gpu=222/607
    22:43:52 hz=119.97 frame=330050 layer=3200x2136 surf=6.0.0.0 (STUCK) skip=37117+44 failed=0 gpu=222/607
    22:44:27 hz=120.04 frame=333716 layer=3200x2136 surf=6.0.0.0 (STUCK) failed=0

The INTF counter runs at 120.0 Hz, `failed=0`, and the swap surface id rotates over 4/5/6 - the pictures the owner sees are
the three swap surfaces, re-presented. Nothing is being produced between them.

`sample 160 8` on an idle desktop: 297 of 301 samples in `update_display_callback` -> `CGXUpdateDisplay` ->
`WS::Updater::UpdateDisplays` -> `CompositorMetal::composite` -> `CA::OGL::render_layers`, and at the leaf
`CA::OGL::FilterNode::apply` -> `SDFElementGroupNode::retain_surface` -> `Context::create_surface` ->
`-[NBDeviceMethods newTextureWithDescriptor:]` -> `metal2vulkan_runtime::texture::...::recycled_image` -> `tu_AllocateMemory`
-> `darwin_bo_init`, where 15 samples sit in `dw_call` (the BoAlloc ioctl) and 9 in `tu_darwin_capacity_retry` -> `usleep`.
WindowServer runs 77-106 % of one core with an empty desktop and a load average of 1.7.

## The wall is the fallback path, not RAM and not the panel

`machdep.piano_gpu_paged` on that same idle desktop (55 min uptime):

    alloc pool   kib=11227816 fails=0       n=2261 backed=2261
    alloc mapped kib=3770868  fails=1240178 n=634  backed=634
    p0b ... pool=1022/1024M owned-mapped=509M imports=96M

`fails` moved 1,079,041 -> 1,086,338 in 15 s (about 490 a second) with `fail-kib` at 19.4 TB cumulative. The pool path never
fails; the direct ("mapped") path is frozen at 381 objects / 476 MiB while its failure counter climbs. `vm_stat` shows 2.0 GiB
of free pages at that moment, so XNU is not out of memory, and the earlier cold-boot console lines say what the fallback is
spending (`logs/usb-console/ul42colds-cold3-com.log`):

    PianoA830: gpu bo lifetime: kva-current=1318592512 kva-peak=1335009280 allocs=297 frees=123 range-hole=unavailable

The path into that wall is in `NativeAdrenoUserClient.cpp:450-480`. Every connection but the render server is given a pool
reserve (`setReserve`, `keep_pool_`), and a client only gets pool pages while `poolFreeBytes() >= keep_pool_ + bytes`. With
the pool at 1022/1024 MiB that is false for every request, so each non-render-server client falls outside the pool, into
`NativeAdrenoMemory.cpp:786` (`mapped-descriptor-create`), which answers NoMemory forever. That is the flicker: the
compositor's own surface work keeps the pool full, everyone else's buffers fail, the composition rolls back, and the panel
scans the three surfaces it has.

Reproduced from a clean boot (`shutdown -r now` at 22:53, same installed set): `pool=850/1024M` one minute after login,
`pool=1010/1024M` with `fails=22146` at five minutes with the restored Safari session, and after `killall Safari` and its
WebContent/GPU helpers the pool stayed pinned at 1022/1024 MiB with the direct objects pinned at 381 and the failure rate
still about 490 a second. Nothing recovers it: the state is terminal until the next boot.

`machdep.piano_gpu_pool_bypass=1` does not help and is not expected to. The bypass only diverts a request away from the pool,
and with `piano-gpu-user-vm` absent the diverted request lands on the same dead mapped path (`NativeAdrenoUserClient.cpp:459`
takes `allocateUser` only when `NativeAdrenoMemory::unmappedUser()`). Measured: `fails` climbed 1,079,041 -> 1,086,338 across
the 15 s with the bypass on, the same rate as before, and the knob was set back to 0.

## What is being tried

`piano-gpu-user-vm=1` is the existing switch for exactly this shape of failure: a prepared, wired named VM object for
non-contiguous user BOs that cannot use the pool, which "removes fallback-sized kernel VA use" while the pages stay wired
(`docs/drivers/gpu.md`, "User BO fallback without a lifetime kernel mapping"). It is experimental and not tablet-qualified,
so it is tested as one variable on its own. The ESP `out/persistent/ul43-uservm.img` (SHA-256
`f6c69efb9db82e7064bd0465fa87953d84b53d8df6a17482549e5a57a32af400`) is `ul41-touch0` + `--switcher` (byte for byte the
installed `ul42-switch` set) with that one argument added to the ADT tail (817 B), built on `mac-lan:~/Codex/piano-esp` at
`45ef4b3a`; entries `['macos','macos-diag','fastboot']` + switcher + actions, default `macos`, seed `b2583ea517732505`, store
`linux_data` LBA 117735999. Rollback is `out/persistent/ul42-switch.img` (`d44cb9c2...`).

## Tooling added

`tooling/native/gpu-fill-watch.ps1` with `tooling/native/gpu-fill-probe.sh`: one row per sample with the pool in use and
reserved, the scattered wired BOs and imports outside it, live BO counts and cumulative direct failures per path, XNU's wired
and free pages, load average and the top CPU holder. A leak reads as a slope with nothing running; a pool that never empties
reads as in-use pinned at the ceiling while its live count falls. The probe travels base64-encoded so the remote shell never
sees unbalanced quoting.

## Follow-up on the installed boot, 11 minutes in

`logs/gpu-fill-ul43fill-232101.log`, idle desktop, nothing running:

    23:22:02 pool=738/1024M ... alloc pool fails=0 n=1184 backed=1184 alloc mapped fails=0 n=0 backed=0 | load 2.96
    23:30:08 pool=686/1024M ... alloc pool fails=0 n=1205 backed=1205 alloc mapped fails=0 n=0 backed=0 | load 0.31

The pool peaks at 738 MiB and then falls back to 686 instead of pinning at the ceiling, both fallback paths report
`fails=0`, and the load average settles at 0.21-0.31 with only the probe itself in the top CPU slots. `top -l 3` puts
WindowServer at 0.7 % against 77-106 % on ul42 with the same desktop. The desktop screenshot taken during the write round
(`out/shot-ul43-first.png`, 3200x2136) shows the wallpaper, Dock, Finder and TextEdit windows rendering normally, so the
write-combined VM backing is not corrupting the scanout. What remains unproven is the load case that triggered the report:
Safari with bilibili in fullscreen, which makes sound and so belongs to the daytime window, and the owner looking at the
panel to say whether any flicker is left.
