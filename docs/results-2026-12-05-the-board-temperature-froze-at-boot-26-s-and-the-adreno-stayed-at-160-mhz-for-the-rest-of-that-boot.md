# The board temperature froze at boot+26 s and the Adreno stayed at 160 MHz for the rest of that boot

Reported as choppiness again on 2026-12-05 (the fullscreen transition on the real page, and the desktop in general). The
console of the boot that was running when it was reported says why the clocks are not evidence in that boot:

    PianoA830: R3a TEMP ... rounds=6 period=5000 ... age-ms=2176281,2176280 sample-us=26030441,26030441
    PianoA830: R3b LV ... lvl=1 mhz=160 cap=1 cause=hard raw=594 filt=594 skin=405 skin-ok=0 ... bind=hard why=hard

`period=5000` is the approved 5 s ADC period, so this is not the 30 s configuration of
`docs/results-2026-11-29-the-thermal-adc-period-was-holding-the-gpu-at-160-mhz.md`. The rounds counter stops at 6, at
`sample-us=26030441`, and stays there: the ADC thread stopped sampling 26 s into the boot, the governor read the frozen
board pair as stale, took the hard branch (`package/PianoA830/adreno830/A830R3bThermal.h:107`, the `fresh` test on
`b.rounds` and `b.sample_us`), and pinned the GPU at level 1 until the boot ended. `skin=405` is 40.5 C and `board-cap=0`,
so nothing was hot: the cap is a data-freshness verdict, exactly as in the November case.

The boot before it, on the same installed set and the same 5 s period, is the control:

    rounds 54->135 over 404 s (want ~80 at a 5 s period) ... LV rows after boot+120 s: 401, of which 0 sit at lvl=1 cause=hard

So the question "did the churn lose frames, or did the governor never raise the clock?" now has an instrument instead of a
guess: `tooling/native/thermal-feed.py` reads the A830 rows off a console capture and says `fresh` or `stalled` with both
numbers; `tooling/native/thermal-feed-round.ps1` runs it for a round's tag and writes
`logs/<tag>-thermalfeed.log`; `tooling/native/overnight-suite.ps1` runs that leg before the daily instruments, and the
acceptance table carries the row `the GPU kept its thermal feed, so its clocks on this boot are real`. On the stalled boot
the row reads FAIL, on the control boot PASS (`tooling/native/tests/test-thermal-feed.py`: 4/4 checks passed, both shapes
synthesised from these two captures).

What this does not decide: why the ADC thread stopped on a boot that came back through the console `reset` verb rather than
through a power cycle. The two boots differ in exactly that, which makes the warm reset the only variable observed so far,
and the reason every clock/frame row quoted from a warm-reset boot carries this row beside it.

Fixed alongside, because the same test caught it: `tooling/native/daytime-audio-legs.ps1` never asked for `-FlipRate`, so
the morning shift - the legs owed back after the quiet hours - never measured which presentation path keeps the churn's
frames. `tooling/native/tests/test-checklist-wired.ps1` is green on 12 daily switches, both owner arms and the five rows it
pins.
