# Two-way switch rounds on the daily set, 2026-11-28

Unit `7ccdd855`, HyperOS 3.0.309 (`OS3.0.309.0.WPYCNXM`, Android 16, `25091RP04C`) on one side and
native macOS 27.3 on the other, both from slot `a`.  The installed set is the daily one:
`boot_a` macOS `out/persistent/boot-piano-macos-persistent-v6-sealed.img`
`df6d5a18f27054e69a394810e2b4d3452818d428cbed8795ea0b11641c5b1f30`, Android `boot_a`
`retained/backups/persistent-boot-20261128-092655-v3k3hmv5/boot_a.img`
`7c444a2d6aa930cd79e2d48c569f6c891fbaff054c63fc85c3a57fb61c660ac2`, ESP left alone
(`out/persistent/esp-mac-trial.img` `42eae0f9893f50ad5839e6cedc4fb58930cc617549240b05e69743acfb74e5e5`).
A switch is one `fastboot flash boot_a` plus a reboot; `userdata`, `super` and `metadata` are never
touched, so the only question each leg has to answer is whether the other side's data survived.

Both sides were verified through the route that works without buttons: Android over adb, macOS over
root SSH on `en0` port 2222 (the USB NCM return path still freezes device-to-host, see
[rtc-ncm](results-2026-11-28-rtc-never-consulted-and-the-ncm-tx-stall.md)).

## Round 1 — Android to macOS to Android

| time | leg | result |
| --- | --- | --- |
| 23:16:4x | flash Android `boot_a`, reboot | adb up 23:17:01, `boot_completed=1`, `/data` on `dm-56` 376 G |
| 23:17:40 | write `/data/local/tmp/ul16-rt1-android.txt` | md5 `3c011a9344e8721f1f8277db39835a90` |
| 23:25:30 | console `reset fastboot`, flash macOS `boot_a`, reboot | `kern.boottime` Sat Nov 28 23:25:53, `sw_vers` 27.3 |
| 23:35:2x | read back the three cold-boot markers | all three unchanged (see below) |
| 23:36:09 | write `/Users/piano/Desktop/ul16-rt1-back.txt` | md5 `cad386644c342a95e01b31f5aa7fd9c1` |
| 23:36:38 | `adb reboot bootloader`, flash Android, reboot | adb up 23:37:12 in 22 s |
| 23:37:12 | read back `ul16-rt1-android.txt` | **intact** `3c011a9344e8721f1f8277db39835a90` |
| 23:37:12 | write `ul16-rt2-android.txt` | md5 `f0ed8043cad5bcee7411fe785931e3b7` |

## Round 2 — Android to macOS to Android

| time | leg | result |
| --- | --- | --- |
| 23:37:40 | flash macOS `boot_a`, reboot | `kern.boottime` Sat Nov 28 23:38:04 (24 s to the kernel) |
| 23:43:4x | read back the cold markers and `ul16-rt1-back.txt` | all four unchanged |
| 23:43:53 | write `ul16-rt2-macos.txt` | md5 `17de8a4a25e24494a9aaf6b2e3405d1c` |
| 23:44:36 | console `reset fastboot` | ABL fastboot at 23:44:46 |
| 23:44:49 | flash Android `boot_a`, reboot | adb up 23:45:12 in 23 s |
| 23:45:12 | read back `ul16-rt2-android.txt` | **intact** `f0ed8043cad5bcee7411fe785931e3b7` |
| 23:45:13 | write `ul16-rt3-android.txt` | md5 `6b5c8249af81834e181ea1a71962a93d` |

Markers on the macOS side, unchanged across every leg (written during the three cold boots):

| marker | md5 |
| --- | --- |
| `ul15-cold1.txt` | `5f3d08cb6e0e4e3b6086da83cfe9af44` |
| `ul15-cold2.txt` | `413793c4f5e692f2069fda3f50b1d507` |
| `ul15-cold3.txt` | `0865133eafe2c86f852ecfea59206b5b` |
| `ul16-rt1-back.txt` | `cad386644c342a95e01b31f5aa7fd9c1` |

So: two complete Android-->macOS-->Android rounds, each side's files read back byte
identical after crossing the other OS, plus the three cold boots recorded in
[the cold-boot record](results-2026-11-28-cold-boots-recorded.md).

## What ABL does to the slot around a macOS boot

Recorded on every leg. `slot-retry-count:a` stayed at **6 across two macOS boots** and two Android
boots, which confirms the bit-54 fix: a macOS boot no longer spends a retry. The successful bit
behaves as expected in the other direction only:

| moment | successful:a | unbootable:a | retry:a |
| --- | --- | --- | --- |
| after the macOS boot of 23:25:53 | no | no | 6 |
| after the Android boot of 23:37:12 | yes | no | 6 |
| after the macOS boot of 23:38:04 | no | no | 6 |

macOS never sets the successful bit, so the slot always looks "tried but not confirmed" while macOS
is running. Nothing depends on it today (`--set-active` is not used and the slot stays bootable), but
a future ABL that treats an unconfirmed slot as a failed boot would flip this design, so it is
recorded here rather than assumed.

## Timing that the unattended loop depends on

- Android is on adb 22-23 s after `fastboot reboot`.
- macOS: kernel at +24 s, port 2222 answering at about +5.5 min, root shell usable at about +6 min.
  `wifi-verify.ps1` waits 300 s and then polls, which has been enough on every round.
- `reset fastboot` on the USB console reaches ABL in about 10 s once the boot guard is healthy.

## Two traps found on the way

- Moving `retained/backups/usb-dev-key/dev2` onto the repo inherited `Authenticated Users:Modify`,
  and Windows OpenSSH then refuses the key outright (`Permissions ... are too open`, `Load key ...:
  bad permissions`) *after* the server has already accepted it. That reads as "the shell is not
  ready" and looks like a slow boot. Fixed with `icacls dev2 /inheritance:r /grant:r "$env:USERNAME:F"
  /grant SYSTEM:F`; the ACL is now `SYSTEM` and the user only.
- `ArrayList.Add` returns the new index, so a bare `$rows.Add(...)` in a logger prints `0`, `1`, `2`
  into every run log. Cast to `[void]`.

## Tools added for this

- `tooling/native/wifi-verify.ps1` — wait for the tablet after a PC-side boot, check a list of
  `name=md5` expectations, write the next marker, log to `logs/wifi-rounds/`.
- `tooling/native/android-round.py` — the same on the Android side over adb.
- `tooling/native/switch-round.ps1` — one leg end to end: find which side the tablet is on, get to
  ABL without a button (`adb reboot bootloader` or the console's `reset fastboot`), pin-check the
  image, flash `boot_a`, reboot, verify, log to `logs/switch-rounds/`. Round 2's Android leg ran
  through this script; the macOS leg of a future round takes `-To macos`.

## Still open before the acceptance can be called done

- Normal restart versus a hard reset: the cold boots used `shutdown -r +1`; a forced reset has not
  been done on this set.
- Daily-use items from plan v2: hardware decode (single frame and continuous playback) and the
  touch axis re-test after the invert-Y change, plus the known `watchdogd` crash loop, the
  263-runnable-process load figure, `NativeGopDisplay swap_wait 0xe00002d5` black flashes, and the
  RTC that is never read.