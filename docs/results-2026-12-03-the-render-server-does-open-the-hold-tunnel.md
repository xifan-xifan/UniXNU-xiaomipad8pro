# The render server does open the hold tunnel, so the refusal is an answer and not a silence

`ul89-tunnel` (`633ef574…`, ESP written 18:28-18:36 by `esp-write-round -Tag ul89tunnel`: daily-args PASS, marker `b1d6cc5c…` read back, panel `mode: live 120 Hz`)
carries the tunnel-open name list, and it settles the branch that the eight-entry open ring could not:

    machdep.piano_gpu_tunnels: tunnel opens 6,WindowServer,sips,com.apple.dock.extr,ControlCenter,NotificationCenter,VTDecoderXPCService
    machdep.piano_gpu_hold:    display hold on: 6 tunnel connection(s), 0 outstanding, 0 tickets, 0 ends, fence target 0

**WindowServer opened the `0x4149` tunnel.** That kills the reading that the frontend never gets there in the render server, and it explains the file
notes too: the processes in that list except WindowServer each have a `/private/tmp/hold-<prog>.txt`, WindowServer has none and no open-failure fallback
either, so its notes are blocked by its sandbox while its `IOServiceOpen` clearly is not. The four rounds of frontend notes were blind in exactly the way
`docs/results-2026-12-03-the-render-server-maps-the-plugin-and-none-of-its-notes-ever-arrives.md` feared, and the third branch of
`docs/results-2026-12-03-the-open-ring-filled-before-login-so-the-tunnel-keeps-its-own-list.md` (render server absent from the accelerator) is wrong: it is
in the list, twice over the six connections.

What is left is one of two refusals, and both are in reach:

1. The ask never reaches the kernel. `available()` has to find a selector the sandbox admits before it can send `{magic 0x4e544e4c, method, payload}`, and
   the admitted set is decided per process by the sandbox filter (`io_filter_resolver` at the open, recorded in `NativeAdrenoOpenRecord.res`). The render
   server's policy is not the apps' policy, so the selector discovery can fail there alone.
2. The ask arrives and the kernel refuses. `run()` answers `NativeAdrenoDisplayHoldMethod` (`0x7200+10`) with `kIOReturnUnsupported` unless
   `native_adreno_hold_in_use()`, and with `kIOReturnBadArgument` unless `isRenderServer(caller)` - and `kRenderServer` is `WindowServer`, so that name test
   is not expected to fail; `native_adreno_hold_in_use()` is the live suspect.

The plugin caches whichever answer it gets for the life of the process (`available()` is a `static const bool`), which is why a single refusal looks like
silence forever after. Added here: `AGXDeviceUserClient::name_` is now filled for the tunnel-only opens (which never call `mount()`), and every
`0x7200+10` / `0x7200+11` that reaches `externalMethod` is kept with its sender and its `IOReturn` in `native_adreno_hold_asks`, printed by
`machdep.piano_gpu_tunnels` as `; asks n,proc/method=status`. Read on the next boot:

- `asks none` with WindowServer among the opens - the ask never reached the kernel, so the block is selector discovery in the render server's sandbox, and
  the fix belongs in the frontend's tunnel setup (or in the sandbox filter's admitted set), not in the hold logic.
- `asks 1,WindowServer/720a=e00002c8` (`kIOReturnUnsupported`) - `native_adreno_hold_in_use()` is false for the render server's asks, and the next question
  is what makes it false while `machdep.piano_gpu_hold` still says the hold is on.
- `asks 1,WindowServer/720a=e00002d1` (`kIOReturnBadArgument`) - the wire record is the wrong size, i.e. the frontend and this kernel disagree about the
  ticket's shape.
- `asks n` and `0 tickets` - the kernel granted nothing although it accepted the calls; that turns on `native_adreno_hold_call`'s own gate.

Not built, not run.