# 2026-12-03 - no client asks for swap info, so the presentation time has nowhere to go

`out/persistent/ul86-swapblob.img` `7d04b9586a9bcc49a1b1a04ac53e62156c912e481672d18f331c61a1cd4f54fe` (base `ul85-kctime.img`
`b6affdc7…`, again only `kernel.macho` and the `unixnu.toml` comment differ; kernel collection
`42c4e907cfdfb568faa18191a03d0fa37a8f07ce18245b2b45edb145426c9999`) is the first set that can see its own swap-info path:
`notify_swap_done_gated` counts its calls and the drop-reason returns, `do_swap_info_notify_gated` counts the per-request
packings and ORs the masks, and the six values go out as `ioreg` properties once a second.

After a 60 s `piano-frametime --fps 120 --seconds 60 --load 0` on a desktop that latched 946 to 4777 times:

| property | value | reading |
|---|---|---|
| `piano-si-calls` | 4767 | the family calls us once per completed swap, essentially one per latch |
| `piano-si-dropped` | 0 | nothing was refused for `kSwapDropReasons`; the early return is not the gate |
| `piano-si-time` | 8495661906 | a positive presentation time is in the dispatched blob and in the family's own buffer |
| `piano-si-notifies` | 0 | `do_swap_info_notify_gated` never runs |
| `piano-si-mask` | 0 | no `IOMFBNotifyRequest` was ever seen, so no client registered for swap info |

So the IOMobileFramebuffer swap-info route has no subscriber on this line: we notify into an empty list. That closes the
possibility that the 58 Hz at the glass is a compositor waiting for a presentation time - it never asks for one, and it
keeps committing at one swap per 16.7 ms anyway. What the drivers can see is that WindowServer hands the next swap to us
8.75 ms after the previous latch (`docs/results-2026-12-03-two-clients-still-latch-58-a-second-and-each-frame-arrives-just-after-the-midpoint.md`)
while the panel period is 8.33 ms, and that two clients together do not raise the total above 57.7 latches a second.
Sustained 120 Hz would need CoreAnimation to keep a second frame in flight, and that is not gated on anything this
driver can publish: the only client-visible channel we have is swap info, and it is unused.

The 120 Hz cadence leg in `tooling/native/daily-checks.ps1` therefore stays FAIL, and it is now failing for a named reason
rather than an unexplained one. The counters stay in the driver: they are six property writes a second and they are the only
instrument that can see this path from userspace.