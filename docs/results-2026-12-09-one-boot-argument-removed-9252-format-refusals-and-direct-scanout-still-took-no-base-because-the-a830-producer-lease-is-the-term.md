# One boot argument removed 9252 format refusals and direct scanout still took no base, because the A830 producer lease is the term

Measured 2026-12-09 on the tablet with `ul194-directcomp` (ESP `e4f7388d...`, KC `d1755c7b7ee2599e`, ADT `f090e5e3...`, tree `58a20733`),
against the `ul193-inject` boot of an hour earlier. Only one thing differs: `native-gop-direct-compression=2`, which lets the direct
path accept the base layer's configured compression type instead of demanding `compression == 0`
(`package/NativeGopDisplay/GopDirectScanout.h:162`, `package/NativeGopDisplay/NativeGopDisplay.cpp:4777`).

## What the argument did

| counter, `machdep.piano_dpu_direct_scanout` | ul193 (arg absent) | ul194 (arg = 2) |
|---|---|---|
| `hits` | 0 | 0 |
| `fallbacks` | 9965 | 4324 |
| `format` | 9252 | 0 |
| `layout` terms | 0 | 0 |
| `lease` | 0 | 4075 |
| `cursor` | 713 | 249 |

So the gate was real: every base the compositor offered was refused by the strict linear check, and the moment the check matches the
format the flip path actually accepts (`refused: format 0 ... size 0 stride 0` in PianoDpu, 5547 flips), the request walks to the next
gate and stops there. Nothing downstream of the layout check had ever been reached on this hardware.

## Where it stops now

`Reason::lease` comes from `leasedHandoff` when `native-adreno-display-lease` refuses
(`package/NativeGopDisplay/NativeGopDisplay.cpp:4825`, `package/PianoA830/adreno830/NativeAdrenoPublish.cpp:2953`). PianoA830 asks for a
whole-ring proof before it excludes the backing: `adrenodisplay::canAcquire` is `now.completed == now.issued && now.covers(target)`
(`package/PianoA830/adreno830/NativeAdrenoDisplayLease.h:11`), taken with the ring issue lock held, then the VM marks the imported BO
leased (`vm_->beginDisplayLease`) and `effective()` re-checks descriptor, unlock seed, producer epoch and fence coverage.

The desktop that is being refused is live-composited. Over the 374 s of this boot `machdep.piano_gpu_busy` counted 5779 submits in
9.50 s of busy time (2.5 %), so the ring drains between frames but is almost never drained at the instant the display worker asks, and
`machdep.native_gop_gpu_presenter` says `offered=0 gpu_frames=0 no_client=14`: no presenter client, so no detached static surface for a
lease to cover. The counters agree with the design note, which already says the lease is a whole-ring proof and that tablet
qualification of detached surfaces remains open (`docs/drivers/dpu-direct-scanout-design.md`).

## Decision

`native-gop-direct-compression` stays off by default. With `hits` still zero the argument changed no pixel on the panel, it only moved
the refusal from one term to the next, and leaving a relaxed safety gate armed for no measured gain is not worth it. The code and its
four host assertions stay (`package/NativeGopDisplay/tests/gop_direct_scanout_host.cpp:468`), and the host tests ran green inside this
KC build (`NativeGopDisplay vblank teardown host tests: 24041 checks, 0 failures`).

The pointer lag therefore stays where the morning note left it: the quiet cursor needs a live direct window, and a live direct window
needs the A830 to certify a producer against a desktop that redraws every frame. That is GPU-driver work (a per-allocation write proof,
as upstream Adreno740's `surfaceFenceProgress` does, rather than a whole-ring drain), not another display argument.

## Not measured

No visual check on ul194: `gop-shot` could not get a still frame (`scanout kept changing`), and the frame was not stable enough to
grade tearing or colour. The daily set went back on the same round (`ul195-daily`, ESP `4f26a13d...`), so nothing here was installed
for acceptance.
