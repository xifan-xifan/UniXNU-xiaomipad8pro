# A normal restart self-heals in about two minutes, and the round had never waited for the board to go down (2026-12-06)

The restart item had been read as FAIL-4 twice (`logs/ul139nr2-normal-restart.log`: back after 151 s and 138 s, "at or past
the piano-restart-failover deadline"), which would have meant the halt path is broken and only k27 0079's failover timer
saves the board. A control experiment separates those readings, and it says the halt path is fine and the clock was wrong.

## 1. The control experiment: 0079's deadline moved to 600 s and the board still came back in the same time

`ul140-failover600.img` (`279a36192d8fa71a59291a9371440a4492528b27a9b06c8a2949c6cb31d51fcf`) is `ul139-swapwait.img` with one
boot argument changed: `piano-restart-failover=120` becomes `=600`. Same kernel 0089 macho (`c2fbf56b...`), same
`kc-ul139-0089.bin` (`17cae9e2...`), same `boot_a` (`df6d5a18...`), the `macos` entry byte for byte, the store bound to
`linux_data` LBA 117735999-124027647 seed `b2583ea517732505`. `esp-write-round` wrote it and the first boot reported
`live args: MATCH`, `mode: live 120 Hz`, and post slot `retry-count:a 7 / successful:a yes`.

`normal-restart-round.ps1 -Tag ul140nr2 -Tries 2 -UptimeFloor 240 -FailoverFloor 600` then read:

```
19:26:57 |   down after 2s, back macos after 146s from the command
19:27:04 | try 1 : PASS self-healed in 146s, shutdown stalls +0
19:31:51 |   down after 2s, back macos after 99s from the command
19:31:57 | try 2 : PASS self-healed in 99s, shutdown stalls +0
19:31:57 | tally: pass=2 parked=0 restart-hangs=0 failover=0 fail=0 of 2
```

With the deadline six times longer than the observed return, the return cannot be the timer: 100-150 s is how long this
board's own restart takes, and the two 0079 save-events implied by the old FAIL-4 were never save-events at all. 0089's
swapfile wait was therefore patching the wrong hole, as the retained console ring had already suggested.

## 2. What the round was measuring instead of the restart

`Wait-Back` starts its own clock and returns `macos` as soon as ssh answers. In the second right after
`/sbin/shutdown -r now` the old boot is still alive, so one sample read "back in 0 s" (`19:14:35`) and the very next sample
read the unchanged `kern.boottime` and declared FAIL-2 "the board never went through a restart" (`19:18:56`, eight seconds
after the command). A single sample after the command cannot tell a self-healed restart from a board that was never
restarted, so the round now grades the two edges: `Wait-Down` waits for the board to stop answering (or to show up in
fastboot), `Wait-Back` waits for it to answer again, and the graded number is the span from the command, with PASS still
requiring the board's own `kern.boottime` to have moved. A board that is still answering 150 s after the command is now its
own grade, FAIL-6, because that is what an `EBUSY` shutdown refusal looks like from a host.

`tooling/native/tests/test-restart-edges.ps1` pins the order (down edge before back edge) and FAIL-6's existence.

## 3. The ESP door that had the tablet unbootable, and why only a re-arm opened it

Both write rounds first died at maint-session's door: `slot-retry-count:a is 0, so ABL refuses every image with Load Error:
--set-active=a (metadata only)`. `slot-rearm.ps1` only reached for `--set-active=a` when `slot-unbootable:a` read `yes`, and
the flags read `unbootable no / retry 0 / successful no`, so the tool reported a door it could not open and left the tablet
unable to boot anything. It refills at retry 0 or 1 as well now (one retry left is the same stall one boot later), verified
on hardware: `retry-count:a` went 0 to 7, `unbootable` cleared, `slot-success-crc` wrote bit 54 of `boot_a` in both GPT
copies, and macOS came back on its own (`macOS again: ... up 58 secs`). `test-slot-rearm-door.ps1` pins it.

## 4. What is and is not proven on this installed set

Proven on `ul140-failover600.img`: first boot with the record's own boot arguments, `mode: live 120 Hz`, A/B bookkeeping
healthy afterwards, and two normal restarts that returned the board by themselves in 146 s and 99 s with the marker
unaffected and no failover and no host rescue involved.

Still owed on this set, and not transferred from earlier sets: the three cold boots and the two Android-macOS-Android
switch rounds (both PASS on `ul138-restartlock`, `logs/ul138acc-rounds.log` ends `rounds done, failures=0`), and the hard
reset, whose last read is also from ul138 (`logs/ul138acchard1-hard.log` ends `DONE-HARDRESET`, macOS back 61 s after the
reset, restart reason 161).
