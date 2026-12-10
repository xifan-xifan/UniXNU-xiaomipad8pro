# The route answers off 197 times and takes the base the rest: what `dpu-off` actually was (2026-12-11)

`ul223-offterms.img` (`ca2fb08b5f1fc41ed26e0cba04db85540d7cfe01ea61cf2f466aa2a9ca24e02b`, kernel cache `kc-ul223.bin`
`fe44a4a8...`) is ul222's line with the PianoDpu kext rebuilt to name the term that answers a direct request with
`kPianoDpuFlipOff`, and to print what it counted on a line short enough to survive the 480-byte `note()` buffer. Written 02:31
through the fastboot door, `live args: MATCH`, desktop shot `source=flip`.

## 1. The line, from the first boot

    PianoDpu: direct: asks 1878, off cfg 0 state 0 smmu 0 closed 197 (state ready, smmu 1, failed 0, holds 0)

So over 70 s the display asked for a direct base 1,878 times, 197 were refused because the route was closed, and everything else
was answered. The state was ready and the SMMU on: the terms suspected from ul222's counters were not the terms speaking. The
closed-route answers are the `bad 8` holds, visible in the same capture:

    direct route closed by the producer verdict reading 0: hold 1, 5000 ms of cool-down before another base, 3 holds close it for the boot
    direct route closed by the producer verdict reading 0: hold 2, ...
    direct route reopened after 2 hold(s), 5028 ms on the boot framebuffer

Two holds in the first minutes, each costing the 5 s cool-down, and the route back after them. The earlier reading - `dpu-off`
1,162 against `fallbacks` 1,207 - is the display's own count of a *different* window than these 197, and the display's counter is
only incremented when its admission passed, so the remaining difference is asks the display never made. That is where the frame
shortage lives, not in the DPU.

## 2. What the DPU flip rate means for the owner's complaint

`flips: 1050 in the last 70 s` at latch mean 4,198 us, panel live at 120 Hz, `copies=0`. The panel is being flipped with the
WindowServer surface and nothing is copied by CPU, so the frames that arrive are cheap. What is missing is frames: at 15-27 flips a
second the panel is idle most of the time, which is what a Dock relaunch (11 frames in 12 s) and a fullscreen transition look like
from the outside. The next question is whose cadence that is - WindowServer's, the GPU fence (105 waits of 3 ms or more this boot),
or our swap-complete path - and it is measured, not guessed: `PianoDpu: direct` now says in one line per minute which side is quiet.

## 3. The successful bit holds, so a plain restart can no longer park the board

`slot-retry-count:a` read 3 before the ul223 flash, 3 after it, and 3 again after that boot, with `slot-successful:a: yes`. Before
this fix the count fell one per boot (6-5-4-3) and ABL parks at zero. The self-heal and cold-boot acceptance items can now run
without a host rescuing the board: `/sbin/shutdown -r now` at 02:18 came back by itself at 02:21 into a session (`/dev/console`
uid 501, Dock, Finder, Safari running, no SecurityAgent).
