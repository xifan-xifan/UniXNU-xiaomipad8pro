# The render server maps the Metal plugin, and none of the hold notes it would write ever arrive

The acceptance chain on `ul87-nocensus` is green except the cadence row (`docs/results-2026-12-03-the-acceptance-chain-ran-green-on-the-set-that-ships-except-the-cadence-row.md`),
and the row's cause is already narrowed: with nothing to latch, CoreAnimation submits 120 frames a second through our own VBL arming, and what pulls the
desktop to 60 is the serial commit in the render server (55 % of `ws_main_thread` inside `-[NBCommandBuffer commitAndWaitUntilSubmitted]`,
`docs/results-2026-12-03-the-display-thread-waits-in-our-own-commit-and-nothing-on-the-dpu-side-is-late.md`). The fix would be the display hold, and four
frontend rounds (patches 0013-0017) have produced `machdep.piano_gpu_hold` sitting at zero tickets. This file records what the notes actually prove.

Read on the boot that ran the chain (boot 1796288938, plugin CDHash `11b97fe9`, the set that ships):

- `vmmap -w 158` (WindowServer) maps `/Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal` and its
  `libvulkan_freedreno.dylib`. The render server loads the plugin; that is not in doubt.
- `/private/tmp/hold-*.txt` exists for exactly nine processes: ControlCenter, CursorUIViewService, Finder, NotificationCenter, TextInputMenuAgent,
  TextInputSwitcher, `com.apple.dock.extra`, piano-frametime, piano-play-probe. Nine is also what `machdep.piano_gpu_hold` counts as tunnel connections,
  so the same nine processes are the tunnel clients.
- There is no `hold-WindowServer.txt` and no `hold-backboardd.txt`, and also no `/Users/Shared/hold-open-fail-WindowServer.txt` - the fallback the
  0017 patch added for a refused `/private/tmp`. The only open-failure files belong to piano-play-probe, with `errno 13`.

So the render server loads the image and writes nothing at all, in either direction. A process that cannot create a file in `/private/tmp` cannot create
one in `/Users/Shared` either, which is the state a seatbelt-sandboxed WindowServer is expected to be in, and 0017's canary (`loaded` written from a
constructor) cannot run to a sink that does not exist. **The absence of notes therefore does not show that the render server never reaches the hold; it
shows only that this particular sink cannot hear it.** Every "the render server never asks" reading of rounds 0013-0017 is unproven, and the four rounds
spent on frontend notes were blind, exactly as the 11:33 document feared.

The kernel is the one witness a sandbox cannot mute, and it already knows the answer: the accelerator's open path records the opening process's name and
open type in `native_adreno_open_log` (eight records, `NativeAdrenoPublish.cpp:297`), including the frontend's tunnel-only open `0x4149`. Nothing printed
that record, which is why nobody has read it. Added here: `native_adreno_open_line()` prints the ring as `name/type` pairs and
`machdep.piano_gpu_opens` exposes it.

What to read after the next boot that carries it, and what each answer means:

- `WindowServer/4149` present - the frontend does open the hold tunnel in the render server, so a gate inside `available()` after the open, or the kernel's
  answer to method `0x7200+10`, is what refuses the ticket; the next instrument goes on that answer.
- `WindowServer` present only under the plugin's own open type - the tunnel open never happens, which puts the block before `IOServiceOpen`:
  `gEncodeThread` (patch 0008) or the `isRenderServer()` name test (0014) is closing the gate for this process.
- `WindowServer` absent from the ring - the render server maps the bundle but never opens this accelerator; the desktop's commits go through some other
  service, and the hold design has to be rethought from the IOGPU side rather than from the frontend.

The ring holds eight opens and the boot does open the accelerator more than eight times, so the oldest entries are gone by login. That is enough for the
first three desktop processes only; if the verdict comes back "absent", the ring has to grow (or the render server's opens pinned) before the third branch
can be trusted.

Not built, not run: this change adds a formatter and a read-only sysctl and touches nothing on any hot path.