# The GPU clocks rise during real use; the daily line never turns the CPU governor on (2026-12-06)

## The measurement, from captures already on disk

`tooling/native/gpu-load-probe.ps1` grades what the Adreno governor actually did. It reads `machdep.piano_gpu_state` over ssh,
or - when there is no board to ask - the `PianoA830: R3b LV` lines of a console capture, and answers one question: is the GPU
sitting at its 222 MHz floor because nothing voted above it, or because something capped it?
`-SelfTest` covers both parsers and both verdicts (`PASS: 0 failure(s)`). The resident capture holds its file open, so the
reader opens it with `FileShare::ReadWrite`.

| capture | window | samples | p50 | p95 | max | `why` | verdict |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `resident/com-1205-1854.log` | 18:54-19:24 | 1724 | 342 | 734 | 1050 | demand 1690 / skinband 31 | clocks rise |
| `resident/com-1205-1924.log` | 19:24-20:22 | 1398 | 660 | 900 | 967 | demand 1337 / skinband 61 | clocks rise |
| `resident/com-1205-2022.log` | 20:22-20:28 | 242 | 222 | 222 | 967 | demand 241 | floor-mostly (idle) |
| `resident/com-1206-0201.log` | 02:01-02:31, parked board | 1621 | 222 | 222 | 222 | demand 1621 | never-left-the-floor (nothing was running) |

So in the hour the owner was using the tablet and calling it slow, the GPU held 660 MHz median and 900 MHz at p95 with the
ceiling unbinding (`why=demand`), against a skin table that allows 967-1050 MHz at this skin temperature. The floor was
never the problem, and neither was a thermal cap.

The display path shows nothing either, over the same hour: `NativeGopDisplay: flip mode: 25254 swaps flipped ... 0 copied`
rising to `34881` (about 11 swaps a second), `damage: 0 of 0 frames from their dirty regions` because the damage copier is
dropped from this line since ul123, and no swap stalls.

## What the daily line does not run

`piano-cpufreq` is nowhere in the set: not on the loader line, not in the ADT tail
(`out/persistent/ul129-dailytimer.json` `boot_args_split.tail`), not in `configs/daily-boot-args.json`. Its default is 0, and
at 0 `PianoThermal` never sets a CPU cluster level - `package/PianoThermal/PianoThermal.cpp:20-27` describes modes 1-3 and
says the kext votes nothing below 1. The clusters therefore run at whatever level the boot stages left them, and this board
has never read its SCMI level table at all (`docs/drivers/thermal.md:71`, "needs-boot on piano (`piano-cpufreq=1` logs them
and the level the boot stages left)").

A GPU at 660-900 MHz next to CPU clusters nobody ever raises is the shape of "everything is slow but the GPU is fine".

## The arm

`out/persistent/ul131-cpufreq.img` `91edc6c3634497052a3946ed7a472ae7c11187e60eb20f3e2233b990feea579b`, 1,073,741,824 B:
ul130 (which is ul129 plus `piano-restart-failover-panic=1`) plus one argument, `piano-cpufreq=3` - the load-based governor
per cluster every 100 ms, power-profile caps (Balanced 3532 / 4089 MHz on the adapter), thermal limit on top, and with it
the mode-1 readout of the SCMI levels. That mode ran on this tablet on 2026-11-12 in the RAM probes `ram-pol-observe` and
`ram-pol-suspend` (`docs/drivers/thermal.md:35`), never in the installed line.
`check-daily-args.py` PASS (tail 1037 B), `check-image-carriers.py` 7 of 7 CARRIED, seed `b2583ea517732505` and store
`linux_data` 117735999-124027647 unchanged, built on `mac-lan:~/Codex/upstream-tip`
(`logs/esp-ul131-cpufreq.log`), scp-verified here. OFFLINE_BUILD_NOT_DEVICE_TESTED.

Leg order when the board is back: write ul130, grade the restart legs (a parked restart now panics at its 120 s deadline),
then write ul131 and take `machdep.piano_cpufreq_state` plus `gpu-load-probe -Seconds 60 -Run <animation>` while something
is actually moving on screen.
