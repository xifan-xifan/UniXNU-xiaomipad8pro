# 2026-12-03 05:10 the display thread waits in our own commit, and nothing on the DPU side is late

Three readings in one boot, on the cadence set (`ul73-cadence` ESP `7997db08882e60149beb1122faf8b08fc3ffdf00342465e5f1bd79f8b25d3a86`,
`boot_a` untouched `df6d5a18...`, store still `linux_data` LBA 117735999 bound to seed `b2583ea517732505`). The build failure recorded in
`HANDOFF.md` as a suspected duplicate `--arg` was not that: `out/recipe-ul73.log` says the store window for the seed is
`data-store-lba=117998394`, which is `common.py`'s default `DATA_LAST` 124552186 rather than this unit's 124289791 - the recipe ran without
`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json`. With the profile exported the build takes 15 s and the binding checks pass,
so the installed store has not moved an inch.

## The DPU is fed on a 60 Hz metronome and is not the limiter

`piano-dpu-cadence=10` while `/Users/Shared/piano-frametime` presents (`logs/pair5-pair.log`, one window, no browser running):

```
cadence 28: 10008 ms: 599 flips (59.8/s), 0 again, 0 gaps; iv n 599 p50 16750 p95 16750 p99 16750 max 41670 mean 16708 us
cadence 28 cpu: clean p50 250 p95 250; latch p50 3500 p95 4000; work p50 250 p95 250 p99 250; arrive p50 13250 p95 13750 p99 14250 us
```

The interval between two latched flips of a new surface is 16.75 ms with p50 = p95 = p99, which is a schedule, not contention. Everything the
driver itself spends is single-digit microseconds (`clean` 250 us, `work` 250 us) plus the 3.5 ms latch wait that is inside the period. The
panel still scans at 119.97 Hz and `get_timing_attributes_gated` answers 120 Hz (`min = max 0x2222222`), and `piano-frametime` counts
`display_link_callbacks` 3597 in 60 s: 60.0/s. **The 60 Hz is made above the driver, by whatever paces the compositor's commit.**

## The 28 Hz run was a leftover WebKit, and it is worth naming

`pair4` at 04:24 measured 27.91 Hz with WindowServer at 120 % *before* the probe started. `ps` said why:

```
451.1  1520 com.apple.WebKit.GPU
119.5   158  WindowServer
```

Two Safari tabs from the owner's earlier Bilibili session were still open and WebKit's GPU process was burning 4.5 cores at an idle page.
Quitting Safari took WindowServer to 0.6 % and the same probe to 58-60 Hz. A desktop that "feels stuck" can therefore be a wedged web
process rather than the compositor, and `daily-checks` should refuse to grade the cadence while a WebContent/WebKit.GPU of that size exists.

## Without a browser the compositor's core is waiting inside `NativeAdrenoMetal`, not drawing

`tooling/native/windowserver-hotpath.ps1 -Tag wsh5 -Seconds 45 -Keep` (probe only, no Safari; `logs/ws-samples/ws-wsh5.txt`, 1093 samples).
Of `Thread_589 ws_main_thread`:

```
 867 CGXRunOneServicesPass -> post_port_data -> run_timer_pass -> update_display_callback -> CGXUpdateDisplay
 775  WS::Updater::UpdateDisplays
 608   SLCADisplay::render_update -> MetalContext::EndUpdate -> MetalContext::Flush
 605    -[NBCommandBuffer commitAndWaitUntilSubmitted]
 581     -[NBCommandBuffer waitUntilScheduled] -> encodeDrain() -> condition_variable::wait -> __psynch_mutexwait/__psynch_cvwait
 155   MetalContext::CompositeLayersToDestination (the actual compositing)
```

