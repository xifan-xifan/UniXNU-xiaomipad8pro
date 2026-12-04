# 2026-12-04 - the console reset lost its reason twice over, and both halves are in the kernel

Question: `tooling/native/esp-write-round.ps1` phase 2 (the console verb `reset fastboot') stopped producing ABL fastboot, so ul97 has
never been written and two resume passes ended in `FAIL-2 no fastboot after the console reset' (09:19:52 and, for the first time, with
the board healthy in macOS rather than parked).

Measured, in the order the evidence arrived:

1. 09:23:0x, `logs/usb-console/probe-resetfastboot-0924.log`, the whole exchange on the console:

   ```
   reset: no machdep.piano_restart_started (1): the boot guard may still rewrite the restart reason
   SDAM restart reason 0000 -> 0x04 (APID 586)
   restart reason: bootloader (ABL fastboot after this reset)
   restarting
   PEHaltRestart: SDAM restart reason 0x04 -> 0x00 (APID 586)
   ```

   The kext's mark of the OID failed with 1 (EPERM); the kext's own SPMI write took; and on the halt path the reason went back to 0.
   The board came up as the installed system (boot `{ sec = 1796347385 }`, 09:23:05 local).
2. The refusal is `bsd/kern/kern_newsysctl.c:1862`: `if (from_kernel && !(oid->oid_kind & CTLFLAG_KERN))`. PianoPolicy already works
   around the same rule for its read of `machdep.piano_sleep` (`package/PianoPolicy/PianoPolicy.cpp:376`). The OID as 0069 wrote it is
   `CTLTYPE_INT | CTLFLAG_RW | CTLFLAG_LOCKED` - no `CTLFLAG_KERN`.
3. From a shell the OID is writable: `sysctl -w machdep.piano_restart_started=1` printed `0 -> 1`, and at 180 s the guard reported
   `healthy; restart reason bootloader` - so the mark does stop the guard's health write, and the guard was not the one that cleared the
   byte in (1).
4. Marked from the shell, `shutdown -r now` at 09:29:47 still booted the installed system (`logs/abl-entry-0929.log`, back as macOS at
   09:30:14). This is 0078's rule doing its job: `piano_restart_take_normal` fires when the word is STARTED and unclaimed, and the only
   claimer is `piano_set_restart_reason` - in the kernel. PianoDwc3 writes the PMIC byte through SPMI by itself, so a console reset can
   never claim it, and PEHaltRestart then carries the reason back to normal.

So the asked reason is lost twice: the mark that was supposed to protect it is refused, and even a marked word is not claimed. Every
round that needs ABL has since depended on a hand on the power key or on `fastboot --set-active=a` (used at 09:13 today, retry count
back to 7).

Fix, `patches/k27/0081-k27-piano-restart-word-the-restarter-s-mark-claims-the-word-and-the-kernel-may-write-it.patch`: `CTLFLAG_KERN` on
the OID, and `piano_restart_begin_claimed` (mark + claim in one step) behind that sysctl write. The mark's contract was already "write 1
before a restart reason of your own", so claiming there is the half that was missing; the guard still cannot claim (its write needs the
word at 0) and `piano-reset-to` still writes before any restart begins, so an ordinary `shutdown -r now` keeps taking the reason back to
normal exactly as 0078 measures it. Host test `tooling/k27/piano-halt/test_piano_halt_policy.c` on the Mac: all checks passed, including
the started-unclaimed-takes / claimed-stands pair (lines 109-111).

Built, to be run: `kernel-k273-0081-s0001-native.macho` `c81abfbde0b6eeda...` (27671936 bytes). Nothing on the tablet carries it yet -
an ESP write needs ABL, and ABL entry is the thing this repairs - so the next write still needs one ABL entry from the retry budget
(7 reboots, each spending one `slot-retry-count:a`) or from one press of the power key. After it is installed, phase 2 of every write
round, `switch-round.ps1`, `slot-rearm.ps1` and the cold-start legs stop needing a person.
