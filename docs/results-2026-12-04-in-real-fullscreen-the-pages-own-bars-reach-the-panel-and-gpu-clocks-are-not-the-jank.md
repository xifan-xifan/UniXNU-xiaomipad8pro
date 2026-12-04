# 2026-12-04 21:0x in real fullscreen the page's own bars do reach the panel, and GPU clocks are not what makes the animation choppy

Follows `docs/results-2026-12-04-the-page-keeps-its-own-bars-over-the-clip-and-one-long-stream-survives-five-video-windows.md`. The owner's
report this evening was three symptoms from the same page (bilibili in Safari): the fullscreen transition is choppy, after a few
transitions the sound is gone, and the white controls (play, volume, fullscreen, wide) stay invisible until the pointer is over them,
with the glass effect suggested as the cause. Three readings, all taken off the panel and the wire rather than by reasoning.

## 1. In real fullscreen every treatment the repro page shows over the clip is on the panel, so the glass is not the cause

`tooling/native/piano-fs-loop.m` grew `-H`: enter real fullscreen once and stay there, so the burst is taken inside the state instead
of at the moment the window leaves it (the old toggle countdown stopped the harness the instant it entered, which is why the fourteen
`ul102pl10-*.png` shots were all the desktop). Rebuilt on `mac-lan` as `61a86d4ddd7f790b938093b7910cdbdc246b8f66523bfe5f75389186b4a03f7f`,
staged at `/Users/Shared/piano-fs-loop`, and `tooling/native/pulse-controls-check.ps1 -Fullscreen` ran it (`logs/ul102pl11-pulse.log`):

    shots: 14 read, 6 with the anchor lit, 8 with it dark
    white control (opaque)                 OK      6 of 6 on-phase shots show it
    translucent control (alpha .55)        OK      6 of 6 on-phase shots show it
    translucent control (alpha .55 + blur) OK      6 of 6 on-phase shots show it
    verdict: PASS - every control the page shows over the clip is on the panel

Opaque white reads (255, 255, 255) and both translucent treatments read (146, 11, 157), which is .55 magenta over the dark clip. So a
layer over video, in a window and in real fullscreen, arrives. What is still untested is the path bilibili actually takes: an HTML5
element fullscreen (its player container, not our window) plus its own hover-hide CSS. Reaching that without a hand needs
`piano-touch-inject=1`, because a pointer event we post ourselves never reaches WindowServer
(`docs/results-2026-12-04-the-flicker-is-a-state-and-a-posted-drag-never-reaches-windowserver.md`) and the injector is gated by a boot
argument (`package/PianoTouch/PianoTouch.cpp:248`), so it belongs to a diagnostic image and not to the daily set.

## 2. The sound after the churn starts and stops cleanly, and the leg can now tell a stop from this round

`tooling/native/fullscreen-leg.ps1` timed its own clock from after the launch call returned, and the launch blocked ~36 s, so the pass
that was supposed to watch the churn polled it after it was over. The start is now taken before the launch, the harness is detached with
the same `( ... & )` form the pulse leg uses, and the audio check grades a stop only when it follows a start from this round. With that
fixed, six real transitions with the bilibili play page loaded in our own window (`logs/ul102bili1-fsleg.log`) left the ledger at one
start and one stop, and a fresh stream started afterwards plays and stops normally:

    6,2,2542156,...   7,3,2544132,...

The dead-sound state the owner heard is therefore enterable and not left behind by six transitions; it is still unreproduced on command.
The pool numbers below are the standing candidate for what makes it enterable.

## 3. The GPU pool ratchets up while the fullscreen churn runs and gives most, not all, of it back

`logs/gpu-leak-ratchet.log`, six toggles on the local repro page, with `machdep.piano_gpu_paged` read before, at the end, and 60 s later:

    12:54:19 before      pool=895/1280M owned-unmapped=98M
    12:55:14 at the end  pool=1067/1280M owned-unmapped=155M
    12:56:15 60 s later  pool=936/1280M owned-unmapped=98M

The earlier bilibili round moved the same numbers 834 to 1140 during, 943 after. `machdep.piano_gpu_opens` shows the harness's opens
closing in pairs and WindowServer as the only live residency slot (resident 1.17 GB, peak 1.95 GB), and `fails` stayed 0, so the wall
that produced the 2026-11-30 flicker (`docs/results-2026-11-30-fullscreen-video-loops-three-frames-because-the-gpu-pool-is-full.md`) is
approached rather than hit: with the 16-window probe running beside ten toggles the pool peaked at 1048M and 1104M of 1280M. The floor
after each round is what a long Safari session would ratchet upward.

## 4. Running the GPU at its ceiling does not make the churn present faster, so `piano-gpu-boost` is not this fix

`machdep.piano_gpu_input_floor` is writable at run time (`package/PianoA830/board/PianoA830.cpp:1190`), which made the comparison
possible without a new image (`logs/gpu-floor-ab.log`, 60 s of `piano-frametime --fps 120 --seconds 60 --load 16` over ten toggles):

    floor 0   : 86.4 Hz p50/p99 8.33/26.88 ms missed=2016 offgrid=1496; 32680 ms GPU over 10428 submits = 3.13 ms each; pool peak 1048M
    floor 967 : 84.6 Hz p50/p99 8.33/22.45 ms missed=2120 offgrid=1485; 30291 ms GPU over 10331 submits = 2.93 ms each; pool peak 1104M

Between the arms the governor never left `lvl=2 mhz=222 why=demand` on its own - `skin_ok=1` and `cap_mhz=967`, so nothing thermal is
holding it; it simply is not asked for more, and a submission after the input hold decays back down. Raising the floor to the ceiling cut
per-submission GPU time by 6 % and changed the presented rate by less than the run-to-run spread. `out/persistent/ul103-gpuboost.img`
therefore stays unflashed: the animation is limited by the compositing path, as in
`docs/results-2026-12-02-the-desktop-composes-at-120-hz-and-only-a-saturating-windowserver-pulls-it-to-58.md`, not by its clock.
