# 2026-12-11 - the stopped tick really was the 30 Hz cap, and freeing it collapses presentation to three surfaces a second

The A/B pre-registered in `docs/results-2026-12-11-nothing-in-the-driver-is-late-so-the-30-hz-the-clients-see-is-the-tick-we-stop-when-nothing-moves.md`, run as written.

## It went on as promised

`ul228-vblrun` (`917051ae1faa161ce49d00a47c824fde6dc1e270b67f713474ff58cdf4adece0`) - base `ul206-net188`, the same `kc-ul227.bin` kernel cache and kexts the board already ran, one added word `native-gop-display-vbl=1`. Written 06:21 with `-ViaFastboot` and no hand on the tablet; first boot says `live args: MATCH`, the data marker `9a075715432a106e` read back identical, the panel is live 120 Hz with every timing word matching the plan, and `q.png` came off a flip.

## The prediction, scored

| 60 s of the same frame source | `vbl=2` as installed | `vbl=1` |
| --- | --- | --- |
| display-link callbacks | 1829 (30.5 Hz) | **7197 (119.93 Hz)** |
| frames submitted | 1828 | 7196 |
| panel new-surface flips | 474 (7.896 Hz), p50 83.336 ms | **128 (2.974 Hz), p50 241.671 ms, max 4133 ms** |
| DPU `arrive` p50 | 67171 us | 48250 us |
| `zero_presented_time` | 1828 of 1828 | 7196 of 7196 |

Half confirmed, half refuted, both with numbers.

Confirmed: the idle-stopped VBL tick is what held a visible, non-occluded window's display link at 30.5 Hz. With the tick running whenever the panel is lit, the same probe takes 119.93 callbacks a second - exactly the rate its `preferredFrameRateRange` asks for. The pacing question from the morning has an answer.

Refuted, and expensively: that is not the fix. The same window that now draws at 120 Hz hands the panel *fewer* new surfaces than the 30 Hz case, 2.974 a second against 7.896. Over a 35 s window that contains a full 30 s run of the source, both `machdep.native_gop_cursor`'s `flips` and the snapshot's `clean: shown` stood still at 2184; a following 30 s of idle moved them by one. The compositor is drawing into something that never becomes a presentation. The user-visible shape of that is a picture that stops changing, which is what the 2026-12-10 evening reported as a stretch of frames cycling on screen.

## What that buys

`fVblIdleStop` is not a knob to turn off. The tick and the present path are coupled through the same idle/damage logic - `gopcompose::vblIdleStops(fFlipMode || fVblIdleStop, fPipe.refreshLeft, fUnfinished, ...)` at `NativeGopDisplay.cpp:3114`, with `native-gop-display-damage-full` (default 10 s) as the only unconditional full refresh - so stopping the tick paces clients to 30 Hz and running it continuously stops composed frames from being presented at all. The missing frames are inside that coupling, which is a code question with two measurable endpoints (client cadence and `clean: shown`) rather than a boot argument.

## Left as found

`ul227-fencewhy` (`210b9d4275cbc29e268f26d9acbacd0e390ed09fb5b45a5696b3a266aa0fc028`), the governed `vbl` default, is written back so the tablet runs the set that presents 7.9 surfaces a second rather than the one that presents 3.0 - it does not present at all. `installed.json` is republished to it by the same round.