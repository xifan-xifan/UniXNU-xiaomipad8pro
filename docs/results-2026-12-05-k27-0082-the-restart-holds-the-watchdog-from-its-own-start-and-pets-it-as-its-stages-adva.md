# k27 0082: the restart holds the watchdog from its own start, and pets it as its stages advance (2026-12-05 00:4x)

Status: built and host-tested, **to be run on the tablet** (AGENTS.md: say so rather than imply it). Nothing was flashed.

## Why 0080 backstop did not exist when it was needed

0080 put the watchdog hold behind `piano-restart-failover`'s deadline, and the deadline belongs to a kernel thread started by
`piano_restart_failover_arm`. A restart does not let that thread run: `reboot_kernel` arms the clock and then the shutdown path
takes the CPUs one by one and stays on the restarting CPU inside `system_shutdown`, so nothing returns to the scheduler and the
failover's 250 ms `delay()` loop never advances. The park of 2026-12-04 23:0x on the ul102 collection (which carries 0081 and
therefore 0079/0080) is exactly that: `machdep.piano_restart_started` set, the console silent but responsive to a read, no
fastboot, and no `piano-restart-failover:` line ever printed. A backstop that needs the scheduler is not a backstop for the
thing that stops the scheduler.

## The change

| | |
|---|---|
| Arm time | `piano_restart_failover_arm` now takes the watchdog itself (`PIANO_WDT_RESTART`, 30 s bark / 32 s bite) and freezes the healthy boot's keepers (`piano_watchdog_freeze_pings`) the moment the restart begins, so the backstop exists before the shutdown path can stop. `piano-restart-wdt=0` leaves 0080's arrangement |
| The petter | `piano_watchdog_ping_stage` pets through the freeze and is called by `piano_reboot_stage` (a stage completed) and `piano_reboot_stage_begin` (a stage entered). The restarting CPU is the only thing that can report progress, so it does: stages that keep being entered are never bitten, a stage that stops printing stops the petting and the bite ends the boot 32 s later |
| The two loops that legitimately outlast a bite | `proc_shutdown`'s two waits (3 s on the SIGTERM catchers, 10 s on the SIGKILL catchers) and `bufferclean`'s retry, which waits `nbusy` seconds a round, each pet before it waits |
| After the bite | 0078 already took the restart reason to normal for a restart asked for, so the bite lands in the installed system rather than ABL fastboot (the guard's G5 course) |
| The diagnostic branch | `piano-restart-failover-panic=1` hands the watchdog back (release + unfreeze) before panicking, so the print of every thread is not cut off at the bite |

Why a 32 s stage budget is not tight: the IOKit halt phases measure 38 ms in total (halt1, `docs/halt.md`), and the only waits that
are bounded in seconds are the three that now pet. If the run shows a legitimate stage over 32 s, that stage gets its own pet and
this note records it.

## Built

`kernel-k273-0082-s0001-native.macho` 27,672,248 B SHA-256 `f5727b66be57ef4fb0cfb74a3df473e2a6ea4b5a966aa6bd3ed3fe942ebd29dd`,
collection `out/k27/kc-k27-native.bin` `935c0ea810a110c21d2deae21442fcc48b3cbf7344dc29adce4fba686a115740`, ADT and trust cache
carried from the installed set byte for byte: `out/persistent/ul105-restartwdt.img` `1536c2cce9ba4d98d2fceb4bf7504fc5d85e5cea05d19a09bcd84362418a079f`
(`artifacts/ARTIFACTS.md`). Host tests green: `tooling/k27/test-piano-halt.sh`, `test-piano-guard.sh`, `test-piano-pm.sh`.

## What the run has to show

1. `piano-restart-failover: watchdog held from the restart's start, petted only as its stages advance` on every restart, and a
   `piano-halt: begin <stage>` line for every stage after it.
2. A restart that finishes: no bite, and the stage lines end with the PSCI reset.
3. A restart that stalls: the last `begin` names the stage, and the board is back in the installed system about 32 s later with no
   hand on the power key. That is the point of the patch: the acceptance chain's restart legs stop needing a person.
