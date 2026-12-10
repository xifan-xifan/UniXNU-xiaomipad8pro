# A window wired by the flip path was the term that kept the direct route closed for the boot

Measured on 2026-12-11 against `ul220-directreopen` (`28bc62fc...`, 13 h 49 m uptime) and `ul221-directflip`
(`8eecc206...`, 3 m uptime). Both sets run `k27-volgrp-ids=0` and the same ADT; the only difference is `92908704`.

## What ul220 said

The panel is not the limit: `intf1 counters frame` advanced 254 times in 2 s, so the links are serving about 127 Hz, and
`piano_dpu_idle_state` reads `hz=120 target=120`. `machdep.native_gop_cursor` read `swaps=210 moves=0 refused=205
route-bonded=204 flips=481393 lossless=481391 copies=204`, and `piano_dpu_direct_scanout` read `hits=2 fallbacks=481600
dpu-off=480825`. The console named the close (`direct route closed by the producer verdict reading 0`) and the term that kept
it closed (`direct route still closed by a window is still wired ... shown 0, pending -1`).

So every frame after the first hold went through the boot path, and the console flip rate was 481393 / 49740 s = 9.8/s.
That is what the owner felt as a pointer that lags behind the finger and as full-screen animation that stutters: the pointer
lane itself is fine (200 HID reports produced 200 `moves` and 0 copies), but nothing on the panel changed more than about
ten times a second.

Two things had to be true before the route could reopen, and only one of them was a verdict. `directBusy()` says a direct
round is still on the panel, which is a real term. `slots.shown >= 0` says a window is wired, and in flip mode the boot path
latches a window on every frame, so the term was true for the whole boot and the gate could never pass. `requestDirect()`
already treats a wired window as the previous base (`old = slots.shown`, evicted once the new base latches), and
`testDirectLeaseHandoff` has always asked for exactly that sequence.

## What ul221 says

`direct route reopened after 1 hold(s), 5027 ms on the boot framebuffer` appears in the boot console
(`logs/usb-console/ul221c-first-com.log:115594`), which ul220 never printed. Ten-second samples:

    ul220 (13 h 49 m)  hits=2      fallbacks=486163  dpu-off=480825  flips/s 9.8   copies=204
    ul221 (2 min)      hits=147    fallbacks=4123    dpu-off=1378    flips/s 57.7  copies=0
    ul221 (3 min)      hits=210    fallbacks=4362    dpu-plan=2528   dpu-fence=148 copies=0

`copies` and `cursor_forced` stay at 0 with a Finder window, Safari and the desktop widgets drawn, which is the difference
between the two sets in one number: no frame needed a CPU copy in the three minutes on ul221, against 204 copies and a
software cursor forced onto the panel on ul220.

## What is still gating, in the order the counters put them

1. `dpu-plan` (2528 of 4362 refusals by 3 min). The DPU answers `kPianoDpuFlipPlan` and neither note that requestDirect()
   prints for it (`refused by the swap shape`, `refused by the crossbar`) appears in the console, so the site that answers
   Plan is not the two that were instrumented. Find it before touching the plan logic.
2. `bad 8` (the producer verdict reading 0 after the flush). It closed the route six times in four minutes, each time for
   the whole 5 s cool-down. It now costs a stall instead of the boot, which is what the reopen gate was for, but the flush
   had already latched the base and `surfaceDirectProducer` is checked immediately before the flush and passes, so the term
   is a race with the producer rather than the panel speaking.
3. `slot-successful:a` was `no` with `slot-retry-count:a: 0`, so ABL refused the slot: a plain `fastboot reboot` parked in
   fastboot and every `fastboot boot` read `Failed to load/authenticate boot image: Load Error`, exactly the door described
   in `docs/results-2026-12-06-the-abl-door-closes-on-a-timer-reset-and-everything-behind-it-reads-load-error.md`. The ESP
   was written through the documented `-ViaFastboot` path instead of the maintenance image, and `fastboot flash esp` re-armed
   the retry count to 6 on the way. The un-run acceptance list still owes one cross-boot marker read-back: this round wrote
   its marker after the boot (`-FromAbl` skips the pre-marker phase), so Data persistence is not yet graded for ul221.
