# 2026-12-04 midnight: a restart asked for on ul110 parks the board twice, and why the watchdog does not bite

Both parks are on the set that carries k27 0080/0081/0082 (`ul110-audioguard.img`, ESP `d1532bc6838af196...`), so this is the
state of the art on this unit, not a missing patch.

## What was seen

* 23:30:16 (`uptime 877340 ms`, boot 23:15:39): `machdep.piano_restart_started` set, and the claim line
  `piano-restart-word: the restart begun at 877340 ms (machdep.piano_restart_started) carries normal (0)`. After that the unit
  kept a live kernel console (only `PianoA830`, `PianoTouch` and a few `PianoDwc3` lines, 400 lines over 4 min) with no
  userspace: ssh's TCP port answered without a banner, then stopped; `ping` went silent; the console's command thread echoed
  typed bytes but never executed them again (no `piano>` ever came back), so `reset` and `panic` were both out of reach. It
  ended by itself at 23:41:19 (a new `kern.boottime`, boot clean on the same set).
* 23:46:40 (`uptime ~340 s` of that boot): the console verb `reset fastboot` was sent and the mark line printed
  `machdep.piano_restart_started: SDAM restart reason 0x00 -> 0x00 (APID 586)`. The USB gadget went away (COM5/6/7 stayed
  listed but `Open()` failed, and returned at the end of the restart), and the unit came back as macOS at 23:50:26 - not into
  ABL fastboot. So on this kernel the door asked for from the running system still does not open, and a restart asked for
  spends 3-10 minutes parked before anything ends it.

Nothing in the console of either park carried a `piano-halt:` line, a panic, or the failover deadline message that k27 0080
promises (`piano-restart-failover=120` is in the line: `a restart that is still here 120 s later resets on its own`).

## Why the two backstops do not fire

* The failover deadline is a thread. k27 0082's own commit text says it: a restart silences every CPU but the one running the
  restart (`machine_lock_all`), and the shutdown path never returns to the scheduler, so the thread that would print the
  deadline and force the reset is never scheduled again. That is the shape of both parks above.
* The watchdog, which is the backstop that does not need a thread, is petted by the restarting CPU: `piano_watchdog_ping_stage`
  is called at every stage boundary and *from inside* the two loops that legitimately outlast the 32 s bite
  (`proc_shutdown`'s SIGTERM/SIGKILL rounds of 3 s and 10 s, and `bufferclean`'s retry, which waits `nbusy` seconds a round).
  None of those rounds is bounded, so a restart stuck because a process will not die or a buffer will not go clean pets
  forever, and `a restart that keeps advancing is never bitten` - which is exactly what 0082 documents as intended behaviour,
  with no ceiling on it. The absence of any `piano-halt: begin` line in the parks fits a restart stuck before the halt stages,
  in those rounds.

## The fix this points at (k27 0083, not yet written)

Give the pets a budget the caller already sets: when a restart begins, `piano_restart_failover_arm` already knows
`piano-restart-failover=<s>` (120 s on this unit). Record `piano_restart_budget = begun + s * 1e9` there, and make
`piano_watchdog_ping_stage()` refuse to ping once that instant has passed - the same deadline the unschedulable thread was
supposed to enforce, now enforced by the thing that cannot be descheduled. Effect: a restart that keeps advancing still gets
its way within the budget; one that spins in a retry loop stops being petted and the Gunyah bite ends it 32 s later, into the
installed system (k27 0078 already keeps the reason normal). `piano-restart-wdt=0` (0082) keeps today's behaviour, and the
bite should print which stage and how long the budget was held, because "parked with no message" is what made this two
evenings long.

Why it matters here rather than as a nicety: every acceptance leg in the plan reboots the unit (three cold boots, two
Android-macOS round trips, a hard reset during a write, a normal reboot). If a restart can park for minutes to never, the
unattended plan is not unattended, and each park costs a hand on the power key.

## Ready to flash, and what the ledger can prove

`out/persistent/ul112-damage0.img` `0507920dc1749ed0db118c4da15f7a55b4881897928f19dcc3be47a1ca666886` (built on the Mac from
`ul110-audioguard.json`, the `macos` entry's payload byte for byte, store on `linux_data` LBA 117735999 bound, seed
`b2583ea517732505`) adds `native-gop-display-damage=0`, the white-control arm. It carries the audio guard too, so it replaces
ul109-damage0 (which was on the pre-guard base).

Against this boot's console capture the ledger says `audio-guard-verdict: PRESENT` and `audio-charger-hold: PRESENT`; asked
of the board's own log store (`log show --last boot`, no capture) the same boot reports the boot-log carriers as not armed,
so a boot-log verdict without `-ConsoleLog` is not evidence and should read as unproven rather than as an absent fix.
