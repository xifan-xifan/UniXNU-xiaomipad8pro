# 2026-12-05 02:15 - the restart this suite keeps waiting for never began: launchd forced `reboot(2)` with opts 0

`ul113acc-cold1` (the first of the three cold boots on the installed `ul113-budget`, sha `9f0af413...`) asked for a normal
restart over ssh at 02:15:02 and the board never came back. It is not a slow boot and not a lost console: the console wrote
the whole story in the ninety seconds after the trigger, and every later leg of the suite (`sw2-*`, `dv1-*`) was reading a
board that had already lost its userspace.

## What the console said

Quoted from `logs/usb-console/ul113acc-cold1-com.log`; board clock runs 8 h ahead of the host clock.

| board time | line |
|---|---|
| 10:15:07.617 | `shutdown DOMAIN_DEACTIVATE -> WRITE_DISABLED`, then `WRITE_DISABLED -> WAITING_ON_COALITIONS`, then `-> WAITING_ON_SHUTDOWN_STALL_REPORT` |
| 10:16:13.571 | `shutdown WAITING_ON_SHUTDOWN_STALL_REPORT -> TIMEOUT` and `Shutting the system down has taken too long. launchd is rebooting (or halting) the system now.` |
| 10:16:13.571 | `(hard reboot) Could not cleanly tear down userspace. Will force a full hardware reboot. (userspace shutdown timed out: WAITING_ON_SHUTDOWN_STALL_REPORT)` |
| 10:16:13.573 | `Userspace teardown took: 71007 ms` |
| 10:16:13.573 | `Will be calling reboot(2) with flags: 0x0` |
| later | `launchd quiesce complete`, then `reboot: pid 1 launchd opt 0 error 0` |
| 02:16 onwards | `PianoPower: [963s] ...`, `[2220s] ...` - the kernel kept counting for the next twenty minutes |

So three separate things, in order:

1. **The teardown stalled.** Some coalition would not exit inside the 5 s window, launchd waited the full 60 s for its
   stall report and then gave up. On 2026-11-28 the same `/sbin/shutdown -r +1` finished its teardown and reset within
   25 s (`docs/results-2026-11-28-normal-reboot-and-data-readback.md`), so the stall is the new thing, not the trigger.
2. **launchd's fallback asked for the wrong thing.** It printed `flags: 0x0` and called `reboot(2)` with `opt 0`, which
   syncs and returns success. The syscall's `error 0` is the reason nothing looked wrong: there is no failed call to
   report, and no restart to arm.
3. **Nothing backstopped it, by design.** k27 0079-0083's failover and restart budget are armed by `reboot_kernel` and
   `piano_restart_begin` (`docs/halt.md`), and neither was reached: an opts-0 `reboot(2)` never enters the restart path,
   so 0082 keeps petting the watchdog and the 32 s bite never comes. This is the "alive but no userspace" park recorded
   twice on ul110, now with the reason written down.

Also worth recording: `reset` on the USB console did nothing at 02:32, and that is expected rather than mysterious -
`pianousb-shell` is a userland root shell (installed `root:wheel`, `artifacts/ARTIFACTS.md`), so once userspace is gone
there is no door left in software. The board needs a power cycle, and no tooling of ours can talk it out of that.

## What changed in tooling

