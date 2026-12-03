# 2026-12-04 02:00 an immediate shutdown sometimes stalls, and the boot after it waits in ABL fastboot for a host

The acceptance item "a normal restart comes back on its own" was being carried by the cold-boot rounds, and those rounds
reboot with `shutdown -r +1` and, when they find the tablet in fastboot, run `fastboot --set-active=a` and reboot again.
That recovery is in `tooling/native/cold-boot-round.ps1`, so a round can report PASS for a boot that only returned
because a host touched it. `tooling/native/reboot-mode-probe.ps1` grades a plain reboot by what answers first - a fastboot
device means the board is waiting in ABL, ssh means it is back in macOS - and takes the recovery out of the verdict.

## What was measured, with the board otherwise idle

| run | reboot form | outcome |
|---|---|---|
| 01:35:57, 01:38:20, 01:40:57 | `/sbin/shutdown -r now` | PARKED after 16 s, 31 s, 17 s; each needed `--set-active=a` + reboot |
| 01:28:06 | `/sbin/shutdown -r now` | PARKED, recovered the same way |
| 01:51:46, 01:53:46 | `/sbin/shutdown -r now` | back in macOS after 74 s, 83 s |
| 01:57:44 | `/sbin/shutdown -r now` | back in macOS after about 50 s |

So an immediate restart is not reliably self-returning, and time since boot is not the discriminator: the three parks at
144-289 s of uptime are mixed with a clean return at 144 s and clean returns at 93 s and 289 s.

## The stall is the discriminator, and macOS says so itself

`/Library/Logs/DiagnosticReports` holds six `shutdown_stall_*.shutdownStall` reports for 2026-12-03 at board-clock
06:19, 06:45, 06:53, 08:16, 09:28 and 09:38. The last two belong to the 01:28 and 01:38 parks above - 09:28 and 09:38
board time are 01:28 and 01:38 here - and the clean reboots above left no new report. The 08:16 report is the one that
preceded cold3 waiting in fastboot at 00:24. Every park we have seen is preceded by a stall, and the boot guard of a
board that came back from a park reads `restart reason bootloader` where a clean return reads `restart reason normal`.

The launchd lines of the 09:38 stall say what the 60 s was spent on - services that would not quit:

    09:38:22 [system/com.apple.runningboardd] exited due to SIGKILL | sent by runningboardd during system shutdown, ran for 61227ms
    09:38:22 [system/com.apple.opendirectoryd]   ... ran for 61766ms
    09:38:22 [system/com.apple.WindowServer]     exited due to SIGABRT during system shutdown, ran for 61303ms
    09:38:23 [system/com.apple.diskarbitrationd] ... ran for 62015ms

launchd waited its 60 s, killed the tail, wrote the stall report, and the reset never finished cleanly: the next thing
the tablet does is show ABL's fastboot. Decoding the report (`spindump -i <file> -stdout`) shows no uninterruptible
driver wait - the only kernel samples of ours are one or two in `NativeUfs` - so this reads as a service that does not
exit in time rather than a wedged driver, and naming it is the next step: `tooling/native/park-hunt.ps1` reboots until
it catches a park with a board-side `log stream` running, because a host-side stream over ssh delivers nothing when the
board dies mid-write (tried 01:48, `logs/shutdown-stream.txt` is empty).

## What this changes

- The acceptance table's restart rows should name a recovered park instead of only the PASS. A reboot that needs a host is
  not the same machine behaviour as one that returns in 80 s, and the owner pressing Restart would see the tablet sit at
  the fastboot screen.
- Until the holdout is named and fixed, the tools that reboot should schedule it (`shutdown -r +1`), which produced no
  stall in today's chain legs, and the ESP's policy for a slot already marked `slot-successful:a: yes` should be to boot
  it rather than wait for a host - that part belongs to the boot set, not to macOS.
- `slot-retry-count:a` fell 7 -> 5 during these attempts; each `--set-active=a` puts it back to 7, which is why the day
  could keep going. A park with the count at 0 is the case where only the PC can open the door
  (`docs/results-2026-12-03-the-a-b-retry-budget-ran-out-mid-chain-and-only-a-host-refresh-opens-the-door.md`).
