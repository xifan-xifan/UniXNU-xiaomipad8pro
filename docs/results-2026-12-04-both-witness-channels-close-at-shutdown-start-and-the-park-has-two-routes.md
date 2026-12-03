# 2026-12-04 03:0x: both witness channels close at shutdown start, and the park has two routes

Follows `results-2026-12-04-an-immediate-shutdown-sometimes-stalls-and-the-next-boot-parks-in-abl-fastboot.md`. That file
said launchd waited 60 s, killed the tail, and then the reset did not finish. The shutdown log says something different, and
the two ways to watch a stall from inside macOS both stop before it begins.

## Reading one shutdown out of the persisted log

`tooling/native/shutdown-window.sh` and `tooling/native/shutdown-tail.sh` (new) cut a single shutdown out of
`/var/db/diagnostics`. Three things cost an hour each and are now written in the scripts: `log show --end` is not honoured;
the store is not strictly ordered across boots, because the clock comes from `droidvm-utc` at every boot, so a window has to
be cut in awk instead of stopping at the first line past it; and the level column in compact style is one or two characters
(`Df`, `E`), so an anchored grep silently matches nothing.

## What the stalled shutdown actually does

For the park at 01:57:46 (board clock 09:57:46, `logs/stall-witness-1204-023033.log` names it a stall: 16 reports before,
17 after):

    09:57:46.118 shutdown initiated by shutdown[2585]<-sshd-session ...
    09:57:46.118 [system:] waiting for the pre-reboot tasks before proceeding
    09:57:46.119 E pre-reboot: non-boot task posix_spawn() failed: 2: No such file or directory
    09:57:46.119 BOOTOUT_SEMI_ACTIVE_SERVICES -> BOOTOUT_ACTIVE_SERVICES
    09:57:46.126 BOOTOUT_ACTIVE_SERVICES -> BOOTOUT_SERVICES     <- last transition, ever

The launchd lines quoted in the earlier file as "launchd waited its 60 s, then killed the tail" carry the timestamp of the
initiation itself, and `ran for 61227ms` is a process lifetime, not a wait: runningboardd, opendirectoryd, WindowServer and
diskarbitrationd were SIGKILLed in the same second the shutdown began. The 60 s is not a wait before the kills; the state
machine simply never leaves BOOTOUT_SERVICES, and the `shutdown_stall` report is written about 14 s later. That report's
spindump is one 1 s sample taken 2 s after the start, and the processes still alive in it (akd, audioaccessoryd, bluetoothd,
`com.apple.DriverKit-IOUserDockChannelSerial`, securityd) are all idle in `-[NSRunLoop run]` or `__sigsuspend`; launchd's
own shutdown thread sits in `system_override` in the kernel and its stall thread is blocked in `wait4` on spindump. No
uninterruptible wait of ours, as the earlier file already said.

## Neither in-box witness can see past the first two seconds

- A LaunchDaemon is booted out with everything else: `tooling/native/shutdown-witness.sh` + its plist (kept in the tree,
  daemon removed from the board) never created `/Users/Shared/witness.log` across three stalled reboots.
- The console gadget goes away: `shutdown -r now` at 02:41:17, and the resident capture logs
  `02:41:19.962 CLOSED COM5`, `CLOSED COM7`, then `端口不存在`. PianoDwc3 tears the CDC-ACM function down as part of the
  same teardown, so nothing printed after that point can be seen from the Mac.

What does survive a reset: the persisted unified log (up to the last user-space second), the next boot's own console lines,
and the retained reset record. So those are the instruments.

## The park has two routes, and neither is a wedged driver

1. **The restart reason was still `bootloader`.** The boot guard writes SDAM 0x48 to 0x04 at EARLY_BOOT and only back to
   0x00 at the health point, 180 s (patches/k27/0063, lines 383-391). Read live on this boot:
   `armed; restart reason bootloader; health at 180 s (now 96 s)`. The park at 02:41 came from a boot whose last console beat
   was `[120s]`, i.e. restarted at about 122 s, before that write. ABL is then doing exactly what it is told.
2. **The slot budget.** cold-boot-round.ps1:28-31 records it: every macOS boot spends one `slot-retry-count:a` and only an
   Android boot marks the slot successful, so a run of macOS reboots ends with ABL marking A unbootable and waiting for a
   host. Six reboots tonight in one hour is well inside that.

Counter-evidence to "the reason is the whole story": the boot after the 01:58 park printed
`piano-boot-guard: SDAM restart reason 0x00 -> 0x04` (`logs/usb-console/resident/com-1204-0235.log:113`) - it came in with
the reason already normal, and its retained record said `reset-reason: previous boot invalid (unknown reset cause)`, i.e. no
panic, no guard PSCI reset and no requested-reset was recorded. For that one, ABL went to fastboot without our reason byte
asking it to, and the remaining candidate is the reset type (the Gunyah watchdog the guard holds, 32 s bite, is the one
thing that can reset the board without leaving any record).

So the two fixes belong in the boot set and the guard, not in macOS userspace: mark slot A successful from our side so the
budget stops draining, and make a user-requested restart carry `normal` regardless of the 180 s health point. Until then the
tools schedule the restart and the rounds keep re-arming the slot.

## Instruments added, and what they say now

- `daily-checks.ps1` prints `shutdown stalls: N reports, newest ... is M min old` and FAILs under 180 min. Right now: 18 reports.
- `acceptance-summary.ps1` now reads each cold-boot round's own section and FAILs a round that rescued itself
  (`slot: refreshing because ...`, cold-boot-round.ps1:35). Proven on `ul36`: cold1 went PASS to FAIL quoting
  `pre slot-retry-count:a: 4`. No false positives on `ul95fixacc2`.
- `cadence-ladder.ps1` clamps `--Seconds` to 60: `piano-frametime` refuses anything below and exits with its usage line,
  which read as "0 presentations in 0.4 s" at every stage. On the installed set: 114.3 Hz direct flips, copy path
  `flip_lossless=0` 0 clean presentations, 114.61 Hz restored (`logs/ul95now60-cadence-ladder.log`).

## Noise found while reading

- `com.apple.softwareupdated` does not exist here, and Safari plus SoftwareUpdateNotificationManager retry it at 10 Hz,
  about 200 lines a second, mostly what the raw window of any log query is made of.
- PianoA830's `qualLog` prints R3a/R3b roughly once a second (`Adreno830Start.cpp:2942`, gated by `config.qualification607`,
  so it is a behaviour switch and not just a log switch), and two kexts have printf format mismatches that come out as
  `decode: mismatch for [%02x]`: PianoTouch and NativeGopDisplay's `e-gop-display-defer`.
