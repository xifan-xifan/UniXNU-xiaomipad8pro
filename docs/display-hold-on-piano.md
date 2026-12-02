# A display hold for piano, so a commit can return before its submission

`docs/results-2026-12-03-the-display-thread-waits-in-our-own-commit-and-nothing-on-the-dpu-side-is-late.md` says what the render server's
display thread spends its time on: 55 % of `ws_main_thread` inside `-[NBCommandBuffer commitAndWaitUntilSubmitted]`, in
`encodeDrain()`, plus about 4.2 ms of GPU per submit behind it. This file works out what would have to exist for that wait to leave. It is a
design, not a result: nothing here has been built or run.

## What the DroidVM board already does

`out/turnip-a830/plugin/frontend.mm` has two shapes for a commit:

- the one piano takes (`:4404 waitUntilScheduled`): `encodeDrain()`, then `nmb_command_buffer_wait_scheduled`, then the scheduling handlers.
  `encodeDrain()` (`:3074`) hands the batch to the encode thread and waits on `EncodeThread::idle` until `done >= target`.
- the one the board's virtio GPU takes (`:4094 commitAndWaitUntilSubmitted`): `displayhold::take()`; with a ticket the commit returns at once
  and the buffer goes on `gDeferred`, so the *next* commit waits for the *previous* one's submission. One frame of GPU work overlaps the next
  frame's CoreAnimation work and no more than one frame gets ahead.

The kernel half is named in the comment at `:3084`: the swap made after a hold is not shown until the hold ends. The frontend talks to it
through the accelerator tunnel - `IOServiceMatching("IOAcceleratorES")`, `IOServiceOpen` type `0x4149`, then whichever of the 256 selectors the
sandbox admits, with a body of `{magic 0x4e544e4c, method, payload}` and method `0x7200+10` for the hold and `0x7200+11` for the surface list
(`surfacesync`, `:3148`). `displayhold::available()` (`:3104`) asks for a ticket and, when the kernel refuses, the process never asks again and
the NSLog line `native-metal: commits return before submission (display holds)` is absent - which is what this board shows.

## Why piano refuses today, and what it already has

`package/PianoA830/adreno830/NativeAdrenoPublish.cpp:1267` runs any tunnel call through `run(header[1], ...)`. piano implements

- `NativeAdrenoHandoffBase` 0x7000 .. 0x7005 (`NativeAdrenoPublish.h:575`), forwarded to `native_gop_handoff_call` with ops
  `WaitSwap = 2`, `CompleteSwap = 3`, `Band = 4`, `WaitSwap2 = 5` (`NativeAdrenoPublish.cpp:150`), and
- `NativeAdrenoExportMethod` 0x7100 (`:125`, handled at `:1182`).

Everything else, including 0x7200+10, falls through to the refusal, so `available()` fails at the ticket and not at the open or the probe.
`native_gop_handoff_call` itself is a weak stub on piano (`:100`) - `package/NativeGopDisplay` defines no `NGP_METHOD_*` and no
`native_gop_handoff_call` - so the hand-off protocol the DroidVM display driver speaks has no counterpart here. What piano's display driver
does have is the fence wait: it resolves `native-adreno-fences` from the GPU (`NativeGopDisplay.cpp:900`), reads a fence before latching
(`:2288`, `:2308`, `:2330`) and publishes the 120 Hz deadline contract (`:1134`, `gopfence::wait`, `machdep.native_gop_fence_deadline`). In
other words the swap already knows how to wait for the GPU; it waits for a fence, and a hold is a ticket that says "a swap taken now has GPU
work still to come".

## The shape to build

1. Kernel, GPU side. Answer `0x720a` (0x7200+10) in `run()`: a call with `ticket 0` mints one and returns it, a call with a ticket ends it.
   Keep a per-session counter of outstanding tickets and a monotonically increasing serial, so a swap can ask "were any tickets begun before
   this instant still open". Gate the op on a boot argument, so a kernel without it keeps refusing exactly as it does today.
2. Kernel, display side. Give the swap path one hook: before PianoDpu latches a swap, if the submitting session has an open ticket begun
   before the swap, wait for it the way the fence wait does - bounded by the frame deadline, with the same "cover the frame anyway" fallback
   the fence path already uses when a GPU work never retires. Reusing that budget matters: an unbounded wait here is a frozen panel.
One correction found while reading the call itself: the fence question the display asks today is
`callPlatformFunction("native-adreno-fences", false, uint32_t *submitted, uint32_t *retired)` (`PianoA830.cpp:1988`, answered at `:2199`, used at
`NativeGopDisplay.cpp:2288`), and it answers about a fence value the display already holds. It cannot express "wait for whatever gets submitted
after this swap", which is exactly what a hold needs, so the call needs a third answer or the hold op needs its own query. The API extension is
part of step 2 rather than an afterthought.
3. Frontend. Nothing new to write, only to permit: `displayhold::available()` must get a nonzero ticket. It logs the line above when it does,
   and `/private/var/ngpu/debug/no-display-hold` stays the per-boot off switch.
4. Both gates in one ESP: the boot argument for the kernel and the debug file for the process are both in the ESP we already build per round,
   so an A/B of the change is a `build-k273-esp.py --arg` away, and the plugin does not change at all.

## What would count as it working

`glass-rate-pair.ps1 -Tag pairN` on the two ESPs, same desktop, no browser, and the boot's console capture grepable for
`commits return before submission`. Expect three things at once, and distrust the change if they do not come together: `ws-wsh*.txt`'s
`commitAndWaitUntilSubmitted` subtree collapses from 605 of 1093 samples to a few, the DPU's `cadence N:` interval p50 moves from 16750 us
toward 8375 us, and `machdep.piano_gpu_busy`'s submit rate per displayed frame stays where it is (a deeper pipeline moves work, it does not
create GPU throughput). If the rate stays at 60 with the wait gone, the limit is the ~4.2 ms of GPU per submit at `lvl=2`, and the clock work
in the last section of the results file becomes the main line instead.