* `tooling/native/restart-evidence.ps1` - `Grade-Restart` reads a capture tail and returns `RESET` (the k27 0069 handler
  line `piano-psci-halt: PE_halt_restart(` is there), `PARK` (launchd's `reboot: pid 1 launchd opt 0` without it),
  `STALL`, `TEARING-DOWN`, `NOT-STARTED` or `BLIND`, plus the `Userspace teardown took: N ms` measurement the fix will be
  judged on.
* `tooling/native/cold-boot-round.ps1` grades the restart it just triggered from the capture tail at the minute mark,
  prints `restart: <state> - <why>`, and exits 3 on a park instead of sitting out nine more minutes for a healthy line
  that cannot arrive.
* `tooling/native/overnight-suite.ps1` stops its remaining legs on that 3, so the ledger says "the board parked" once
  instead of fourteen later legs each saying "board unreachable".
* `tooling/native/tests/test-restart-evidence.ps1` drives the grader with tonight's lines and the 0069 handler line,
  pins the k27 boot banner as *not* a restart, and pins both wirings.
* `tooling/native/set-carriers.ps1` no longer calls an argument `NOT ARMED` on the strength of a boot-argument view that
  is at the 1024-byte clip (`NOT RECORDED` instead, and `weak` in the table); tonight's `piano-audio-guard-recover=3` and
  `native-gop-display-damage=0` are in the ADT tail past that clip and were graded as absent fixes.

## Next, on this board

1. One power cycle by hand: nothing in software reaches a parked board.
2. Re-measure the teardown with the desktop quiet, because the stall is the thing to fix: kill the user GUI session first
   (`launchctl asuser 501 ...`) and compare `Userspace teardown took:` with the 71007 ms above. The candidate that has to
   be A/B-ed is the new audio guard, which is only on this image: a `PianoAudio` that holds its stream through
   `systemWillShutdown` keeps its client from exiting, which is exactly what `WAITING_ON_COALITIONS` reports.
3. Only after the teardown comes back under the 5 s window is `shutdown -r +1` usable as the unattended door; until then
   a cold-boot leg must be judged by `Grade-Restart`, not by its healthy line.


## The next round can already be run quiet

`cold-boot-round.ps1 -Quiet` asks the user session to leave (`pkill -TERM -u piano`) before the restart is asked of the
board, so the teardown has nothing left to wait on; `overnight-suite.ps1 -QuietColds` forwards it to all three cold legs
and `resume-and-accept.ps1 -QuietColds` forwards it again, so the morning run is one command:

```
tooling/native/resume-and-accept.ps1 -Tag ul115resume -Legs all -SkipFlash -QuietColds
```

It waits for the board, takes it to macOS, checks the command channel, then runs the legs and builds
`logs/ul115resume-acceptance.md`. The comparison to judge the fix by is the `Userspace teardown took:` line against the
71007 ms above: anything inside launchd's stall window ends in `piano-psci-halt: PE_halt_restart(1)`, and anything that
still times out is a stalled driver rather than a busy desktop - the first candidate being the audio guard this image is
the first to carry.


## Correction while writing this down: ssh is the launcher that has stalled twice

Point 1 above said the stall was the new thing. Checking the older record first, it is not the stall that is new - it is the
launcher:

| date | how the restart was asked for | result |
|---|---|---|
| 2026-11-28 05:42 | `/sbin/shutdown -r +1 unattended-reboot-test` typed at the **USB console root shell** | reset, back at 05:43 (`docs/results-2026-11-28-normal-reboot-and-data-readback.md`) |
| 2026-11-28 earlier | `shutdown -r now` asked of the board over **ssh** | "no restart action within ~170 s, PianoPower's uptime did not move" - the same open question this night explains |
| 2026-12-05 02:15 | `/sbin/shutdown -r +1` asked of the board over **ssh** | 71 s stall, opts-0 `reboot(2)`, park |

That is two ssh-launched stalls and one console-launched success, which makes the launcher the first suspect rather than the
desktop. The plausible mechanism is that `shutdown` kills `sshd` while it is itself a descendant of that sshd, and launchd's
`WAITING_ON_COALITIONS` then waits on the very coalition the requester belongs to. Nothing here is proven beyond the
pattern, so `cold-boot-round.ps1` grew `-Mode shell`: it types `/sbin/shutdown -r +1 round-<name>` at the console's root
shell and grades the result with the same `Grade-Restart`, so the A/B is one command each way and the console decides it.

Order of experiments on the board, cheapest first: (1) `-Mode shell` on a busy desktop; (2) `-Mode shutdown -Quiet`;
(3) both together. The reading to compare is `Userspace teardown took:` against 71007 ms, and a `RESET` from
`Grade-Restart` is the pass condition.
