# The page asks for 0.8 white with no backdrop-filter, and our own fail-safe mute never lets go

Two open complaints from the owner's bilibili session of 2026-12-04: the player's white controls (volume, settings, fullscreen,
wide) are invisible until the pointer is moved onto them, with the glass effect offered as the suspect; and the sound dies after a
few fullscreen transitions, which the owner notes is a symptom this project has already fixed once. Both legs that answer them on
the panel are built and wired into `tooling/native/overnight-suite.ps1` (`-Ramp` for the alpha, the fullscreen leg and the element
round for the sound), but the tablet is parked with a hard hang, so nothing below was measured on it. Everything in section 1 was
measured on the build Mac, which is the same WebKit with a compositor nobody doubts, and that is exactly why it is worth taking:
it says what the page demands, independently of how our display path chooses to deliver it.

## 1. What bilibili actually asks for, read out of the page

`tooling/native/piano-fs-loop.m` already carries `-w <page>` and `-E <js>` (evaluate and print), so a style probe is a run, not a
new program. `tooling/native/assets/toolbar-style-probe.js` walks `[class*=bpx-player-ctrl]` and prints computed opacity, colour,
fill, background, backdrop-filter, mask, blend mode and the rect; it ran twice in one window at 11 s and 25 s on
`https://www.bilibili.com/video/BV1GJ411x7h7/` (`/tmp/probe-bar3.log` on the build Mac, DPR 2, 668x422 player):

    C1 DIV.bpx-player-ctrl-btn bpx-player-ctrl-play op=1 vis=visible col=rgba(255, 255, 255, 0.8) fill=rgb(255, 255, 255)
       bg=rgba(0, 0, 0, 0) bf=none mask=none blend=normal rect=38,501 36x22
    C4 DIV.bpx-player-ctrl-time-label  ... same: op=1 col=rgba(255, 255, 255, 0.8) fill=rgb(255, 255, 255) bf=none
    C0 DIV.bpx-player-control-mask op=1 vis=visible bg=rgba(0, 0, 0, 0) bf=none rect=26,436 668x100
    N 221 CONT auto 668x422

So every one of the reported controls is: element `opacity: 1`, `visibility: visible`, an 80 % white *text* colour, an opaque white
SVG `fill`, a transparent background, **no** `backdrop-filter`, **no** mask, **no** blend mode, and the same numbers 14 s later -
nothing in the page's idle state hides them. `tooling/native/assets/toolbar-wake-probe.js` was used to poke the page's own
hover timer with a synthetic `mousemove`; the values did not move, which is what idle-visible means here.

Two consequences, both narrow on purpose:

- Reduce Transparency cannot be the page's fix. It changes macOS system chrome, and this page draws no system material at all:
  `backdrop-filter: none` on the bar, the mask and every button. The owner's suggested control is still worth one arm on the
  tablet (`fullscreen-leg.ps1 -GlassAB`, `pulse-controls-check.ps1 -GlassOff`), but as an experiment with the *system* compositor,
  not as the fix for a page that has no glass in it.
- What is left is a coverage question and an order question, in that order. 0.8 white over a dark scrim is unmistakable on a
  correct panel, so either the panel is delivering much less than 0.8 - which `pulse-controls-check.ps1 -Ramp` measures as an
  exponent over boxes at 0, .2, .4, .6, .8 and 1 - or the layer that draws the bar is being covered by the layer that draws the
  video, which the ramp cannot see and which the element round's chrome-band diff can. An alpha of 0.8 composited as 0.8 squared
  would read 0.64 and still be visible; it takes about alpha cubed to make 0.8 look like nothing. That is why the ramp's exponent,
  not an opinion about glass, decides which of the two to chase.

## 2. Why the sound going away is worth reading differently this time

The owner's note that this mute was fixed before sent us back to the driver, and one path there is worth writing down because it
changes what a silence means. `audio_live_sleep_fail` (package/PianoAudio/AudioLive.c:2152) mutes the amplifiers, sets
`l->sleeping=1` and `l->sleep_failed=1`, and is only ever reached from a power-transition failure. Nothing anywhere clears
`sleep_failed` - `AudioLive.c` has no assignment back to 0 - and the worker's wake branch
(AudioDsp.cpp:681, `if (request != handled && !gLive->sleep_failed`) refuses to re-arm once it is set, as does
`piano_audio_power_request` (AudioDsp.cpp:750), which returns -1 for every later request. A session that latches this once is
silent until the boot ends, and macOS is also left unable to sleep, because the readiness gate stays asserted and every sleep gets
cancelled (PianoAudio.cpp:418, `powerThread`).

That is a deliberate safety choice - a re-arm over uncertain DSP backing is worse than silence - but it means a silence can be
*latched* rather than *current*, and the two look the same from the seat of the chair. The signs are distinct on the wire:

    console line   sleep-contract1: owner fail-safe mute; uncertain DSP mappings/backing retained
    ioreg key      piano-audio-sleep-ready = false (it is set true once, then false on any failed transition)
    ledger         a Start from this round, no Stop, and no sound - the mute is ours, not the page's

Both audio legs now print that ioreg read the moment a round's own start is followed by a stop, next to the amplifiers and
coreaudiod they already read (`fullscreen-leg.ps1`, `element-fullscreen-round.ps1`, line `the driver at the stop:`), so a latched
mute is one line rather than a reconstruction. Nothing here changes the driver: the failure it guards is a real one, and the fix
for a latch is a different decision, made with the boot's own ledger in hand.

## 3. What still has to be run on the tablet

Nothing in this file was verified on the unit - it is the page and the source, measured on the build Mac and read in the tree. The
legs that close the two complaints are in place and queued behind the parked board: `overnight-suite.ps1` runs
`daily-checks.ps1 -Audio -Pulse -Fullscreen -Ramp`, whose verdicts feed the acceptance rows `a control shows the alpha the page
asked for` and `sound survives the real fullscreen churn`, and `chain-ul106.ps1` then runs the element round on the injection set.
Host side, `test-fsleg-grader.ps1` and `test-acceptance-verdict.ps1` pass and both scripts parse.
