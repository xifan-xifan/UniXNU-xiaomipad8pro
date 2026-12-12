# 2026-12-12 frame info is already on, the panel is still presenting while the Metal client starves, and Turnip is ours to patch

Three things this morning, all on `ul241-motion` (boot `1797037892`, console `piano`, nobody at the tablet), and the first one voids the
round that was planned.

## 1 The planned one-word experiment is void: the driver already reports every latch to CoreAnimation

`docs/results-2026-12-12-two-panel-counters-agree-the-low-flip-rate-is-demand-and-the-app-probe-never-gets-a-drawable.md` said
`native-gop-display-frame-info` defaults to 0 and is absent from the installed ADT, and made `=1` the next round. It is not off. The
default is in the code, not in the comment: `NativeGopDisplay::start_hardware` sets `unsigned frameInfo = 1` before it parses the boot
argument (`NativeGopDisplay.cpp:2240`), and the installed set says so on the log -

```
2026-12-12 08:47:00 (NativeGopDisplay) frame info: mode 1 phase 500 us send 1; since boot 6 schema queries, 3 masks (0 refused),
4285 swaps reported with their latch, 3720 without one (not flipped or send 0: nothing sent; 0 latched while send 0),
4285 packets, 0 send errors, 0 times that did not advance
```

with `machdep.native_gop_frame_info_send: 1` and `machdep.native_gop_frame_info_phase_us: 500` live. The mode comment at
`NativeGopDisplay.cpp:672` is what read as "default 0: off" and it contradicts the code; corrected in this commit so the next reader
does not spend a round on it. `gopframeinfo::enabled` (`GopFrameInfo.h:40`) needs `abi == 2`, internal, 120 Hz scanout and published
120 Hz, contract, flip mode, `fDefer == kDeferAlways` and no hardware pair, and all of those hold here - which is why mode 1 is on.

## 2 Where the probe actually stops, and what is *not* stopped

`piano-frametime` was started as a user LaunchAgent in `gui/501` (`/Users/Shared/probe-ft4.sh`, evidence `/Users/Shared/p14`,
`p15`, `p16`) instead of through `launchctl submit`, so the -6661 display-link refusal is out of the way: the process reaches
`NativeAdrenoMetal: piano-frametime: device Adreno (TM) 830` and then stops. `sample` over it, 38 samples -

* main thread: 28 of 38 inside `CA::Display::DisplayLink::dispatch_items`, of which **27 are in `-[Probe tick:] -> -[CAMetalLayer
  nextDrawable] -> CAMetalLayerPrivateNextDrawableLocked -> _dispatch_semaphore_wait_slow`** - the display link *is* firing, so this is
  not a missing tick;
* `metal2vulkan-queue-wait-0`: 36 of 38 in `vk_sync_timeline_wait -> darwin_sync_wait -> dw_wait_fence_locked_free -> mach_msg2_trap`,
  i.e. a Vulkan timeline fence that the kernel never answers;
* `metal2vulkan-handlers` and `piano-:traceq0` parked on their condition variables, nothing spinning.

The kernel agrees the GPU is not being fed: `PianoA830: row0 GPU SLP 30s w41 10ms p1` through the whole window, and `ft.err` ends at
the Turnip `fbflushall` info line after `TU: error: NativeAdreno: BO clear early (under the retire lock), from the default`.

Meanwhile the panel is not idle at all. Over the same 30 s the DPU flip ring went from 2191 records to 4031 (1,840 latched flips of a
new surface, `p50 gap 16.67 ms` between the records inside the burst) and `/usr/local/bin/gop-shot` refused to write a PNG with
`scanout kept changing; retry on a still frame`. So the GOP/DPU present path is delivering ~60 new surfaces a second while a Metal
client cannot get its fourth drawable. The starvation is between the Metal frontend and the GPU, not at the glass, and item 1 rules out
the presentation-time schema as the cause.

## 3 The Turnip driver and the Metal frontend are built here, so the encode-thread crash is patchable

`docs/results-2026-12-12-the-windowserver-crashes-all-land-on-the-metal-encode-thread.md` called the crash class "not patchable from
here" because the dylibs enter the build as pinned inputs. Half right: `tooling/metal/build-turnip-a830.sh` builds both
`libvulkan_freedreno` and the `AdrenoMetal` Metal bundle from source (`TURNIP_MESA_DIR`, `TURNIP_FRONTEND_DIR`, pins `MESA_PIN`,
`FRONTEND_PIN`, `ABI_PIN` at `build-turnip-a830.sh:24-28`), under a patch series that is ours -
`tooling/metal/turnip-a830/mesa/0001..0019`, including `0013-turnip-darwin-bo-clear-under-lock.patch`, which is the patch that prints
the `BO clear early (under the retire lock)` line quoted above. The tree is on the build host at `mac-lan:~/Codex/UniXNU-turnip`. So
`tu_cs_add_entries` / `tu_cs_alloc` / `_platform_memmove` on the encode thread, and the fence wait in `dw_wait_fence_locked_free`, are
both in code we can change; the session-heal reboot stays as the safety net, not as the answer.

## 4 Next

Bracket the client-side stall. `piano-frametime` ran and produced `work_ms` numbers on 2026-12-11 07:2x (`HANDOFF.md` that entry) on
the ul232/ul234-era sets, and it is dead on the ul238/ul239/ul241 motion-snapshot line. `out/persistent/ul237-flip0.img`
(`3ededa7b...`) is the last image before that line and needs no rebuild, so the round is `esp-write-round.ps1 -ESP ul237-flip0.img
-Expect 3ededa7b... -Tag ul242-bracket`: does `nextDrawable` return there. If it does, the regression is inside the motion-snapshot
and DpuFlip sound/quiet changes and the diff is small enough to read; if it does not, the probe's environment changed and the ring and
the DPU cadence sampler stay the only instruments.
