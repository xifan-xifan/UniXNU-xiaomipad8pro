# 2026-12-04 03:1x: a restart before the health point parked the board, and the guard had said so beforehand

The acceptance leg "a normal restart heals itself" had never been run on its own. The cold-boot and hard-reset rounds either
never asked macOS for a restart, or rescued a parked board with `fastboot --set-active=a'' and still reported
`failures=0''. tooling/native/normal-restart-round.ps1 runs just that leg: the boot guard's own sentence before the restart,
/sbin/shutdown -r now, and the way the board came back, where a host rescue is graded a FAIL and not a pass.

## The two restarts, back to back

| restart | uptime | machdep.piano_boot_guard before the restart | how it came back |
| --- | --- | --- | --- |
| logs/nr1-normal-restart.log 03:08:43 | about 50 min | healthy; restart reason normal; health at 180 s (decided at 180 s) | macOS by itself (kern.boottime moved, ssh answering) |
| logs/nr2-normal-restart.log 03:10:23 | 75 s | armed; restart reason bootloader; health at 180 s (now 75 s) | PARKED in ABL fastboot after 30 s; --set-active=a, then macOS 73 s later |

The park therefore has a second route besides the ABL retry budget, and this is the one a person hits: the boot guard writes
SDAM 0x48 to 0x04 (bootloader) at EARLY_BOOT and only back to 0x00 at its health point, so a restart asked for inside the
first 180 s tells ABL to wait for a host. A power-off asks the same question with the same word, and plugging the cable back
in hands the board to ABL instead of to the installed system.

The budget measurement still stands beside it: slot-retry-count:a counts down on every macOS boot and only an Android boot
marks the slot successful (logs/usb-console/slot-rearm-1204-024944.log opens with `slot-successful:a = no'' in every round),
so a run of macOS reboots drains it even when the reason is right. Marking the slot successful from the healthy system is
still open work.

One more reading, from the same two boots: after the parked-and-rescued boot the board's calendar said 1795585997 where the
host said 1796325180, about 8.5 days behind. The Data store carries no org.droidvm.run.0.plist, so no settime.sh runs at
boot and the calendar comes from the PMIC RTC alone (k27 0060).

## The fix, and what it leaves open

k27 0078 lets the restart take the reason with it. piano_restart_begin() writes the reason back to normal unless someone
claimed it for that restart, and piano_set_restart_reason() claims it whenever it writes while a restart is under way:
PianoDwc3's `reset fastboot'' (mark, then write 2) still lands in ABL fastboot, the boot guard cannot claim because its write
needs the word at 0, and piano-reset-to=bootloader writes before any restart has begun. A panic before the health point now
reboots the installed system instead of parking, and the bound on that loop is ABL's retry budget.

Host-tested by tooling/k27/test-piano-halt.sh (plain, ASan/UBSan and thread sanitizer), where the restart without a reason of
its own now grades 0 (normal) instead of the reason it inherited. Built as
out/k273/k27-tree/out/k27/kernel-k273-0078-s0001-native.macho, built and host-tested, to be run: the leg passes when a restart
taken before 180 s comes back by itself (pass=1, parked=0) and a restart after the health point still does.