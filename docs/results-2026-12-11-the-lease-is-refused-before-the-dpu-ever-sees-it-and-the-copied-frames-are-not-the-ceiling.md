# The lease is refused before the DPU ever sees it, and the copied frames are not the ceiling (2026-12-11, later the same morning)

This round supersedes the causal claim in
`docs/results-2026-12-11-the-compositor-is-metal-the-frames-are-lost-to-copies-and-the-lease-proof-toggle-changes-nothing.md`:
that file's measurements stand, its conclusion does not. It is marked at the top rather than rewritten.

## What was built and flashed

`ul227-fencewhy.img` (ESP `210b9d4275cbc29e...`, KC `cf92dac00a727679...`, head `0d111997`) is ul224 plus one thing: five new lease
terms so a held lease can say which of its conditions refused - `cur-identity`, `cur-retiring`, `cur-not-current`, `cur-no-fence`,
`cur-not-cover` (`package/PianoA830/adreno830/NativeAdrenoDisplayLease.h`, counted in `NativeAdrenoDisplayLease::effective()`), and
the sysctl row's buffer went 512 to 1024 because it was already truncating on ul224. `adreno_display_lease_host` passes. Written
unattended by `esp-write-round.ps1 -ViaFastboot` at 05:14: erase, 273.3 MiB span, ledger published; first boot graded -
`pre marker read back: b38fec78...`, `live args: MATCH`, panel live 120 Hz, slot retry 6. The five rows are published:
`sysctl machdep.piano_adreno_display_lease_terms` lists them.

## The measurement that changes the story

The same animation page, 25 s, one boot, counters before and after:

    hits+0 fallbacks+1414 lease+741 dpu-fence+0 dpu-stale+0     frames/s 56.6

Three things in that one line. `dpu-fence` is zero on this boot - the flip never reaches `effective()`, because the caller's lease
offer is itself refused (`lease` +741, and the lease's own `ring-not-drained` +740 moves with it). The five new terms are therefore
still all zero: they answer a question the frame path is not asking. And the panel took 56.6 frames/s with *every* frame copied,
against 30-44 frames/s on ul224 where some frames went direct. Copied frames are therefore not what caps the rate, and the
`dpu-fence` term was not either. `TASK.md` and the earlier file's headline both said otherwise.

Caveats kept honest: that 56.6 window had Finder at 86 % of a core (below), so it is not a clean animation measurement either, and
the flip counters count panel frames rather than page frames. What is solid is the direction: a boot with a dead direct route fed the
panel faster than a boot with a partly-live one.

## Two numbers that do look like the cost

`PianoDpu`'s periodic line, read from the kernel log over ssh (`log show --last 1m | grep NativeGopDisplay`):

    late boost: 607 MHz; since boot 5489 fence waits of 3000 us or more, 586 boosts begun, 11272 requests taken, 0 refused
    flips: ... latch mean 3295 us max 8537 us; 1452 maps mean 3807 us; 1452 cleans mean 14379 us ... vsync interrupts 114538 (live)

Half of the display requests wait three milliseconds or more on a GPU fence, and the count is cumulative over 11,272 requests taken.
Separately, kernel_task sits at 50-53 % of a core with nothing on screen, which no idle desktop should.

## Why Finder was at 86 % while a page animated

`sample Finder 6 2` during the animation (`logs/ul227-finder-sample.txt`, 95 of 180 samples on the main thread's hottest leaf) gives
the chain:

    CGSDatagramReadStream::mainQueueWakeup -> notify_datagram_handler -> dockClientNotificationProc -> DockCallback
      -> _NSCGSDockMessageReceive -> ... -> -[NSView layoutSubtreeIfNeeded] -> ... -> NodeGetPropertyAsData
        -> -[FIDSNode propertyAsData:async:options:error:]   95/180
          -> PaddedBacktrace -> SplitFrame -> std::regex_match -> backtrace_symbols -> NListSymbolTable::findClosestDefinedSymbol

A datagram from the Dock makes Finder relayout and re-read desktop-node properties, and the File Item Database answers each read by
capturing and symbolising a backtrace. Killing Safari ended it: the same `top` minutes later has no Finder row at all and kernel_task
alone at 53 %. So there is an idle-desktop cost that is ours to chase (what makes the Dock notify continuously) and the FIDS
backtrace logging is what makes it expensive. It is also the shape of the blank desktop plates, which is a separate known fault.

## Instruments worth keeping, and two traps found

- `tooling/native/assets/anim-page.html` now reports its own rate: every 2 s it shows `FPS n` and beacons `GET /f?r=&f=&t=`.
  The beacon only works when the page is served over `http://` - a `file://` page will not send it - and the LAN path itself is fine
  (the board's `curl` to the Mac's `python3 -m http.server 8099` answers `code=404`). Serve the page from the Mac to use it.
- `gop-shot` refuses a moving frame ("scanout kept changing; retry on a still frame"), so a screenshot cannot capture an animating
  page. Instrument the page instead of photographing it.
- `piano-frametime --fps 120 --seconds 60 --load 16` on this boot answers `capture invalid ... presented cadence unavailable`, where
  `artifacts/ARTIFACTS.md` records 119.900 Hz with p50/p95/p99 8.333 ms for the same tool at ul39. Getting that probe back is the
  cleanest way to measure the ceiling without a browser in the loop, so it is the next thing to fix or explain.
- `piano-frametime --seconds` is 60..600; 30 prints the usage and writes nothing.