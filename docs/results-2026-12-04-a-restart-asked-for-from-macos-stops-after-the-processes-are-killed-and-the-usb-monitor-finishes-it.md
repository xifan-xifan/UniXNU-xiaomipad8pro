# 2026-12-04 04:1x: a restart asked for from macOS stops after the processes are killed, and the USB monitor is what finishes it

The 0078 restart word went on the board as `ul96-restartword` (ESP `9b3b55b70a8d1af514a996e70af93c6c64efaab3fc9f2522179bf5efceb3781c`,
`boot_a` untouched at `df6d5a18`), the board booted macOS on it, and the leg this build was for - "a normal restart heals itself" -
was run three times over it (`logs/nr3b`, `logs/nr4`, `logs/nr5`). It did not heal, and it did not park either: it stopped.

## What the restart actually does

`/sbin/shutdown -r now` over ssh is accepted, launchd tears userspace down, and the console gets

    com.apple.xpc.launchd|... (hard reboot) <Warning>: Could not cleanly tear down userspace. Will force a full hardware reboot.
                                             (userspace shutdown timed out: WAITING_ON_SHUTDOWN_STALL_REPORT)
    syncing disks... Killing all processes

and then nothing that has anything to do with restarting. In `logs/usb-console/ul96restart-first-com.log`, which covers the whole
03:57:30 attempt, the last restart-shaped line is that `Killing all processes` at 253 s of that boot. The line the kernel prints the
moment it enters the platform restart, `piano-psci-halt: PE_halt_restart(...)`, appears twice in the file and both times it is the
EARLY_BOOT "on:" announcement - never after the restart was asked for. So the restart never reaches `PE_halt_restart`; it stops
between the process sweep and the CPU restart.

The board is not dead while it sits there. Its kernel keeps working: the PianoPower, PianoTouch and PianoA830 timer lines keep
arriving on the console with a growing uptime (462 s, 473 s, ...), `PianoDwc3 kernel monitor` answers on COM5, and its `uptime`
command reports the same growing number. What is gone is userspace: ssh (port 2222) does not answer, and the board is not in ABL
fastboot either, so `fastboot devices` is empty. Nothing writes a report about it - `/Library/Logs/DiagnosticReports` gained no
panic and no new `shutdown_stall_*` for 03:57 or 03:58, because the daemons that write them were among the processes that were killed.

## The graded restarts

| round | uptime at the request | machdep.piano_boot_guard before it | what happened |
| --- | --- | --- | --- |
| logs/nr3b 03:57:30 | 3 min | healthy; restart reason normal; health at 180 s (decided at 180 s) | sat: no ssh, no fastboot for the whole 540 s window |
| logs/nr4 04:10:37 | 4 min | healthy; restart reason normal; health at 180 s (decided at 180 s) | sat for 200 s, then a monitor `reset` brought macOS back in 72 s |
| logs/nr5 04:16:26 | 2 min | armed; restart reason bootloader; health at 180 s (now 120 s) | see below |

The guard's word, which is what 0078 was for, behaved: on both healthy-graded attempts the reason it reported before the restart was
`normal`, and no attempt parked the board in ABL fastboot. The park from 03:10 (same boot set before 0078) has not come back.

## Getting the board back without a hand on it

The monitor's `reset` calls `PEHaltRestart(kPERestartCPU)`, which is 0069's native PSCI SYSTEM_RESET, and from this wedged state it
works: asked at 04:14:01 it had macOS answering at 04:15:24, and asked at 04:06:32 (the first time) macOS answered 75 s later. Both
times ABL booted the installed system on its own, with no `--set-active=a` and no park, which is the other half of 0078 doing its
job: the restart took the reason with it, back to normal.

`tooling/native/normal-restart-round.ps1` now does that itself. A board that answers neither ssh nor fastboot within the settle
window is a FAIL-3 (`the restart never completed on its own`), the monitor is asked for the reset, and the round goes on to the next
try instead of ending with the board frozen. `-NoMonitorReset` keeps the old behaviour. The post-restart state line is also retried
for a minute now, because a board that answers ssh a second before its kexts register `machdep.piano_boot_guard` used to grade as a
parse failure.

## Slot budget, one more reading

After the 03:54 boot on this ESP the maintenance session read `slot-retry-count:a: 6` and `slot-successful:a: no` (from 7). The
counted fix (GPT attribute bit 54 on `boot_a`, written from the driver once the guard calls the boot healthy) has its arithmetic in
`package/NativeUfs/SlotGptMath.h` with a host test in `package/NativeUfs/tests/SlotGptMath.cpp`, both green
(`run-tests.sh`: `SlotGptMath: all checks passed (4 KiB blocks, 128 entries, bit 54, both copies)`); the driver that writes it is
not written yet.

## Next

1. Catch the hang with a backtrace: with the board wedged the monitor is asked for `panic` instead of `reset`. A panic prints every
   thread, which names the wait between the process sweep and `halt_all_cpus`, and the panic path itself ends in PSCI SYSTEM_RESET,
   so the board comes back on its own.
2. k27 0079: arm a restart watchdog when the restart begins (the same place 0078 arms its word) that after ~60 s prints where the
   restart still is and takes the reset into its own hands, so an asked-for restart cannot leave the board sitting.
3. The driver half of the slot budget, on top of the arithmetic already landed.