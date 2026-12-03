# 2026-12-04 05:4x: the parked restart keeps printing on the console and loses only the console's command path

Measured on the board that has been sitting in the stalled restart since about 04:2x, without touching it and without
restarting anything. It settles two questions and opens one.

## The state, read from the host

The kernel is up: `PianoThermal [4346s]`, `PianoPower [4350s]`, `PianoA830 R3a/R3b` every 5 s, `PianoTouch: frames at
4587 s: 18 reads/s ... contacts 0`, `PianoDwc3: idle: 7255 wakeups in 60 s ... passes busy 4708 open 2547` (raw capture
`logs/com5-now.log`, 1211 lines in 25 s). Nothing process-like prints: the last userspace line in the resident capture is
`sleep[7549] triggered unnest ...` before `### 03:38:24.549 capture end`, and 25 s of live console at 05:39 has no
process messages at all. `tooling/native/find-tablet.py --all` (Wi-Fi, port 2222 - that header records why the USB NCM
link is not the route) prints nothing, so sshd is not answering. `fastboot devices` and `adb devices` are empty.

The asymmetry is per USB port, not per direction (scripts `logs/port-compare.ps1`, output above):

    COM7 (PianoDwc3 port 2, the HID input port):  R -> ok 1 | P 0 1 0 -> ok 2 | ? -> status keyboard 1 pointer 1 commands 2 errors 7
    COM5 (PianoDwc3 port 0, the kernel console):  622185 bytes in, and no reply and no echo to uptime, live off, ?

So host-to-device bytes still arrive and a PianoDwc3 thread still acts on them on port 2, while port 0's OUT path stops
delivering them - `gEcho` would have echoed `uptime` had a single byte reached `execute()`. The device-to-host direction of
port 0 is wide open, which is why the board looks alive on the console and is unreachable through it at the same time.

Why this matters: `reset` is a port-0 console verb (package/PianoDwc3/PianoDwc3.cpp:850, `reset` / `reset fastboot` through
PSCI), and it is the one software recovery proven to bring this tablet back from the parked state. In exactly the state
where it is needed it cannot be typed. k27 0079's deadline reset is therefore not a convenience: for this state it is the
only unattended recovery that exists. A follow-up change worth considering on its own is to keep the console's command
drain running on the callout that already ticks (the idle line shows 7218 timer wakeups a minute) instead of on whatever
path stops here.

The owner's report goes in the same column as `results-2026-12-04-the-flicker-is-a-state-and-a-posted-drag-never-reaches-windowserver.md`:
the panel's flicker stopped by itself around 05:40 while the board was in this state, with no host action and no input
reaching it.

## Where a stalled restart can sit, by line, in the tree that builds this kernel

`/Users/zhangqi/Codex/upstream-tip/out/k273/k27-tree/out/k27/xnu/bsd/kern/kern_shutdown.c`, with 0079's
`piano_halt_log` marking the *end* of each stage (so a stage name is read as "the restart finished X and has not
finished what comes next"):

| line | call | instrumented |
|---|---|---|
| 246 | `IOSystemShutdownNotification(howto, ...StageProcessExit)` | no |
| 266 | `proc_shutdown(TRUE)` | end (266) |
| 271 | `audit_shutdown()` | end (271), only `#if CONFIG_AUDIT` |
| 275 | `unmountroot_pre_hook()` | no |
| 281 | `sync(NULL, NULL, NULL)` | no |
| 286 | `kdbg_dump_trace_to_file("/var/log/shutdown/shutdown.trace")` | end (286) |
| 289 | `IOSystemShutdownNotification(...RootUnmount)` | no |
| 310 | `vfs_unmountall(TRUE)` | end (310) |
| 313 | `IOSystemShutdownNotification(...TerminateDEXTs)` | no |
| 317 | `proc_shutdown(FALSE)` | end (317) |
| 325 | `vfs_unmountall(FALSE)` | end (325) |
| 333 | `count_busy_buffers()` loop, prints `%d ` per pass and `giving up`/`done` | end (345) |
| 355 | `if_down_all()` | end (355) |

The witness will therefore be read like this: `proc_shutdown` means the restart died inside `unmountroot_pre_hook`,
`sync()`, or the two uninstrumented notifications around them (on this build `CONFIG_AUDIT` is off, so `audit_shutdown`
never prints); `shutdown.trace` means `vfs_unmountall(TRUE)`; `vfs_unmountall` means the dext-termination notification,
the second `proc_shutdown`, the second `vfs_unmountall`, or the busy-buffer loop; `bufferclean` means `if_down_all`.
Two files in `package/` mention the shutdown message at all - `package/PianoWifi/PianoWifi.cpp` and `package/include/PianoPowerContract.h` - and `NativeUfs` is not one of them (`rg SystemWill package/NativeUfs` is empty), which is why
the `sync()` window is the widest unlit one: a volume whose driver stopped would be invisible there.

The next kernel candidate should close that gap before it chases a cause: print a `piano-halt: begin <name>` line at
246, 275, 281, 289, 313 and 355 so every one of those calls is bracketed on both sides. That is a ten-minute build, and
it should only be built once 0079's own stage line has come back from `tooling/native/console-witness.ps1`, so the locked
install set (ESP ul97-failover with kernel collection 0079) stays the thing under test.

## One host-side trap found on the way

The resident captures (`tooling/native/capture-com.ps1 -Resident`) held COM5/6/7 and wrote 0 bytes from 03:38 to 05:30,
while a fresh open of the same port at 05:35 took 327 KB in 12 s. Keep the COM ports free for `console-witness.ps1`
during the acceptance chain instead of running residents alongside it; both open the same three ports and only one
session can hold the console.