55 % of the display thread is inside **our** frontend: `waitUntilScheduled` calls `encodeDrain()` (`out/turnip-a830/plugin/frontend.mm:4404`
and `:3074`), which hands the batch to the encode thread and then waits on `EncodeThread::idle` until that thread has translated every call.
The encode thread is nearly idle in the same capture, so the wait is a handshake (the last section puts the rest of the period on the GPU), and because the display thread does nothing else while it
waits, one frame's encode and the next frame's composite never overlap. The leaf totals say the same thing across the process: 526 samples in
`__psynch_mutexwait` and 272 in `IOConnectCallStructMethod`.

This also corrects the attribution in
`docs/results-2026-12-03-the-compositor-s-core-goes-into-wrapping-the-display-s-iosurface.md` for the no-browser case: with Safari open,
`-[NBDevice newTextureWithDescriptor:iosurface:plane:]` was 34 % of the thread and the Turnip host import 17 %; without a browser
`newTextureWithDescriptor` is **27 samples of 1093 (2.5 %)**. The host-import round trip is WebKit's cost, not the desktop's. The import cache
is not being defeated; it was being asked to import web-page surfaces every frame.

## Why the frontend waits at all, and what is missing on piano

`frontend.mm:4094 commitAndWaitUntilSubmitted` has a path that returns before submission: `displayhold::take()`. It is the DroidVM board's
virtio-GPU display hold, and it is what makes the same code run at 90/120 fps there ("with a hold the commit returns at once: it takes a hold,
which the kernel's display waits for before the swap made after it is shown"). The hold is negotiated over the accelerator tunnel
(`magic 0x4e544e4c`, method `0x7200+10`) and `available()` gives up quietly when the kernel refuses the op. piano's kernel implements only
`NativeAdrenoExportMethod = 0x7100` (`package/PianoA830/adreno830/NativeAdrenoPublish.cpp:125`, dispatched at `:1182` and `:1279`), so the
+10 hold and the +11 surface-sync ops are refused, `available()` returns false, and the NSLog line
`native-metal: commits return before submission (display holds)` never appears - `log show --last 3h` finds 0 of it on this boot.

The display side already has the other half: `NativeGopDisplay` resolves `native-adreno-fences` from the GPU (`fGpuFences`, `:900`), waits a
fence before latching (`gopfence::wait`, `:2288`, `:2308`) and publishes the 120 Hz deadline contract (`machdep.native_gop_fence_deadline`,
currently 0 = legacy poll). A piano hold therefore does not need a new display mechanism; it needs the GPU to answer `0x7200+10` with a
ticket whose end the swap path already knows how to wait for. `docs/display-hold-on-piano.md` works that out.

## Not done, and what each item needs

- The hold itself (kernel op + swap gating + frontend enable), then the paired rate reading again with `glass-rate-pair.ps1`.
- `windowserver-hotpath.ps1` now prints `glass shown` instead of the mislabelled `latched` (`82b3fe92`), so the probe and `glass-rate-pair` agree.
- Audio and continuous-playback legs are still owed and are quiet-hours blocked (owner 09:00-22:00). Nothing in this section made a sound.
- The acceptance chain still has to run on the final install set; this boot proves the round itself (marker `37006fcd044324d24d399c4fe8531e08`
  written before the ESP write, identical md5 after the first boot on the new ESP) and slot counters survived unchanged
  (`slot-retry-count:a` 5, `slot-successful:a` yes before and after).

## The arithmetic that the two threads do not settle on their own

The same capture says the encode thread is **not** the busy party: of its 1086 samples, 874 are in its own
`condition_variable::wait` and only 212 do work (`EncodeBatch::add<...drawIndexedPrimitives...>` 115 of them, then
`nmb_render_draw_indexed` -> `metal2vulkan_runtime::render::RenderLowering::draw` -> `tu_CmdDrawIndexed`). So one frame's translation is a few
milliseconds at most, and the display thread still waits a full period for it. `machdep.piano_gpu_busy` over one 68.3 s window of the same
probe (`pair7`, glass 58.22 Hz) closes the loop on where the period goes:

```
before: busy_us 137446687  submits 27711  bursts 365
after : busy_us 169592210  submits 35362  bursts 367
```

**7651 submits in 68.3 s = 112 command buffers a second, and 32.1 s of GPU busy time = 47 % of the window.** That is ~4.2 ms of GPU per submit
at `lvl=2 mhz=222`, two submits per presented frame: about 8.4 ms of GPU for every frame the glass takes. The compositor's serialized round
trip and the GPU's own work are the same order, which is why neither a deeper pipeline nor a clock change alone has moved the number, and why
`piano-frametime`'s display link reports exactly what the glass took (60.0/s) rather than what `--fps 120` asked for.

Two follow-ups follow from this, and both are cheap to test. `machdep.piano_gpu_input_floor=900` did nothing (`lvl=2 mhz=222` before, during
and after `pair6`, rate unchanged at 58.22 Hz): the boost path needs `piano-gpu-boost=1` on the command line, without which `gpuBoost()`
returns `kIOReturnUnsupported` (`package/PianoA830/board/PianoA830.cpp:1215`), and the DCVS itself stayed at `want=2` while `bursts` advanced
by 2 in 68 s of 112 submits/s - the burst detector that would raise the clock never fires for this workload, even though
`cap_mhz=832-900` is available and one heavier window (`wsh5`) did take the GPU to `lvl=11 mhz=900`. So the two named experiments are: raise
the floor (`piano-gpu-boost=1` plus the input floor) and see whether 4.2 ms per submit becomes 1.2 ms and 58 Hz with it; and count the GPU work
per composite, because two submits per displayed frame is itself a question.

## The clock is not the limiter either, and the update loop is already running at 120

`machdep.piano_gpu_input_floor` is a DCVS input floor held 80 ms after each submission (`PianoA830.cpp:1189`), so it does apply without
`piano-gpu-boost`; the earlier "no effect" reading was taken after the probe had ended and the hold had lapsed. Read *during* `pair8` with the
floor at 900: `lvl=11 mhz=900`, then `lvl=10 mhz=832`, against `lvl=2 mhz=222` in `pair6` and `pair7`. The cadence did not move:

| set | floor | GPU during the probe | compositor target | glass shown |
| --- | --- | --- | --- | --- |
| `pair6` | 0 | `lvl=2 mhz=222` after | 59.94 Hz | 58.22 Hz |
| `pair7` | 0 | `lvl=2 mhz=222`, 112 submits/s, 47 % busy | 59.94 Hz | 58.22 Hz |
| `pair8` | 900 | `lvl=11 mhz=900` and `lvl=10 mhz=832` while measuring | 60.00 Hz | 58.18 Hz |

Four times the clock, the same 58 Hz: the ~4.2 ms of GPU per submit at the floor is not what the display thread is waiting for. The floor was
written back to 0 after the run.

What the DPU says about the same window is the other half of the picture. `pair8`: 3840 presentations *plus 3840 refreshes skipped as
unchanged* in 66 s = **116 refresh ticks a second at the glass**, of which the compositor handed something new on 58 of them. So the update
loop is not running at 60 - it runs at the panel rate and CoreAnimation renders on alternate ticks. And the publication is not what limits it:
`piano-frametime --list-displays` on this boot reports `native_gop.display_min_refresh_interval_raw` 35791394, which is 0x2222222 in 32.32 =
8.333 ms = 120 Hz, with `timing_id` 1000 and the panel's own product name (the CG identity is `vendor 25001 product 34640`, `builtin 0`,
`panel_match_available 1`).

So the three candidates that the numbers could still be are now: the serialized commit handshake (55 % of `ws_main_thread`, and the encode
thread spends 80 % of its own samples asleep, so the wait is latency rather than CPU), CoreAnimation choosing to render every other tick, or
two command buffers per rendered frame for a reason worth naming. The first is the one with a design already written
(`docs/display-hold-on-piano.md`), and it is the one that removes a round trip from the critical path instead of making the round trip cheaper -
which is exactly what the clock test just showed does not help.
