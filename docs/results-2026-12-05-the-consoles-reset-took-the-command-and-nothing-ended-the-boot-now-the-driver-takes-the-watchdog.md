# The console's reset now has to end the boot it was asked to end (2026-12-05, host-tested, built to be run)

`reset` and `reset fastboot` on the USB console are PianoDwc3's monitor verbs, and they are the only kernel-side restart door
that works when userspace is gone. Both of tonight's parks are downstream of that door not finishing: at 04:46:xx the console
took the command - `logs/monitor-reset-0450.log` has `machdep.piano_restart_started: SDAM restart reason 0x00 -> 0x00 (APID 586)`
and `piano-restart-word: the restart begun at 3281736 ms ... carries normal (0)` - PianoDwc3 then called
`PEHaltRestart(kPERestartCPU)`, the platform did not restart, and nothing ended the boot. The tablet sat there with its kernel
clock advancing (the resident capture reached 3.2 MB) until a hand on the power button, which is the action the unattended plan
cannot ask for.

## The two ways the kernel's own backstop leaves that hole

`piano_restart_failover_arm` (k27 0079-0084, `osfmk/arm64/machine_routines.c:1257`) is the backstop: it holds
`PIANO_WDT_RESTART`, freezes every keeper's ping and lets the 32 s bite end a restart the platform refuses. It is armed from
`reboot_kernel` and from `piano_restart_begin`, and the console verb reaches the latter through
`machdep.piano_restart_started=1`. Two of its returns leave the boot with no deadline: `piano_restart_failover_secs == 0`,
`ml_psci_conduit != ML_PSCI_CONDUIT_SMC`, and - the one that matters here - **one clock per boot**: a second restart request in
the same boot prints that the clock was already started and takes nothing. On kernels before 0084 all three were silent. That
is why the installed set cannot tell a park's cause from its console, and why `ul120-armtrace` carries 0084.

## What the driver does now

`package/PianoDwc3/ResetDoor.h` is the decision, host-tested in `package/PianoDwc3/tests/reset_door_host.cpp` (in `run.sh`'s
list, ASan/UBSan, green on the Mac at 05:44):

* before the platform is asked, the verb arms the kernel's clock as `usb-console reset`, so whichever of those three lines the
  kernel has to say is on the console instead of being silently swallowed;
* after `PEHaltRestart` *returns* - reaching that line is itself the refusal, a taken restart never comes back - the driver
  takes `PIANO_WDT_RESTART` itself, freezes every keeper, pets once so the bite counts from now, and prints the holder mask. The
  watchdog is a holder set, so holding it twice costs nothing; the freeze is what stops a periodic keeper from hiding the stall.
* if no holder has enabled the watchdog, the driver says the reset is on its own rather than pretending to have a backstop.

The ~32 s window is not a race with a working restart on this line: every reboot of the 27.3 line reaches IOPlatformExpert's
`Halt/Restart Timed Out` at 30 s, so a platform restart that would have taken longer than the bite is not a case being traded
away. Restart paths that go through `kern_shutdown.c` keep their own stage pets and their 120 s budget, unchanged.

Order of the two changes stands: `ul120-armtrace` (0084) goes on the tablet first, because it says why the clock did not fire;
this door is the next set on top of it (`ul121`), so a park's cause and a park's exit are never judged in the same round.
