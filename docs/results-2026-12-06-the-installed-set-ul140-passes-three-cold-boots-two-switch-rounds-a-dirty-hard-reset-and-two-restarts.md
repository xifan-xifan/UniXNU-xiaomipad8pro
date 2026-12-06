# The installed set ul140-failover600 passes three cold boots, two Android-macOS-Android rounds, a dirty hard reset and two restarts (2026-12-06)

Everything below was read on the set now installed, `ul140-failover600.img` `279a3619...`, with `boot_a` =
`df6d5a18...` (kernel 0089, `piano-restart-failover=600`). The numbers are the round logs, not a summary of them.

## 1. The rounds

`acceptance-rounds.ps1 -Prefix ul140acc`, log `logs/ul140acc-rounds.log`, ends `20:02:13 | rounds done, failures=0`:

```
cold1 PASS marker c9e957b7c3b72074f81612ef742d4298 read back, boot 1796557031 after 1796556875
cold2 PASS marker 16ac24cef0785be8955b0104fbe9ec56 read back, boot 1796557395 after 1796557236
cold3 PASS marker afd1c3120c3de6405f22d9087a9676a1 read back, boot 1796557765 after 1796557601
sw1-android target check exit code 0 PASS ; sw1-macos target check exit code 0 PASS (marker a70ed0ee687cb94cf49016f560d594cf)
sw2-android target check exit code 0 PASS ; sw2-macos target check exit code 0 PASS (marker 42bd4f09d2533dbb4934b461a19e7d63)
```

Each cold boot writes a marker on the Data store before the restart and reads the same MD5 back afterwards with the boot
number advanced, so the three rows are also the persistence-across-restart proof, and the two switch legs each flashed the
other side's selector into `boot_a`, came up in HyperOS, flashed back and came up in macOS with the marker readable again.
The A/B bookkeeping is intact at the end of it (`slot a: successful=yes unbootable=no retry=6`), which is what
`slot-rearm` exists to keep true.

## 2. The hard reset, with a writer busy across it

`hard-reset-round.ps1 -Marker ul140acchard1 -Dirty`, log `logs/ul140acchard1-hard.log`, ends `DONE-HARDRESET`:

```
20:03:05 | writer lines before reset: 2000
20:03:05 | reset: COM5
20:03:34 | gone after 5 s -> reset seen
20:04:35 | macOS back 61 s after the reset
20:04:39 | writer after reset: 2117
```

The console `reset` runs PEHaltRestart and then PSCI SYSTEM_RESET with no sync and no unmount, so the file systems came
down mid-write as they would on a power loss, with 2000 unsynced lines in flight. The board was back in the same installed
macOS in 61 s without a host touching it, the writer's file came back with 2117 lines (grown, not truncated), and every
marker written on this set since `ul140-pre` was listed with its MD5. What this still does not prove is the silicon-level
case: a real watchdog bite needs a boot whose args carry `piano-boot-guard-ping=0`, which no published image has, so the
round proves recovery from an unsynced reset and nothing more.

## 3. Restarts, for completeness

`normal-restart-round.ps1 -Tag ul140nr2 -Tries 2 -UptimeFloor 240 -FailoverFloor 600` on the same set: back in 146 s and
99 s, `tally: pass=2 ... fail=0 of 2`, no failover and no host rescue. See
`docs/results-2026-12-06-a-normal-restart-self-heals-in-about-two-minutes-and-the-round-had-never-waited-for-the-board-to-go-down.md`.

Still open on this set: the daily-use legs (GPU device list, widget content host, the fullscreen and flip A/B, the touch
legs, and the audio graph) and then `acceptance-summary.ps1`.
