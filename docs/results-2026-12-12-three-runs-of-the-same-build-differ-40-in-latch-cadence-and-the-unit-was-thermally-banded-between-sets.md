# 2026-12-12 the probe's own repeatability: three runs of the same build differ 40% in latch cadence, and the unit was thermally banded between the two sets

## Why the morning's phase sweep graded nothing

`machdep.native_gop_frame_info_phase_us` is root-writable (`NativeGopDisplay.cpp:1141`), so the sweep needed no round - one boot, three
60 s runs (`/Users/Shared/phase.sh`, `.shots/ft/ft-ul244-phase*.json`):

| phase | submitted | client link | panel latches | `zero_presented_time` |
| --- | --- | --- | --- | --- |
| 0 | 1351 | 22.53 Hz | 9.35 Hz | 788 of 1351 |
| -1500 | 1474 | 24.58 Hz | 13.03 Hz | 691 of 1474 |
| 500 (default) | 1266 | 21.12 Hz | 6.82 Hz | 853 of 1266 |

The same default phase, measured 35 minutes earlier in the same boot, had produced 2250 submissions, a 37.53 Hz link and 28.61 Hz
latches (`docs/results-2026-12-12-the-release-buffer-callback-with-the-direct-route-raises-the-client-link-to-37-5-hz-and-1710-of-2250-frames-now-carry-a-time.md`).
Nothing was changed between those two points except time and the running tests, so the phase arm is void: it graded a drifting unit.

## What drifts, measured on purpose

Three consecutive runs, nothing touched between them (`/Users/Shared/spread.sh`, `.shots/ft/ft-ul244-run{1,2,3}.json`, same build, same
phase, same windows):

| run | submitted | client link | panel latches | `zero_presented_time` |
| --- | --- | --- | --- | --- |
| 1 | 1460 | 24.35 Hz | 11.13 Hz | 794 |
| 2 | 1285 | 21.41 Hz | 7.37 Hz | 841 |
| 3 | 1291 | 21.54 Hz | 7.55 Hz | 836 |

Run-to-run spread: `zero_presented_time` and `submitted` about 6%, the client link about 14%, the panel latch cadence about 40%. The
instrument is repeatable for the counters that come straight out of the two sides (submissions, GPU completions, stamped versus unstamped
presents) and it is not repeatable for the cadence of a 60 s window. A rate claim of the size this morning's needs three runs per arm,
not one.

The unit itself also moved down a step, and the driver says so: the same `machdep.piano_gpu_state` line read `cap=14 cap_mhz=1100
bind=top skin_dC=438` at 10:47 and `cap=13 cap_mhz=1050 bind=skinband` through this afternoon's runs, with the GPU sitting at its 160 MHz
floor between runs `why=demand`. The skin-band governor had taken a notch of the ceiling after hours of tests, which is enough to move
everything the cadence numbers measure. This is also a lived-experience finding: after a long stretch of load the tablet is throttled,
and a rate measured then is not the rate of a cool unit.

## What stands, and what the harness has to do next

The categorical results of `native-gop-relbuf-direct=1` do not depend on any cadence: `SupportRelbufInfoCb` is published, WindowServer's
`relbuf info notification enable failed: 0xe00002c7` is absent on that boot, and the drawable stamps went from 1981 of 1981 unstamped to
540 of 2250 - a 6%-spread counter, and 3.7x the previous best. The rate claim (33.0 -> 37.5 Hz) is re-listed as unconfirmed.

Two rules for the next round: capture `machdep.piano_gpu_state` with every probe run and refuse to compare runs whose `cap_mhz` or
`bind` differ, and take three runs per arm before a boot argument is called better or worse. The phase sweep should be re-run under
those rules, or dropped: the terms it touches (`add_timing` phase) were never the limiter, since with the phase at its default the
client already sees real times on three frames in four.
