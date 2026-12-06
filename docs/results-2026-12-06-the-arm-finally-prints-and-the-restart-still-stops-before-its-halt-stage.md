# The arm finally prints, and the restart still stops before its halt stage (2026-12-06)

Set `ul138-restartlock` (`out/persistent/ul138-restartlock.img` `5c7a0030f20c4532...`, kernel 0088 `9b6e6f87...`), first run on hardware.

## What 0088 changed, as the board said it

At 15:29:11 the timeline round asked for a restart (`launchctl submit -l n.ul138accrst -- /sbin/shutdown -r +1 round-...`).
The console (logs/usb-console/resident/com-1206-1509.log) then carried, in order:

```
piano-boot-guard: a restart began at 90968 ms (machdep.piano_restart_started): the health decision will leave the restart reason alone
piano-restart-word: the restart begun at 90970 ms (machdep.piano_restart_started) carries normal (0)
piano-restart-failover: armed for the machdep.piano_restart_started restart: the tablet resets on its own if it is still here at 210 s
piano-restart-failover: watchdog pings frozen, holders 0xa
piano-restart-failover: watchdog held from the restart's start, petted only as its stages advance
```

The `armed for the ... restart` line is the point of the patch: on every installed set before 0088 the thread that
asked for the restart panicked inside `piano_restart_failover_arm` at `lock_mtx.c:184`, one line after
`reboot_kernel entered, howto 0` (docs/results-2026-12-06-a-restart-on-ul137-panics-on-its-own-failover-thread-and-the-host-cannot-reach-the-board.md).
This boot has no `lock_mtx.c:184` and no `Nested panic string:` anywhere in its console, so the lock order in 0088
(set the clock inside the lock, drop the lock, only then start the thread) is confirmed on hardware.

## What is still broken

The restart itself still does not finish. After the arm, the failover reports its own watchdog taken over
(`watchdog pings frozen, holders 0xa`), and three later restart routes each print that they found the clock already
started - the `machdep.piano_restart_started=2` route, the usb-console reset and `PEHaltRestart`. ssh answered again
210 s after the request, which is the deadline the held watchdog guards, so the board was reset by the failover and
not by its own restart sequence. `piano-restart-failover: ... petted only as its stages advance` never advanced past
the request. That is the wall described in
docs/results-2026-12-06-reboot-kernel-is-reached-panics-before-its-first-halt-stage-and-the-parked-boot-keeps-printing.md,
now reached without a panic: the halt stage after `reboot_kernel` is still never entered.

The second consequence is the park. Once a restart has begun, the boot guard deliberately leaves the reason word
alone, and the `=2` route moved it `0x00 -> 0x04` (bootloader), so a reset taken by the failover is expected to land
in ABL fastboot. Observed after the next boot came up (ssh at 15:36:19): at 15:36:52 the tablet's USB re-enumerated
into ABL fastboot, and because the CDC-ACM console is the tablet's own gadget function, COM5/6/7 disappeared with it
and the resident capture could not witness the visit at all.

Not established: what reset that boot roughly 60 s after it answered ssh. There is no console for the first part of
that boot and none for the ABL visit, so this note does not attribute it.

## Host-side findings from the same window

- `tooling/native/normal-restart-round.ps1` graded that healthy return as FAIL-1 "the state line did not parse" and
  gave up its remaining three tries without recording what it had read. Fixed in `6439a4a9`: labelled boot-time field,
  placeholder instead of an empty field, three looks with the unread line logged, and a parse failure moves to the
  next try.
- The suite's rescue armed `flash-on-arrival` against a board that was already sitting in ABL fastboot at 15:41:55.
  It wrote nothing and was gone inside four minutes, so the suite sat in its 40-minute rescue loop while the board
  waited in the door. `tooling/native/slot-rearm.ps1 -Force` read `slot-successful:a yes`, `slot-retry-count:a 7`
  and rebooted the board back to macOS at 15:47:22 without writing an image.
