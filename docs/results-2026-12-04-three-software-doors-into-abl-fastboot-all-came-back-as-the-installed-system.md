# Three software doors into ABL fastboot, each measured on the installed set in one evening

ul110-audioguard is built, hash-verified on both hosts, and cannot be written: the ESP is only writable from ABL fastboot
(macOS has no raw UFS node), and the installed kernel will not take a restart reason asked for from the running system. Three
different asks were tried, in order, and all three came back as an ordinary boot of the installed system:

1. 22:25 - `tooling/native/esp-write-round.ps1` phase 2, the console verb `reset fastboot`. The board restarted and came up as
   macOS; the next boot's own record says it: `machdep.piano_boot_guard: healthy; restart reason normal`. This is the
   behaviour already written up in `docs/results-2026-12-04-the-console-reset-lost-its-reason-twice-over.md` (the kext's mark
   of `machdep.piano_restart_started` is refused with EPERM, and even a word marked from a shell is not claimed, because the
   only claimer is `piano_set_restart_reason` in the kernel).
2. 22:32 - `tooling/native/switch-round.ps1 -To android`, which resets into ABL and asks ABL's selector for the other slot.
   `FAIL: the tablet did not reach ABL fastboot inside 120 s`: the selector needs the same reason byte.
3. 22:35 - the boot flag, written from the running system, with no console verb at all: `sysctl -w machdep.piano_bootflag=1`
   took (`0 -> 161`, and SDAM offset 0x49 went `00 -> a1`, read back through `machdep.piano_sdam_survey`), followed by
   `shutdown -r now`. The next boot was the installed macOS again - the USB gadget that came back is `VID_1209&PID_0001\PIANODBG`
   with its CDC ports and `UniXNU piano network`, which is PianoDwc3, i.e. macOS; no Android USB function ever enumerated, and
   `adb devices` stayed empty for the whole 10-minute budget. The flag was cleared again (`machdep.piano_bootflag=3`).

What this means for the plan, stated plainly: the repair for the lost reason is the restart-word claim of k27 0081/0082, and it
ships inside the set that cannot be flashed without that door. Only a hand opens it once - force a power-off (hold power
15-20 s) and power on into fastboot - after which `tooling/native/esp-write-round.ps1 -FromAbl` writes the set and the
console verb should carry its reason from then on. `tooling/native/android-door-chain.ps1` keeps the sequence and its
evidence for anyone re-reading this, and its FAIL-B branch puts the flag back so a failed attempt never leaves the board on
the wrong slot.

Side observation while the board was reachable: since ~22:27 the Wi-Fi ladder sometimes fails its first pass (`FAILED at stage
504: level 5 stopped before the firmware was ready`) and comes up on a later pass (level 8, `en0 ... up 1, running 1`), so a
cold start can look unreachable for a minute or two. Nothing in this round was flashed, and `piano-audio-live` still shows the
guard verdict is absent, so the carrier read for the sound fix is still pending on `ul110`.