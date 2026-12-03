# The frontend asked for the display hold only of a process called `backboardd`

Read on the board at 07:54 and 08:00 on the ul75 line (`ul75-hold.img` `f7b4a44b8425544c…`, the bundle `d9d2f97d…` pushed at 07:27).

`machdep.piano_gpu_hold` said `display hold on: 2 tunnel connection(s), 0 outstanding, 0 tickets, 0 ends`, and stayed at
zero tickets through a whole boot. Everything the kernel needs is in place: `piano-gpu-hold=1` is on the line, the
accelerator answers to the class name this board registers (`/Users/Shared/opentest2`: `AGXAccelerator: service 7439`,
`open 0x4149 -> kr 0`, `probe selector 0`), and the hold method is answered for the render server. So the frontend never
asked, and `displayhold::available()` is a `static const bool` computed once, which means one closed gate at process
start is a permanent no for that boot.

The closed gate is the first one in that function (`frontend.mm:3103`):

    if(!gEncodeThread || !isRenderServer() || access("/private/var/ngpu/debug/no-display-hold",F_OK)==0)return false;

and `isRenderServer()` (`frontend.mm:672`) is

    static bool isRenderServer() {static const bool renderServer=!strcmp(getprogname(),"backboardd");return renderServer;}

`backboardd` is the name the DroidVM guest runs its render server under. This board's render server is SkyLight's own
`WindowServer` (pid 158, `/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer`), so the
comparison fails, `available()` latches false, the hold tunnel is never opened, and the display never overlaps the next
frame's encoding work. The same file already knows the real name two screens above, in `gEncodeThread`:

    (isRenderServer() || !strcmp(getprogname(),"WindowServer") || access("/private/var/ngpu/debug/encode-thread",F_OK)==0)

`0014-frontend-display-hold-render-server-name.patch` applies that idiom to the hold's gate. Rebuilt bundle:
`NativeAdrenoMetal` CDHash `0a382abcac9ab05df529130822a7c2f0e17f1f59`, sha256
`0e15d59ae23fb5c0a2a27c4094f4c4a849693277c8fbc364b8b3eef4cd12f964`.

## The trust cache carried one plugin at a time, so a swapped plugin was untrusted for one boot

`stage-soft-metal.py` builds the bundle module from the bundle directory it is given, and this chain rebuilt it on top of
`out/installed/kernel.macho.trustcache`, which carries no plugin at all. The result was a cache with exactly the hashes
of the bundle built that round:

| cache | module hashes |
|---|---|
| ul74 (`959ba14b…`, read out of `ul74-hold.img` with `common.fat32_read`) | `63c935fb8a4e3dd6…` (plugin), `abf4a1776ab12d60…` (dylib) |
| ul75 (`22dfc4e4…`) | `abf4a1776ab12d60…`, `d9d2f97d76c4408a…` |

so the ul75 ESP booted once with the ul74 plugin on Data, which nothing trusted: WindowServer read `MetalPluginName`,
opened the accelerator with type `0x5` and got `0xe00002c7`, and never reached `0x4147`. The report on Data says what that
ends in (`logs/ul75reports/WindowServer-2026-12-02-152712.ips`): `EXC_CRASH (SIGABRT)` in
`__WSSystemCanCompositeWithMetal_block_invoke`. SkyLight aborts on purpose when Metal cannot composite, and the boot guard, finding no healthy desktop, reset the board into ABL.

`tooling/k27/merge-trust.py` now takes the cache the installed ESP really carries and adds hashes on top, so old and new
load and `NativeAdrenoMetal.prev` stays a way back. `ul76-hold.img`
(`cc193c467efb54c776afd2e1bbd0475e73964ec8098b658f7d881f42220f9335`, built `--base ul75-hold.json --trust …` with the boot
line byte for byte the base's) carries `d9d2f97d…`, `0a382abc…` and the dylib together.
## The frontend's other gate was already satisfied on this board

`displayThread()` (the second gate in `take()`) wants the calling thread named `com.apple.coreanimation.display.` and this
board's WindowServer has exactly that: `com.apple.coreanimation.display.external-0`, in every `sample` of WindowServer
taken on this machine (`logs/ws-samples/ws-wsh5.txt`, `ws-ul71wsh.txt`). So with the name gate fixed, a ticket is the only
thing left between the display thread and an overlapping frame; the tunnel itself was proven reachable above.

