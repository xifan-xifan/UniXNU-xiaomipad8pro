# Counting the render server's main thread as a display thread opens the hold: 798 tickets, 60 to 72 Hz

2026-12-03 19:35 (+08). ESP `ul91-holdthread.img` (sha256 `e14aca942ba255bf78b35111c16975e6720f696c9af99f4f511f869846e20f02`,
built by `tooling/k273/recipes/metal-bundle-update.sh` on base `ul90-asks.img`; `kc/adt/seed unchanged: True`), trust cache
`0831d18224d80763`, which carries both the plugin that was live (`6800e8fe`) and the new one. `esp-write-round -Tag ul91holdthread`
19:22:35-19:32:06 passed (daily-args PASS, touch-flip 2 as measured good, marker written before the swap and read back after the
first boot). `metal-bundle-swap -Tag ul91metal` pushed `NativeAdrenoMetal` `996593702b0d1bec…` (CDHash `b08007ff797122c138b2926694f1d62fbee52f95`)
and `libvulkan_freedreno.dylib` `534acdc8e45a…`, rebooted, and reported `PASS swap` at 19:33:59 with that CDHash live.

## The hold is taken now

After this boot, with frontend 0018 (only `displayThread()` gained `ws_main_thread`):

    machdep.piano_gpu_hold: display hold on: 8 tunnel connection(s), 0 outstanding, 798 tickets, 798 ends (0 with nothing held), fence target 1689
    machdep.piano_gpu_tunnels: asks 8,WindowServer/720a=0,WindowServer/720a=0,...

Every ask is `0x720a` with status 0, all from WindowServer, and tickets equal ends - the render server takes one hold per frame
and ends it, which is the bargain `NativeGopDisplay` covers with `holdCoverFence`.

Two things from the previous note are corrected by this boot. WindowServer writes `/private/tmp/hold-WindowServer.txt` once the
hook runs, so the missing file was the hook never running, not a sandbox-blind sink (the extra sinks stay because a note that
lands nowhere is still worthless). And the kernel never refused a hold: 0x720b, the refusals ul90 recorded, is surfacesync's
method, which this kernel does not implement at all; that channel is still dead and is not what capped the frame rate.

## What it is worth on the glass

`piano-frametime --fps 120 --seconds 60 --load 16` as the console user, over which the DPU latched 4546 frames
(`machdep.piano_dpu_snapshot` clean `shown` 767 to 5313) and the GPU granted 4549 holds:

    display-link target 71.82 Hz over 4308 intervals, p50 14.178 ms, p99 23.423 ms, 2516 off the vsync grid, 2891 missed vsyncs, 0 duplicates
    presentedTime: zero on 4309 of 4309 (the documented HOLD in docs/drivers/presented-time.md, not a regression)

Against the same probe on `ul87-nocensus`, where no hold was ever taken: 59.98 Hz. The presenting thread no longer drains -
`waitUntilScheduled` with a ticket waits only for the previous deferred buffer - so the frame interval went from a hard
16.7 ms (every other vsync) to 14.18 ms, i.e. a frame every ~1.7 vsyncs. The remaining gap to 120 Hz is that fraction: the
display-link callback is still late on 2891 of 4308 intervals rather than missing whole frames.

Read together with `docs/results-2026-12-02-the-desktop-composes-at-119-hz-and-only-web-content-drops-it-to-58.md`, the desktop
with nothing animating is the number to compare with the 8.333 ms grid, and this probe window is continuous full-screen content
at `--load 16`. The cadence row of `daily-checks -Tag ul91hold` decides whether this is the row's PASS (>= 110 Hz) or the
saturating-swap-path note, and the idle desktop reading is recorded with it.

## Where the frame goes now (same boot)

Load does not move it: the same probe at `--load 0`, `4` and `32` read 72.64, 71.68 and 71.76 Hz with p50 13.95, 14.24 and 14.24 ms
(`logs/ft-ul91L{0,4,32}.json`). So the 14 ms is a fixed per-frame wait, not GPU throughput.

`sample 158` while the probe runs, on `ws_main_thread` (89 samples inside `-[NBCommandBuffer commitAndWaitUntilSubmitted]`):

    75  -[NBCommandBuffer commit] -> displayhold::take() -> IOConnectCallStructMethod -> IOConnectCallMethod -> io_connect_method -> mach_msg2_trap
    14  -[NBCommandBuffer waitUntilScheduled] -> __ulock_wait

The render server spends the bulk of every frame inside the one tunnel call that takes a hold ticket. The kernel's hold path is
lock-free atomics (`native_adreno_hold_call`, `NativeAdrenoPublish.cpp:2236`), and `run()` reaches it before taking any lock, so
the wait is either in XNU's user-client message path or in something this driver does before it answers. To tell those apart the
kernel now times the call from `externalMethod`'s entry to its return and prints it on `machdep.piano_gpu_tunnels`
(`; held n=… tot=… avg=… max=…` plus a per-ask `us`), `ad31f223`, to be read on `ul92-holdus`.
