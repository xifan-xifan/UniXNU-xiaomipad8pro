# The image is what carries a fix, so the bytes are now checked before the cable is needed

The owner's report on 2026-12-04 was two things: the transition into and out of fullscreen is choppy and after a few of them
the sound disappears, which reads like a solved bug coming back; and the white page controls (bilibili's sound, settings,
fullscreen, wide-screen buttons) are invisible until the pointer is on them, with the guess that the glass effect is to blame.

## The sound is not a code regression, it is an image that never had the fix

`tooling/k273/check-image-carriers.py` (new) reads the ESP's own bytes for string literals that exist only in a build
containing a given fix. Run over the images that were actually on the board:

```
ul102-rootuuid.img   audio-guard-verdict: MISSING   audio-charger-hold: MISSING
ul110-audioguard.img audio-guard-verdict: CARRIED   audio-charger-hold: CARRIED
ul112-damage0.img    audio-guard-verdict: CARRIED   audio-charger-hold: CARRIED
ul113-budget.img     audio-guard-verdict: CARRIED   audio-charger-hold: CARRIED
```

`ul102-rootuuid` was the installed set while the fullscreen rounds were being graded, so every "the sound died again" was
observed on a PianoAudio that had never contained either guard commit (64ff6576 names which side a silence sits on,
6c0536d0 holds a charger-domain blip instead of muting for the rest of the boot). Nothing was re-broken; the payload that
built ul102 predates the fix, and an ESP rebuild copies its base's payload: `ul103-gpuboost`, `ul105-restartwdt`,
`ul106-touchinject` and `ul109-damage0` are MISSING the same needle, so the absence walked forward through the whole chain. The boot-argument view could not see this, which is why ul109's record looked fine.

## The gate

`configs/daily-boot-args.json` already catches an argument that a rebuild dropped. The code had no equivalent, so:

* `configs/image-carriers.json` names, per fix, a literal that has to be in the image, and what question it answers.
* `tooling/k273/check-image-carriers.py` streams the image (a 1 GiB ESP and a fixture cost the same), reports
  `image carrier <id>: CARRIED | MISSING`, and exits 3 when a required fix is absent.
* `tooling/native/esp-write-round.ps1` runs the checker in phase 0 and refuses the write (FAIL-0d) - and likewise refuses a
  dropped approved argument (FAIL-0b, `piano-audio-guard-recover=3` is now in the required set). `-AllowCarrier` is the
  owner asking for exactly that move, mirroring `-AllowTouchFlip`.
* `tooling/native/acceptance-summary.ps1` gained two rows, `the flashed image carries the graded fixes` and `... the approved
  daily arguments`, read out of the write log, so a set that lost a fix fails the table instead of quietly grading against it.
* `tooling/native/tests/test-image-carriers.py` covers the straddling-needle scanner (found once, not twice), a mutation per
  required needle, and the drift that caused this in the first place: a fix registered as a board-side carrier in
  `set-carriers.ps1` but never as an image-side one, and the writer never calling the checker.

`ul113-budget.img` passes both new gates (`check-daily-args.py` PASS, all three carriers CARRIED), so the queued unattended
write is not affected by the stricter writer.

## What is still open about the two reports

The glass guess now has an arm that has to prove it moved something rather than assert it: `tooling/native/glass-arm.ps1`
writes and restores `com.apple.universalaccess reduceTransparency`, `fullscreen-leg.ps1 -GlassAB` and
`overlay-controls-check.ps1 -GlassOff` use it, and a pair of identical frames is recorded as `glass arm did not land` and
graded `missing` rather than as evidence either way. The competing explanation, that the region is simply never recomposed
until the pointer's hover damages it, is the `native-gop-display-damage=0` arm, which is the payload in ul112 and ul113. Both
arms need the board, and `ul110-acceptance.md` currently shows them as `missing` - they have never been run.

The choppiness is measured the same way as the mute: `piano-fs-loop -P` buckets the 100 ms after each transition and a bucket
at zero means the panel held nothing for a full 100 ms, with `-FenceAB` as the fence-wait control; `docs/drivers/dpu.md`
records a flip queue one slot deep against an 8.33 ms period, which is the prior to test against, not a conclusion.

Audio on the panel is only exercised between 09:00 and 22:00 (the owner's quiet hours).
