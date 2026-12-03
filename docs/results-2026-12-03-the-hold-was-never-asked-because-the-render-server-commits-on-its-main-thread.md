# The hold was never asked: the render server commits on its own main thread

2026-12-03 19:30 (+08). Installed set `ul90-asks.img` (sha256 `9ce7f897dcc7ad51d9b366419fc1b7f88d3d9659eef1597cac8249e1aace9232`),
boot 1796296043, written 18:58-19:08 by `tooling/native/esp-write-round.ps1 -Tag ul90asks`: daily-args PASS,
touch-flip 2 as measured good, pre marker `17594ffc4604f0c4a26469b9fa5f7f1e` written before the swap and read back after the
first boot on the new ESP. Panel still `mode: live 120 Hz`.

## What the ask ring says

`machdep.piano_gpu_tunnels` after a whole boot:

    tunnel opens 6,WindowServer,sips,com.apple.dock.extr,ControlCenter,NotificationCenter,VTDecoderXPCService;
    asks 6,WindowServer/720b=e00002c7,... (six of them, all 0x720b, all the same status)

- `0xe00002c7` is `kIOReturnUnsupported` (IOReturn.h: NotPrivileged is 0x2c1, Unsupported 0x2c7), not a privilege refusal.
- `0x7200+11` is surfacesync's method; this kernel implements only `NativeAdrenoDisplayHoldMethod` (0x7200+10), so every
  process asks once, is told unsupported, and stops - which is exactly the six asks from six processes. That channel is dead
  on this board and costs a refused round trip per process, not per commit.
- There is no `0x720a` ask at all, and `machdep.piano_gpu_hold` still counts 0 tickets. So the render server never got as far as
  asking for a hold: `displayhold::available()` closed a gate before its first `call(0)`, and the kernel could not have answered.

## Why the gate closed

The hook that 0016 added runs only on a display thread:

    if(!holdTicket && !onEncodeQueue() && displayhold::displayThread() && (isRenderServer() || !strcmp(getprogname(),"WindowServer")))

`displayThread()` is `!strncmp(name, "com.apple.coreanimation.display.", 32)`, cached per thread. WindowServer does have such a
thread, but it is not the one that commits. `sample 158 8` over a window animation:

    24:    276 Thread_590: ws_main_thread
    39:    ... 65 -[NBCommandBuffer commitAndWaitUntilSubmitted]  (in NativeAdrenoMetal)
    40:    ... 59 -[NBCommandBuffer waitUntilScheduled] -> encodeDrain()
    1097:    276 Thread_987: com.apple.coreanimation.display.external-0   (no NBCommandBuffer frame)

Every commit in the sample belongs to `ws_main_thread`; the CA display thread shows none. In the render server CoreAnimation
presents from the main thread, so `displayThread()` is false there, the hook body never runs, and neither the hold ask nor
0017's `first commit thread` note is ever reached. The same sample has 59 of 67 main-thread samples parked in
`waitUntilScheduled` -> `encodeDrain()`: the render server waits for its own submission every frame, which is the 59.98 Hz
the cadence row measures on a panel running 120 Hz timing.

The missing note file is not evidence of a dead image: WindowServer maps the same
`/Library/GPUBundles/NativeAdrenoMetal.bundle` as the clients that do write notes (verified with `vmmap -w`), and its sandbox
refuses both `/private/tmp/hold-*.txt` and the `/Users/Shared/hold-open-fail-*.txt` fallback, so the sink - not the code path -
was blind.

## Next

Frontend patch 0018: count `ws_main_thread` as a display thread, and let `holdNote` fall through to
`confstr(_CS_DARWIN_USER_TEMP_DIR)` and `/private/var/tmp` so the render server's gate and ticket notes land somewhere root can
read. It ships the way docs/data-store.md path (a) says: `tooling/k273/recipes/metal-bundle-update.sh` for an ESP whose only
change is the trust cache, then `tooling/native/metal-bundle-swap.ps1` for the bundle itself.
