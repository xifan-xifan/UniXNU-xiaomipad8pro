# 2026-12-03 01:10 the compositor's core goes into wrapping the display's own IOSurface, and half of it is blocked on the defer lock

The owner's complaint is "太卡" and the two named symptoms are Safari fullscreen transitions and the desktop in general. The measurement
that used to be quoted (docs/results-2026-12-02-the-desktop-composes-at-120-hz-and-only-a-saturating-windowserver-pulls-it-to-58.md)
said "WindowServer burns a core while a page presents" and stopped at the percentage. A `sample` capture says where the core goes, and it
is not CoreAnimation's blend math.

## How it was taken, so it can be taken again

`tooling/native/windowserver-hotpath.ps1 -Tag wsh1` stages a silent canvas page (`tooling/native/assets/piano-anim.html`, no audio, so it
is legal in the owner's quiet hours), opens it, runs `/Users/Shared/piano-frametime` for the same window and runs
`sample WindowServer 20` inside it. Board: install set `ul69-raw` (ESP `95763381…`, `boot_a` `df6d5a18…`), boot 00:54:11, panel
`mode: live 120 Hz` with `intf1`/`intf2` counting 119.93 Hz. Capture: `logs/ws-samples/ws-wsh1.txt` (1,723 lines, 797 samples).
System output was muted for the whole window (`osascript … output muted true`) and restored afterwards.

WindowServer CPU 105.6 % before the sample, 99.1 % after, and the compositor's cadence in that state is the FAIL the daily checks
recorded at 00:58:33: **59.98 Hz, p50 14.55 ms, 3598 of 3598 intervals off the vsync grid, 3601 missed vsyncs** - while the panel itself
scans at 119.93 Hz. Same install set, same probe, 00:00 run read 118.67 Hz with 4 off grid: the 120 Hz state is not stable, and the 58 Hz
state is reproducible with a page presenting.

## Where the samples are (Thread_589 `ws_main_thread`, 797 samples)

```
 778 run_timer_pass (SkyLight)
 389   update_display_callback +844  -> CADeferLockAcquire -> _pthread_mutex_firstfit_lock_slow -> __psynch_mutexwait
 387   update_display_callback +2572 -> CGXUpdateDisplay -> WS::Updater::UpdateDisplays -> SLCADisplay::render_update
 274     -> CompositorMetal::CompositeLayersToDestination -> MetalCompositeLayer -> CARenderOGLRenderDisplayWithOptions
 270       -> CA::OGL::render -> render_layers / ImagingNode::render / LayerNode::apply (recursive, layer tree depth >= 8)
 270         -> CA::OGL::MetalContext::update_surface(MetalImage*, CA::Render::Surface*, ...)
 268           -> -[NBDevice newTextureWithDescriptor:iosurface:plane:]  (in NativeAdrenoMetal)
 210             -> surfaceBuffer(__IOSurface*, void*, unsigned long, …)  -> nmb_buffer_new_no_copy_releasing
 180               -> native_metal_bridge::objects::no_copy -> metal2vulkan_runtime::buffer_descriptor …
 180                 -> import_pointer -> allocate_memory -> tu_AllocateMemory -> tu_bo_init_host -> darwin_bo_init_host
 134                   -> dw_call -> IOConnectCallStructMethod  (in IOKit)
```

Two numbers carry the finding:

- **49 % of the display thread is `__psynch_mutexwait` inside `CADeferLockAcquire`.** The display timer fires and the first thing it does is
  block until the render leg releases the defer lock. So the cadence is not limited by how much math WindowServer does; it is limited by how
  long one update round trip takes, with no overlap between frames. That is the structural half of 58 Hz, and it is why a deeper pipeline
  (or a shorter round trip) is worth more than any clock.
- **34 % is `newTextureWithDescriptor:iosurface:` and 17 % of the whole core is inside the Turnip host import**
  (`tu_AllocateMemory` -> `darwin_bo_init_host` -> `dw_call` -> `IOConnectCallStructMethod`). At ~58 presented frames/s over the 20 s window
  the 4.5 s spent there is 3-4 ms per frame if the import happens once per frame, 2 ms if once per two frames. Either way the per-frame cost
  of "this IOSurface is now a texture" is a driver round trip, not a lookup.

## The import already has a cache, so the next number to get is the miss rate

`NativeBridgeMetalFrontend.mm:1176` (`surfaceBuffer`) keys its import table on `{IOSurfaceGetID(surface), base, bytes}` under
`gSurfaceImportLock`, keeps the import while the surface is alive (`holdImport`, and `pruneHeldImports` only drops an association whose
surface retain count has fallen to ours), and counts misses in `gSurfaceImportsMade` (`:1071`, printed as
`N no-copy … surface released/made` in the frontend's stats dump). The counters are the measurement that decides the fix:

- misses about one per presented frame => the cache is being defeated (a key that moves, or a reclaim that fires), and the fix is in the
  frontend's key/prune policy;
- misses rare but each import still costs milliseconds => the cost is the import itself, and the fix is in Turnip's host-import path
  (`darwin_bo_init_host` doing a `dw_call` per import, i.e. batch it or keep a pool).

Getting that number needs the dump, and neither route tried reached it: the frontend's `GLOG` lines are not on the serial console
(`logs/usb-console/wsh1-com.log`: 0 `texture-log` lines) and not in the unified log (`log show --last 6m --info --debug | grep -c texture-log`
=> 0, and a 25 s `log stream` while the page presented => 0), even though `/private/var/ngpu/debug/texture-log` existed before the 01:06
reboot that `gLogTextures` reads at startup. That routing question is the next thing to solve, not the perf fix.

## What is already ruled out

- The GPU's throughput: it sat at level 3 (342 MHz, `why=demand`, cap 1050) during the saturated window, and the earlier four-hop reading
  put 16.9 ms in the fence hop with 0 late sleeps - consistent with work waiting to be submitted rather than the GPU being slow.
- The panel and the DPU: both links scan at 119.93 Hz, `mode: live 120 Hz`, the clean check costs 102 ms per 1,000 s of shown frames.
- The controller/console: the sample is WindowServer's own threads; no driver interrupt path appears in the hot branch.

