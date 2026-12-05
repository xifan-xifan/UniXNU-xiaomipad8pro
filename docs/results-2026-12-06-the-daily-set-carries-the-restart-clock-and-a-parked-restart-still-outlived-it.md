# The daily set carries the restart clock, and a parked restart still outlived it (2026-12-06)

## What the board did

`shutdown -r +1` was accepted over ssh at 01:32:54 on the installed set `ul129-dailytimer`. The board never restarted.
By 02:20 it had been up 4200 s with no sshd (22 and 2222 both refused), no adb, no fastboot, while Wi-Fi still answered
ping in 9 ms and the kernel console kept printing driver telemetry with its clock advancing (`PianoA830: R3b LIVE
at-us=4229161671`, `PianoPower: [4239s] ps: 93 %`). This is the parked restart of
`docs/results-2026-12-04-a-shutdown-restart-left-the-kernel-alive-with-no-userspace-and-the-monitor-will-not-rea.md`,
seen a fourth time.

## The console took the command and then stopped taking anything

At 02:01 `reset` was typed at the monitor (COM5). The reply was two lines and then silence from the command path:

```
reset
machdep.piano_restart_started: SDAM restart reason 0x04 -> 0x00 (APID 586)
piano-restart-word: the restart begun at 3746618 ms (machdep.piano_restart_started) carries normal (0)
```

`piano_restart_begin` (machine_routines.c:1478) prints that word line and then calls `piano_restart_failover_arm`, which
prints in every one of its branches, and the driver's own next line is `restarting` (package/PianoDwc3/PianoDwc3.cpp:881).
None of the three appeared, telemetry from other threads kept appearing, and a later `uptime` and `help` were not answered
at all - not even echoed - while `live on` still streamed. So the monitor's command thread died between the word line and
the arm, and a second `reset` sent at 02:12 was never processed. `park-exit.ps1`'s door needs `PEHaltRestart` to return;
this boot never got that far, so nothing a host can send ends it and only the power key does.

## The failover clock was in the image and did not fire

The failure is not a missing argument and not a missing kernel:

- `out/persistent/ul129-dailytimer.json` `boot_args_split.tail` carries `piano-restart-failover=120` (990 B tail, and
  `check-daily-args.py` still reports the tail's last required entry `piano-audio-guard-recover=3` as `ok`), and
  `piano-long-boot-args=1` is on the loader line, so `PE_parse_boot_argn` sees the tail (k27 0066).
- The kernel inside `out/k27/kc-ul125-adcwatch-door.bin` (`8348b011...`, the ESP's `kernel.macho`) is
  `kernel-k273-0084-s0001-native.macho`, per the kc build logs `logs/kc-ul124-thermalwatch.log` and
  `logs/kc-ul127-noboard.log`. That macho contains the failover prints, the `piano-restart-budget` budget and the
  watchdog holders. `strings` on the kc itself finds none of them, which is only the kernel payload's compression:
  `SDAM restart reason` is found and `piano-boot-guard` (25 hits in the macho) is not, so kc-level string checks prove
  nothing about the kernel and should not be used to date it.

So a restart that began at 3746 s was still here 90 minutes later with a 120 s clock that was supposed to hold the
watchdog and end the boot. k27 0082 and 0083 were recorded as `built, to be run` and this was their first chance; the
bite never came. Whether the clock armed at all is not readable from this boot, because the lines that would have said so
are the same lines that are missing, and the retained console is only reachable through the wedged command thread.

## What was built for the next attempt

`out/persistent/ul130-failoverdiag.img` `9b57254ef17ad8b373434a9c1882631168ae5031f1a056f4f403f0f225118ef8`, 1073741824 B,
base `ul129-dailytimer.json` entry `macos` (payload byte for byte, seed `b2583ea517732505`, store `linux_data`
117735999-124027647 bound), one argument added: `piano-restart-failover-panic=1`. At the deadline that argument panics
instead of calling PSCI, hands the watchdog back, and prints every thread - a panic restarts this board, so a parked
restart ends on its own and leaves the backtrace of whatever the restart was waiting on.
`check-daily-args.py` PASS (tail 1021 B), `check-image-carriers.py` all CARRIED including `console-reset-door` and
`restart-arm-trace`. Built on `mac-lan:~/Codex/upstream-tip` with
`PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py --base
out/persistent/ul129-dailytimer.json --entry macos --name ul130-failoverdiag --root-part linux_rootfs --arg
piano-restart-failover-panic=1 --switcher --expect-seed b2583ea517732505 --expect-store-lba 117735999
--expect-store-part linux_data`. OFFLINE_BUILD_NOT_DEVICE_TESTED.

`tooling/native/acceptance-rounds.ps1` now asks for cold boots in `detached` mode by default (`-ColdMode`, the
`launchctl submit` path of `cold-boot-round.ps1`), because its legs were the ones that asked `shutdown -r` from inside the
session the shutdown tears down.

## Standing rule for the rounds

A console capture that closes the port while the board is restarting is part of the experiment, not a bystander: this
boot's restart died somewhere around a print, with the host reader stopping 30 s earlier. Rounds must hold one resident
capture for the whole restart and read the reply from that file.
