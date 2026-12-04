# The parked restart answers with its log and not with a command, so the second door is now tried by the pass and not by hand

The unattended plan has one human step left in it, and this is it: a restart that stops after the processes are killed leaves
the kernel alive with no userspace, and nothing on the host can restart it (
`docs/results-2026-12-04-the-console-monitor-goes-silent-in-the-parked-restart-so-the-unattended-door-needs-the-power-key.md`).
That file left one thing open, because it was written from a window in which the port returned no bytes at all: PianoDwc3
answers `reset fastboot` on its monitor port and that verb sets the PMIC restart reason before restarting
(`package/PianoDwc3/PianoDwc3.cpp:850`), which is a door needing no hand at all. This round measured whether that path is
reachable in this state, with an instrument rather than by typing at it.

## 1. What the port does, on the same boot, an hour later

At 21:02 the port opened and replayed the retained log plus the live counter threads - `PianoA830`, `PianoPower`,
`PianoThermal` - with the boot at 31398 s, so the kernel and its timers were running. The line `reset fastboot` went in, and
the kernel printed nothing in reply and did not echo it; uptime kept counting (31423 s to 31445 s across the exchange) and
the network stack still answered. At 21:2x the same exchange, and a deliberate unknown command as a token, produced the same
thing: no `unknown command: <token>` line, which is the reply a live handler cannot skip. So the distinction this state
needs is not alive-or-dead but **output path alive, command path gone**, and any reading taken from the port's bytes has to
say which of the two it measured.

## 2. The instrument, and the two ways a naive reading is wrong

`tooling/native/monitor-door.ps1` sends a token command and only calls the handler alive when the kernel repeats that token
back - nothing in a replay could contain a token from this exchange. It then asks for `reset fastboot` and reads the reply
from the line where our own typed command stands alone. Both anchors matter:

* opening the port replays the whole retained boot log, which in a retried pass contains an older `restarting` and an older
  `restart reason: bootloader` - read from the whole capture, a mute handler becomes a door that opened;
* the kernel's own replies can begin with the command (`reset fastboot: SDAM write failed (2); not restarting`) and counter
  lines contain the probe word (`PianoPower: ... uptime=31423565`), so a prefix anchor lands inside the reply instead of
  before it.

Verdicts are `landed`, `refused` (the handler is alive and said no: PMIC write failed or unknown verb), and `silent` (the
port replayed and nothing answered). `tooling/native/tests/test-monitor-door.ps1` runs all three against fixtures made here,
including the replay trap.

## 3. What the pass does with it now

`tooling/native/resume-and-accept.ps1` no longer exits the moment nothing answers on fastboot, ssh or adb: in exactly that
branch it tries the door once (`-MonitorPort COM5`), and a `landed` verdict makes it wait for ABL fastboot and `fastboot
reboot` - which touches no partition - and continue the pass. A board that answers as `macos`, `android` or `fastboot` never
sees the verb, so a healthy boot cannot be restarted by this. The primary fix for the park stays k27 0082 (the restart
carrying its own watchdog, already in the `ul105-restartwdt` set waiting to be written); the door is the fallback for a park
that predates it, like tonights.

Host side: `test-monitor-door`, `test-checklist-wired`, `test-glass-arm` green. On this board the door reads `silent` with a
`dead` probe, so tonight still ends where the earlier file said it would - one hand on the power key.
