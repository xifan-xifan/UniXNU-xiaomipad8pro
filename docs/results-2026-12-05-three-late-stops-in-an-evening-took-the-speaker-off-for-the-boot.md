# 2026-12-05 · a few fullscreen transitions took the speaker off for the boot: the late-stop counter was a lifetime, not a run

The owner's second report of the same symptom (Bilibili, several fullscreen in/out transitions, then no sound at all until a
reboot) is not the charger-domain blip that `6c0536d0` fixed. That fix is in every set from `ul112-damage0` on (`image carrier
audio-charger-hold: CARRIED` against `out/persistent/ul112-damage0.img`, `ul113-budget.img` and `ul114-touchinject.img`), and the
daily set arms it with `piano-audio-guard-recover=3`; the set that was on the board at 2026-12-04 22:2x, `ul96-restartword.img`,
carried neither the code (`audio-charger-hold: MISSING`) nor the argument (`check-daily-args: MISSING piano-audio-guard-recover`),
which is why that earlier round looked like a fix that had come undone.

There is a second latch, and it is the one that fits the report. `AudioLive.c` counted *late* stops for the whole boot:

```
} else if (reason == AudioGuardLate && ++l->late_stops >= AUDIO_LIVE_LATE_STOPS)   /* 3, never reset */
```

A late stop is `ar_pump_check` saying a period has been out longer than the pump's limit, and the round's own reading says the
live thread is the side that missed it (`docs/drivers/audio.md` §8: "the live thread did not refill in 250 ms"). A fullscreen
transition is exactly the thing that starves that thread: the same compositor stall the owner calls choppy. Three of them spread
over an evening - each with healthy playback in between - and the speaker path was `OFF for this boot`, so the sound came back
only at a restart. `AUDIO_LIVE_LATE_STOPS` is 3 for both paths.

What changed: reaching health (the amplifiers unmuted after four periods came back) ends the run, so the latch fires only when
three streams in a row fail before any of them plays, which is the platform saying it cannot sustain the stream. A late stop
absorbed by a plan fallback is still not counted (the graph changed, the stream did not fail), and the mic path follows the same
rule with `mic_late_run`. The escalation line now says both numbers - `live: speaker: 3 late stops in a row (5 this boot)` - and
the live summary carries `late stops N (M in a row)`, so one `sysctl machdep.piano_audio_spk_live` read tells a churn from a
broken timing chain. `configs/image-carriers.json` gained the `late-stop-run` needle (in `reported`, so the sets already built
still pass), and `tooling/native/acceptance-summary.ps1` gained the row `late stops are counted as a run, not a lifetime`, graded
off those words: a pass that latched at all is a FAIL.

Host side, on `mac-lan`: the whole suite is green (`exit=0`, 17 PASS lines, `PASS live: 1030388 checks`), including the two new
scenarios in `testFaults` - three late stops with a healthy stream after each (three counted, run back at 0, four starts, no latch
line) and a late stop on every stream (off for the boot at three in a row). `live_host.c`'s header comment and `docs/drivers/audio.md`
now state the run rule instead of "the third time off".

**Built, to be run.** Nothing in this note has been seen on the tablet: the board has been parked alive since 04:14 and needs one
long power press before `ul121-resetdoor.img` goes on. The row above is what decides it, and `fullscreen-leg.ps1`'s `silence
cause:` line is what says which side went quiet if it happens again.
