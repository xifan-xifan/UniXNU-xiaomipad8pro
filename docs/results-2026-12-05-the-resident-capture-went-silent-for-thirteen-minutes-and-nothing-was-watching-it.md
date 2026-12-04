# The resident console capture went silent for thirteen minutes and nothing was watching it

`tooling/native/capture-com.ps1 -Resident` is the capture that makes a session's console readable after the fact: the
fullscreen leg attributes a slow frame by reading the NativeGopDisplay four-hop lines out of `logs/usb-console`, and
`set-carriers.ps1 -ConsoleLog` grades a driver line from the same files. The foreground branch of that script has carried a
guard for a long time, because "a port call can wedge inside the serial driver with the handle held" - and the resident
branch, which is the one that runs between rounds and across reboots, had no guard at all.

Observed on this host on 2026-12-05: `logs/usb-console/resident/com-1205-0111.log` was created at 01:11:53 and held zero
bytes until roughly 01:24, with a 30 s heartbeat configured, while the previous segment had beaten every 30 s for forty
minutes. Restarting the process restored the beats. A capture like that during the morning pass would have produced a
session with no console for the animation attribution, and a next round that could not open COM5.

## The fix, and the two ways it was wrong before it was right

Supervision moved one process level out: the supervisor never opens a port, so it cannot wedge, and it starts a child
(`-Supervised`) that runs the previous resident loop. A child is judged by its own segment file: `Test-ResidentStall`
answers `ok`, `starting`, `unborn` (opened no segment at all) or `stalled` (a segment that stopped being written), and the
supervisor kills and respawns on the latter two. `logs/usb-console/resident/supervisor.log` records every start, kill and exit.

Two failures worth recording, both invisible because the capture runs in a hidden window:

* The log helper was first named `SL`. PowerShell names are case-insensitive and `sl` is the built-in alias for
  `Set-Location`, so every log call ran `Set-Location 'supervisor start, child C'` and failed with "Cannot find drive",
  while the supervisor itself kept working - the file simply never appeared. It is `SupLog` now.
* The predicate was typed `[Nullable[datetime]]`, and the values do not arrive as `Nullable` through that binding:
  `.HasValue` answered nothing and every call returned `starting`, which means a watchdog that could never kill anything.
  It is untyped and compares against `$null`, and the arguments are bound through variables because an empty
  subexpression in argument position can drop an argument and shift the rest.
* The child's segment is matched by `CreationTime`, not `LastWriteTime`: a child that opens a segment and then says nothing
  is precisely the state being watched for, and a last-write filter cannot see it. That mistake hid the first stall test.

## Evidence

`tooling/native/tests/test-capture-watchdog.ps1` (10 checks, all green) loads only the predicate, never the capture, grades
the four states, and pins the shapes that would make the guard useless: one level of supervision, the child graded by the
heartbeat it inherits, and segment visibility by creation time.

Live, with the limits deliberately tightened (`-HeartbeatSeconds 999 -StallSeconds 25 -WatchSeconds 5`) so a healthy child
would look silent, the supervisor killed and replaced two children in ninety seconds:

```
01:33:26 | child 123524 started
01:33:57 | child 123524 stopped by the supervisor: silent since 01:33:27 (com-1205-0133.log), limit 25 s
01:34:02 | child 117920 started
01:34:32 | child 117920 stopped by the supervisor: silent since 01:34:02 (com-1205-0134.log), limit 25 s
```

With production settings (`-RotateMinutes 40`, default 30 s heartbeat, 240 s stall limit, 20 s watch) the child beats every
thirty seconds and the supervisor's own log shows the pair running. A round still owns the console while it wants it: the
child stands aside on `logs/usb-console/.busy`, and the supervisor only restarts children between segments.
