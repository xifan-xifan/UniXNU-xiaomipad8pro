# 2026-12-11 - both proofs now spare the pixels, and the panel goes from 21.5 to 26.9 Hz inside one boot

Measured on `ul236-prove` (ESP `c65d26bf50f1e83b`, installed 10:35 by `tooling/native/esp-write-round.ps1`, boot
`1796956527` = 10:35:27), then on `ul237-flip0` (ESP `3ededa7b9e907666`, boot `1796958581` = 11:09:41) for the touch axis.

## What ul236 changed

`flipDirect` decides the whole-frame pixel clean from the per-wiring attribute proof instead of cleaning every wiring. The
proof is a three-state (`unproved` / `proved with a cached page` / `proved all write-combined`) recorded once per wiring at
`DpuFlip.h:375`, so the proof that used to run once per wiring is also the only thing the clean decision needs; a proved
write-combined direct window is never cleaned and is counted as `direct: ... clean skipped N`. Controls kept live:
`machdep.piano_dpu_direct_prove` (and `piano-dpu-direct-prove=0`) clean anyway, `piano-dpu-direct-clean=0` leaves the pixels
alone whatever the proof says, which is the blunt arm `ul233` already ran.

`NativeGopDisplay` reads its swap-completion rule through `PE_parse_boot_argn`, so a word added to the ADT tail never reached
it (`ul235`'s `--arg native-gop-display-defer=0` was inert). The rule is now a writable `machdep.native_gop_display_defer`
(0/1/2), which is what makes both arms comparable inside one boot instead of one boot per arm.

All PianoDpu host rigs are green on the mac, including the new `testDirectProofSparesThePixels`: a proved WC window is not
cleaned on the flip that proves it, and the same window is cleaned again once `directProveClean` is switched off.

## What the driver counted after the boot

```
clean: shown 1528 maps 6 evictions 453 passes 0 init 0 verified 6 skip 1144 failed 0 alias-failed 0 without 0
clean: pixel-us 0 check-us 186563
 direct-us wire 130863 check 53920 attr 65977 clean 33 fence 294
```

`clean: pixel-us 0` and `direct-us ... clean 33` (cumulative microseconds) are the two accounts this line was paying: the
epoch's 7.87 ms opening clean (removed by ul234) and the direct wiring's whole-frame clean (removed here).

## The same-boot A/B, graded with the new repeat rule

The rule first, because it is what makes the numbers below mean anything: three 90 s runs of one unchanged configuration
inside one boot read 17.3, 11.2 and 14.4 Hz, so a cadence claim now needs the median of repeated runs in the same boot.
`tooling/native/daily-checks.ps1` repeats its cadence leg (`-CadenceReps`, default 3) and grades the median, and says out
loud when the runs disagree by more than a quarter of it.

| arm | sysctls | display-link target, median of 3 | surfaces shown at the glass, median |
| --- | --- | --- | --- |
| installed (proof gates both cleans) | `direct_prove=1 defer=2` | 28.20 Hz (31.06 / 28.18 / 28.20) | 26.90 Hz |
| both switches off | `direct_prove=0 defer=0` | 27.59 Hz | 21.49 Hz |

The switch pair moves what the panel shows (+25 %) and barely moves the client's display link, so the client-visible cadence
is still paced by something upstream of these two terms rather than by the cleans.

## Read on the GPU side while measuring

`NativeGopDisplay`'s late boost asks `piano-gpu-boost` for `machdep.native_gop_late_boost` = 607 MHz after a fence wait of
3 ms or more, and `machdep.piano_gpu_ac_floor` is also 607 MHz - the boost asks for the floor it already holds, so it is a
no-op even after the fence waits this boot logged (95693 us, 53197 us, 3694 us). The arms queued behind this write-up:
`machdep.piano_gpu_fence_event=1`, `machdep.piano_gpu_ac_floor=900`, and `machdep.native_gop_late_boost=1100` on top of the
floor, each graded with the same three runs.

## The round's own bug, fixed

`esp-write-round.ps1` opened the ABL retry budget only after the maintenance session, so a board whose budget was spent
answered the maintenance image with `Failed to load/authenticate boot image: Load Error` and the round read as a broken
image (`logs/ul236-flash.log`, 10:24). `Open-Door` now runs before phase 3 as well as after the write, and the round that
followed wrote the ESP with `slot-retry-count:a: 7`. `docs/results-2026-12-06-the-abl-door-closes-on-a-timer-reset-...`
named this failure and claimed the round opened the door before rebooting: it did not.

## Touch axis, re-measured by hand

The set before this one printed `orientation: flip X 0, Y 1 (piano-touch-flip; panel BOE by gpio100)` and the owner read the
vertical axis as reversed with one finger (`触摸上下是反的`), X unchanged. `ul237-flip0` carries `piano-touch-flip=0`, prints
`flip X 0, Y 0`, and the owner answered 触摸正常 on it. `logs/touch-axis-ul237-flip0.json` is the newest measured-good
record; the `ul92` record that allowed `=2` was taken on the v13.1 line, whose panel Y base differs from this native line,
which is why the reversed Y cleared the gate four times.
