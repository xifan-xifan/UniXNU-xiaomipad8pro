# The console monitor goes silent in the parked restart, so on this unit the unattended door still needs the power key

The restart that the installed set (ESP `ul102-rootuuid`, k27 0078) takes when macOS is asked for it stops after the
processes are killed: the network stack still answers, `sshd` does not, and the board sits there. Earlier work recorded that
the kernel monitor answers in that state (`docs/results-2026-12-04-a-shutdown-restart-left-the-kernel-alive-with-no-userspace-and-the-monitor-will-not-rea.md`),
and `tooling/native/burn-retries-to-abl.ps1` uses that as its fallback door. On 2026-12-04 evening the door did not open, and
what it does instead is worth recording because the whole unattended plan hangs on it.

## 1. The state, read three ways

`ping 192.168.31.98` answers (ARP `02-50-49-41-4e-01`, the gadget's own MAC), `tcp/2222` is closed, `fastboot devices` and
`adb devices` are both empty. So the kernel is up, userspace is gone, and ABL is not in play.

## 2. `reset` on the monitor is taken, and the board still does not restart

At 19:2x `tooling/native/piano-console.ps1 -Port COM5` (PianoDwc3's port 0, the monitor) replayed live counter lines, so the
kernel was alive at `uptime 25634 s`; the line `reset` was echoed. `execute()` in `package/PianoDwc3/PianoDwc3.cpp:850` would
have printed `restarting` and then `PEHaltRestart returned ...`; the retained capture shows the counter threads running to
`25909 s` and then the console going completely quiet - the shutdown notifications quiesced the threads that write it. The
board did not restart before, during, or after that silence.

## 3. Ten minutes later nothing answers on any port

At 19:36 a direct `SerialPort` session on COM5 (with the `.busy` handshake that the resident capture honours) opened
cleanly, sent `help`, `live off` and `uptime`, and read back **zero bytes** in each 4 s window - no echo, no monitor reply.
The three ports are not interchangeable, and only one of them could ever take `reset`:

| port | Windows | what lives there | what it answered |
|---|---|---|---|
| 0 | COM5 | the kernel monitor (`PianoDwc3.cpp:779` `help`, `:850` `reset`) | nothing, zero bytes |
| 1 | COM6 | the user pipe `/dev/pianousb`, which needs `piano-usb-shell=1` and a userspace reader (`PianoDwc3.cpp:1122`, `:1026`) | nothing |
| 2 | COM7 | the HID injection port, whose parser answers `err <word>` for a word it cannot parse (`HidInput.h`, `hidReply` at `PianoDwc3.cpp:2607`) | `err verb`, to `help` and to `uptime` alike |

`err verb` is therefore the injection parser refusing a word it has no verb for; it is not a monitor reply, and COM7 has no
`reset`. That is why the burn pass logged
`monitor: ` with nothing after it: the fallback is a silent no-op on this unit in this state, not a slow reply.

## 4. What follows

Both software doors into a fastboot boot are therefore closed on the installed set: `reset fastboot` fails with EPERM until
k27 0081 is installed (`docs/results-2026-12-04-the-console-reset-lost-its-reason-twice-over.md`), and the monitor no longer
answers in the parked state. The restart watchdog that k27 0082 carries (`out/persistent/ul105-restartwdt.img`) exists to
close this exact hole, and it can only close it once it is installed - so until ul105 is on the ESP, a held power key remains
the one step no script can take. The acceptance pass is accordingly a single watcher
(`tooling/native/watch-and-resume.ps1 -Tag ul105wdt -ESP out/persistent/ul105-restartwdt.img ... -Legs all`), which writes
the ESP from macOS the moment the board answers and runs the legs, so one keypress starts everything else.

Do not read `PianoPower ... restarts 2` as a reboot: that field is the charge policy's kick count
(`fLink.st.kick_count`, printed at `package/PianoPower/PianoPower.cpp:2661`).
