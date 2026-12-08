# 2026-12-08 - the switch taken on the tablet carried the file, and the return leg had been reading the other OS

Board work, unattended: no key press, no fastboot write, no PC-side reboot. The installed macOS entry
(`out/persistent/ul176-cursorquiet.img`, sha256 `0d0b1325...`, kernelcache `50bdbc82`, booted 11:47:09) asked for a
one-shot Android boot through the SDAM boot flag and `boot_a` (`out/persistent/ul145-selector-sealed.img`, `a3dd49b0...`)
carried the reader that spends it.

## The round trip

- `logs/device-switch-ul176sel1dv1-android-115656.log`: from macOS, `flag before: flag 0x00` then
  `request once-android: flag 0xe1: default macOS, next boot once: Android`; the restart was asked of launchd only after
  `machdep.piano_boot_guard` reported `restart reason normal`, because a restart that begins inside the guard window parks
  the tablet in ABL and the selector never runs. At 11:59:27 `boot_completed=1`,
  `ro.build.version.incremental = OS3.0.309.0.WPYCNXM`, `ro.boot.slot_suffix = _a`. The flag left the OS side, so HyperOS
  booted because the reader on `boot_a` consumed it, not because anything was flashed.
- `logs/device-switch-ul176sel1dv1-macos-120935.log`: from HyperOS, an Android marker was written, then
  the plain `reboot` (one-shot already spent) handed the tablet back to the selector default, macOS, at 12:10:04.
  `machdep.piano_bootflag` reads 0, so the flag is not sticky, and the macOS file written before the switch came back
  byte-identical: `283dfab866732505a135bc3f5037e228` written at 11:56:59, read back at 12:10:55.

That is one Android to macOS to Android round trip through the device-side menu path with a file that survived both boots of
macOS, on the set that is installed now.

## Why the acceptance row could not see it

`tooling/native/acceptance-summary.ps1` grades the switch-to-macOS row by pairing `marker written: <md5>` from the newest
android log with `read back ...: <md5>` from the macos log. Both suites invoked the return leg with `-ReadMarker`, and in the
macos direction that parameter reads HyperOS (`/data/local/tmp`), not the macOS Desktop file that the android leg writes.
The pair therefore never existed and the row could only ever say the boot happened.

- Both legs now travel through `-MacReadMarker`, and the return leg writes its own Android marker
  (`<prefix>-dv2-macos`) so the next round trip has something to check on the HyperOS side
  (`tooling/native/board-window-suite.ps1`, `tooling/native/overnight-suite.ps1`).
- `device-switch-round.ps1` now records the digest of every marker it writes under `logs/markers/<name>.md5` and compares
  any later read against that record when the caller did not pass `-ExpectMd5`; an explicit digest still wins, and a
  mismatch exits with the same codes as before (2, 6, 7). Before this, four read sites only compared when a caller
  happened to thread a digest through, so a leg could report `done` while the carried file was silently different.
