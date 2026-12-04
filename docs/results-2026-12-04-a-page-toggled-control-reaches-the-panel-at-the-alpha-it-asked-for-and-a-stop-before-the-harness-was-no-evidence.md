# A page-toggled control reaches the panel at the alpha it asked for, and a stop before the harness spoke was no evidence (2026-12-04)

The owner reported two things on the installed set (`ul102-rootuuid.img`, `fbd8683f...`) while watching bilibili in Safari:
the fullscreen animation is choppy and after a few transitions the sound is gone, and the player's white controls stay
invisible until the pointer is moved onto them, with Reduce Transparency offered as the suspect. This file records what the
panel itself said about the two, and the one claim about them that turned out to be an instrument.

## 1. Alpha is applied once: the translucent control measures what 0.55 asks for

`logs/ul102pl11-pulse.log`, the pulse leg in real fullscreen over the playing clip, 14 panel shots, 6 of them with the
controls up (the cyan anchor gives the phase):

    white control (opaque)                 OK  6 of 6 on-phase shots show it
    translucent control (alpha .55)        OK  6 of 6 on-phase shots show it
    translucent control (alpha .55 + blur) OK  6 of 6 on-phase shots show it

The sampled pixels are `(255,255,255)` for the opaque control and `(146,11,157)` for both translucent ones, which paint a
magenta `(255,0,255)` fill over the clip. Folding that back: 0.55 over that part of the clip is a background near 13, so
one application of alpha lands at `0.55 x 255 + 0.45 x 13 = 146`, which is exactly what came off the panel. Alpha squared would
have measured about 86 instead. The blur variant is pixel-identical to the plain one at that point, so a `backdrop-filter`
layer is not being dropped on the way to the panel either. What this does not settle is the low end of the ramp, where a control the page
holds at, say, 0.15 would have to survive; that is what `daily-checks.ps1 -Ramp` measures box by box (alpha 0, .2, .4, .6,
.8 and 1) and it has not run on hardware yet.

## 2. The `glass off` leg that reported the mute was the leg, not the board

`logs/ul96fsglass-fsleg.log` read `verdict: FAIL (audio stops 1, starts 1)` four seconds into the round, at
`[no output yet]`: the launch call had blocked for the whole churn, the harness's own file had not been read once, and the
start/stop pair in the ledger was that finished round's teardown. The same 1 start 1 stop ledger is what a round that
behaves leaves behind (`logs/ul102bili1-fsleg.log`), so the FAIL was arithmetic, not the ear.

The rule is now a function with fixtures instead of an inline `if`
(`tooling/native/fullscreen-leg.ps1`, `AudioGrade`, tested by `tooling/native/tests/test-fsleg-grader.ps1`): a stop counts
against the round only when it is later than that round's first start and the harness has written lines but has not printed
`fs: done`. The leg also says `proof of life: ...` before anything is graded, launches with `cd /tmp` so `sudo -u piano`
stops inheriting a home it cannot read, prints one `sound: PASS|FAIL|PENDING (...)` line that
`tooling/native/daily-checks.ps1` lifts into the daily record, and takes the amplifiers, coreaudiod and the media process
list *before* it breaks out of the loop - those lines sat behind the `break`, so the round that really loses the sound used
to report nothing about who stopped it.

## 3. Still open, and what each instrument decides

- `daily-checks.ps1 -Fullscreen` buckets each transition into 20 x 100 ms and FAILs a bucket that shows nothing: whether the
  animation is the compositor or the page. `-GlassAB` runs the identical churn twice with only `reduceTransparency` changed,
  which is the owner's glass guess measured rather than argued.
- The mute on the page's own element fullscreen needs Safari pressed on the glass, so it runs on the injection set
  (`ul106-touchinject.img`) through `tooling/native/element-fullscreen-round.ps1`, which reads the DPU's own presentation
  counter per second and the amplifier state at the moment the stop lands.
