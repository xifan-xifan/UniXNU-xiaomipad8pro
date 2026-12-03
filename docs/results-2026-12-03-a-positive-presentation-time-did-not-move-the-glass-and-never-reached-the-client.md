# 2026-12-03 - a positive presentation time did not move the glass, and never reached the client

The ul85-kctime round is the first board run of fba90903: the ESP carries the kernel collection built from
`fba90903`'s `NativeGopDisplay.cpp` and nothing else changed. `out/persistent/ul85-kctime.img`
`b6affdc7c2c16c9a0651b3b321c51d8d22315c96f00c377e314bff5fa8010c98`, base `out/persistent/ul84-nocontract.img`
`c5d688bdb9dbc865eb3afd8061879dc7dbbf0d93b4e549ce06aa1ea51f2aa299`; of the ESP's files only
`EFI/UniXNU/Payloads/kernel.macho` (`70e4ea69` to `7990bc4b`) and the `unixnu.toml` header comment differ, so the
ADT, the seed, the trust cache and the 700-byte boot line are byte for byte the installed set's. The store is still
`linux_data` LBA 117735999 bound, seed `b2583ea517732505`. `tooling/native/esp-write-round.ps1 -Tag ul85kctime`
wrote it without a key press; `logs/ul85kctime-flash.log`.

## What the board said

* `piano-frametime --fps 120 --seconds 60 --load 0` and `--load 16` agree: 3596 display-link callbacks in 60 s,
  `zero_presented_time` 3595 of 3596, `presented_s` null on every frame, target cadence 59.92-59.98 Hz.
* PianoDpu's own counter moved 4514 to 8334 latches over the same window: the glass is still latching about 58 a second.
* The DPU still scans at 119.97 Hz (`intf1`/`intf2` frame counters over 9.2 s), so the panel is not the limit.
* Everything else on `tooling/native/daily-checks.ps1 -Tag ul85` passed: touch stage 7 with the carried finger verdict,
  the Data store bound and error-free, single-frame decode, Wi-Fi, boot guard, class A policy, GPU DVFS 222 to 525 MHz.
  The cadence leg is the only FAIL: 59.96 Hz with WindowServer at 0.6 % CPU.

## What this rules out

`program_hardware_gated` writing `now` into the family's swap-info slot at +264 (and `notify_swap_done_gated` putting
that same word into the blob's word 0) changed nothing a client can see. Either the family does not call
`notify_swap_done_gated` for these swaps - its first statement returns `kIOReturnUnsupported` whenever the swap carries
`kSwapDropReasons` - or the clients' `IOMFBNotifyRequest` mask never asks for word 0, so the value is dropped by
`do_swap_info_notify_gated`. Guessing between those two needs counters, not another blind write: the next round publishes
the number of notify calls, the number of drop-reason returns with the reason bits, the OR of the client masks and the
last time written, as an `ioreg` property rather than over the serial console.

A `--load` sweep is also out: 16 render passes per frame and none produce the same 60 Hz, so the serialisation is not
the test client's GPU work.