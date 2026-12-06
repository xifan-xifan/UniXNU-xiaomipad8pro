# 2026-12-06 - the console door on an installed set: two measured macOS landings, and where the transcript went

Unit `7ccdd855`, installed `ul133-failoverreset` (kernel 0084 with 0078/0081, `piano-bootflag-write=1` on the line).
Two `reset fastboot` asks from a healthy boot (07:31:59 and 07:41:20 host clock) each restarted the board and each came
back in macOS, not ABL fastboot. Both attempts ran through `esp-write-round.ps1`, whose phase-2 console call
(`piano-console.ps1 ... | Out-Null` before `a5b3493c`) threw away the one transcript that separates the remaining
readings: the mark refusal (`reset: no machdep.piano_restart_started (n)`), the kext's own
`SDAM write failed (n); not restarting`, or the claimed path (`restart reason: bootloader` + `restarting`).
The next door test writes `logs\<Tag>-door-com.log`; do not grade any door before reading it.

What the code says (tree at `mac-lan:.../out/k273/k27-tree/out/k27/xnu`, all of 0069/0078/0081 present):
the OID `machdep.piano_restart_started` is `CTLFLAG_RW|CTLFLAG_KERN` and its handler calls
`piano_restart_begin_claimed()` (`bsd/dev/arm64/sysctl.c:228-244`), which marks AND claims, so 0078's
`piano_restart_take_normal` should leave the kext's SDAM 0x48=2 alone. The kernel's own reason writer is the proven
one - the guard's `0x04 -> 0x00` writes and the 00:29 bite that "handed the board to ABL fastboot" (results-2026-12-06-the-abl-door...)
all went through `piano_set_restart_reason`. The kext writes the same byte over its own SPMI path
(`package/include/PianoBootFlagSdam.h`); nothing on this unit has yet measured that path reaching the PMIC.
Row 92 of `docs/boot-guard.md` ("console `reset fastboot` -> ABL fastboot") was earned on RAM lines that carried
`piano-reset-to=bootloader` - where the door holds regardless - and is NOT established for an installed set without
that argument. Treat the console door as unproven until the transcript says which half moves.

Third ask, 07:49:35 (bare `reset`, healthy boot): the board restarted and never came back - no fastboot, no serial
(COM5-7 enumerate, every open says the device is not functioning), no ICMP, no USB descriptor, 60+ min. Two readings,
both cheap to separate at the screen: a restart that died before the gadget (Parked family, console path), or ABL
answering a spent retry budget (counter was 4 at 07:07 and four boots followed, nothing on this line marks
`slot-successful:a`). The second one puts a text screen on the panel and needs `fastboot --set-active=a`, which needs
the fastboot interface to enumerate; if it does not, the door cannot be opened from the host and the unit waits for a
hand. Owner observation: what does the panel show?

Design consequence for the next kext round, either way: mark+claim, then ask the KERNEL to write the reason (the
proven path) instead of the kext's own SPMI write, and print the readback in the same breath; and if
`slot-successful:a` is what nobody ever sets on this line, the daily boot should set it over the boot-flag channel so
the retry budget stops draining under unattended runs.
