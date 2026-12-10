# A light page still presents about 13 frames a second with WindowServer on one core, and the network went silent fifteen minutes into a boot

Two things this round has to say that the route-closure write-up cannot, because they are about what is left after the route stays open.

## The cadence, measured against a content source that is not the Dock

`kill -9 Dock` is not an animation: the sampler watched twelve seconds of nothing. The first WebKit canvas page was wasteful by
accident (`canvas.width` assigned every frame throws the backing store away and rebuilds it), so it proved nothing either. The
light page (`/Users/Shared/anim2.html`, sizes the canvas on resize, twenty rectangles a frame, no allocation in the loop) holds
**224 direct hits in 18 s = 12.4 frames/s**, with WindowServer at 76-127 % of one core for the whole window and a WebContent
process at 15 %. The same page on the same boot gave the first animation source 213-224 hits per 18 s, so the two pages agree
and the panel is 120 Hz. `gop-shot` refuses to shoot during the window (`scanout kept changing; retry on a still frame`), which
is its own confirmation that the scanout is moving continuously.

The limiter is not the display path: `machdep.piano_dpu_direct_scanout` shows `off` at 0 through the window, `dpu-plan` added
nothing, the DPU latch costs about 1 ms, `copies=0`, and the fence counter gained 5 `late boost` waits in 40 s while the earlier
idle boot carried 105. The GPU presenter contributed nothing at all (`offered=0 gpu_frames=0 cpu_fallbacks=0`), so no frame went
out as a GPU-presenter surface. What is left is WindowServer itself: idle desktop reads 0.0 % CPU and 1 hit per 8 s, so the ~1
core cost is being paid by the frames, at roughly 60-80 ms of WindowServer CPU per presented frame. That is the same shape the
2026-12-02 note described (a saturating WindowServer pulling a 120 Hz panel down), and it is worse here. The reading that
decides where to spend the next change is a stack, not a percentage: the `sample WindowServer 3 5 /tmp/ws-light.txt` this sampler asked for produced no file at all (the run reported
`/tmp/ws-light.txt: No such file or directory`), so nothing exists yet for `tooling/native/windowserver-sample-summary.py`
to read, and getting a capture onto the board is the next step in this lane.

## The network of the cold3 boot went silent while the kernel kept running

`ul224-cold3` booted 03:19:20. `ssh` answered at 03:30:00 (the switch round flushed the store, `dirty=0`), and the round's
console trigger then failed for a tooling reason (fixed in `40db53f1`). By 03:36 the same address answered ICMP while TCP 2222
and 22 both timed out from the build Mac (`nc: ... Operation timed out`, and once `Host is down` from Windows), with the console
still printing that boot - `PianoWifi80211` summaries at 1,030 s, 9,981 MSI-X wakeups in 60 s, RX flowing, and the boot's uptime
rising. So the radio was alive and the TCP path was not. A console `reset` at 03:38:15 brought the boot back at 03:40 with
port 2222 accepting again, and the `disk3: device is not ready` lines came out with the restart echo rather than as a runtime
fault, so they belong to the teardown and not to this stall.

Recorded as an unexplained fault with its timestamps, not as a diagnosed one: the next occurrence is time-stamped by
`logs/ul224-net-probe.log` (an ICMP plus TCP-2222 probe every 55 s, which stops and says so after three misses in a row), and the
resident console keeps the matching kernel window. The one candidate already visible is that the stall followed the animation
window, during which WindowServer held 436 MB resident and about a core.

Not established by any of this: the cause of the 13 frames/s, and the cause of the stall. Both are open items in `TASK.md`.
