# A PMIC-level reset takes the command channel with it, and the console cannot open ABL (2026-12-06, early hours)

Board `7ccdd855`, installed set `ul127-noinject` (boot_a `df6d5a18...`, ESP as staged 19:11:39). Everything below was
measured on this board tonight; nothing here was inferred from an earlier set.

## What the command channel looked like on each door

| time | how the boot began | kernel | USB net `169.254.80.2` | Wi-Fi `192.168.31.98` | ssh 2222 | ssh 22 |
|---|---|---|---|---|---|---|
| 23:19 | host `fastboot reboot` out of ABL | up | answers | answers | **open, root shell worked** | closed |
| 23:40 | console `reset` on COM5 (ended the park) | up | answers | late | closed | closed |
| 23:55 | console `reset fastboot` on COM5 | up | answers | answers | closed | closed |

So the only boot tonight that came back with a command channel came from ABL. Both console-`reset` boots came back with a
healthy kernel (PianoA830/PianoPower telemetry advancing, uptime read to 982 s with no panic and no reboot loop) and both
network interfaces answering ping, and neither had a listener on 22 or 2222. `piano-sshd` is the job that owns 2222
(`tooling/native/piano-sshd/`, `configs/userland.toml`), its plist is `KeepAlive` unconditional and its script waits
240 s for `/var/root/.ssh/authorized_keys` before it starts, so a late Data mount alone should not be able to silence it
forever. Whether the job ran at all this boot is unreadable from here: its `piano-sshd: ...` lines go to `/dev/console`
and `/private/var/log/piano-sshd.log`, both behind the shell that is missing. The CDC-ACM monitor port carries only IOLog
notes - the only prefixes in three captures are `PianoA830 PianoDwc3 PianoKeyboard PianoPower PianoThermal PianoTouch
PianoWifi` - so the absence of `piano-sshd:` there proves nothing either way.

That leaves the acceptance row **a hard reset heals itself** open in a new way: it is not only that the guard parks the
board, it is that after a PMIC-level reset the board presents a working kernel and network with no way in, and the host
has no door left to knock on.

## The parked state, and what the console can and cannot end

- 23:37-23:48 the board was in the state `park-exit.ps1` names `parked-alive`: no ssh, no adb, no fastboot, console still
  writing (`logs/park-exit.log` 23:47:30 and 23:48:55, `logs/ul127acc-cold1-com.log`).
- The door is in this set: `rg -a -c "usb-console reset" out/persistent/ul127-noinject.img` returns 1 and
  `322a3c95` ("dwc3: give the console's reset a backstop") is an ancestor of HEAD, so the two refusals before the needle
  was proven were correct but for the wrong reason (see the tool notes below).
- Console `reset` did end it: the next boot streamed from `PianoPower: [37s]`.
- Console `reset fastboot` restarted the board but **ABL booted macOS instead of fastboot** - `fastboot devices` stayed
  empty through 95 s of polling - which matches the runtime finding that a healthy boot can restart but cannot write the
  restart-reason byte. On this set, serial cannot deliver ABL. The host's only unattended doors are therefore `reset`
  (which lands in macOS) and `fastboot reboot` once something else already opened ABL.

## Two tool facts worth writing down

- `park-exit.ps1 -ImageLeaf` takes the bare leaf name, because the script joins `out\persistent` itself; passing
  `out\persistent\ul127-noinject.img` is answered with "the staged image was not named or not on this host". Worse,
  `Test-NeedleInImage` is a per-byte PowerShell loop over a 1 GiB ESP, which is not a scan anyone should wait for:
  `rg -a -c` answered the same question in 0.6 s. Its own header names `test-park-exit.ps1`, which is not in the tree.
- The monitor port streams at about 35 KB/s, so every `piano-console.ps1` call was handing its caller the whole capture -
  a 20 s look printed about 700 KB. `9f93a967` keeps the bytes in the `-OutFile` and prints the last 20 lines, and leaves
  the no-`-OutFile` path (whose callers match early lines) untouched.

## The account password, since it was asked twice

`dscl . -authonly piano 123456` exits 0 on the running system, and `piano` is in `admin`; the seed phrase is not an
account password at all. Root has no `AuthenticationAuthority`, and `dscl . -passwd /Users/root 123456` fails with
`eDSOperationFailed` (-14483) on this build, so a prompt naming root cannot be satisfied by any password. A GUI prompt
that refuses 123456 is therefore not the stored password disagreeing with the account, and the right it was asking about
is still unnamed: a live `log stream` of `com.apple.Authorization` plus SecurityAgent is the next place it gets named.

## Why the board kept rebooting: the daily boot line carries a restart timer

The boot that came up at 00:22 says it in `sysctl kern.bootargs`: `piano-boot-guard=180 ... piano-reset-after=1200
piano-reset-to=bootloader`, and `machdep.piano_boot_guard` reads `deferred: piano-reset-after=1200 owns the watchdog and the
restart reason`. The build record agrees - `out/persistent/ul127-noinject.json` carries `piano-reset-after=1200`
**in the `macos` entry** (the daily one), 240 in `macos-diag` and 1 in `fastboot` - so a round's diagnostic timer rode into
the daily line through `--diag-reset-after` and every rebuild inherited it, which is the exact hazard
`check-daily-args.py`'s own docstring describes.

Two consequences, both measured tonight rather than inferred: no session on this set survives 20 minutes, and when the
timer bites the board goes to ABL and waits there for a host - which is the `fastboot at power-on, HyperOS never boots`
and the `why do you keep asking me to restart` the owner reported, and why any leg longer than ~19 min on this set loses
the board mid-run.

The gate could not see it: `configs/daily-boot-args.json` forbade two arms and said nothing about `piano-reset-after`, so
the checker printed `PASS` for this record and the acceptance row "the flashed image carries the approved daily arguments"
was green on top of it. The gate now refuses the name at any value (the checker grew `value: "any"`, because a timer set
to 240 is the same mistake the next round inherits), `test-daily-args-gate.py` covers 1200, 240 and the clean line, and the
same command on the installed record now says `MISSING piano-reset-after`.

The image fix is one flag on the daily entry: `tooling/k273/build-k273-esp.py --drop-arg piano-reset-after`.
`piano-reset-to=bootloader` can stay, because a board that hangs and lands in ABL is still a board that can be flashed.

The guard's own bite at ~00:43 is also what brought the command channel back: on that boot `system/com.unixnu.piano-sshd`
is `state = running`, `runs = 1`, `pid 275`, listening on 2222 again. So the missing listener belongs to the two
console-`reset` boots specifically, and that part of the question is still open.

## Next, at the board

1. One power-key hold (10 s) is the only remaining way to ABL. From ABL: `fastboot reboot`, then read
   `/private/var/log/piano-sshd.log`, `launchctl print system/com.unixnu.piano-sshd`, and the Data mount time, which
   together say whether the job never loaded or loaded and died.
2. Make the channel survive the path a user actually takes: whatever (1) names, fix it so a PMIC-level reset comes back
   with ssh on 2222 without a hand, and say which of the two failures it was in the commit.
3. Only then relight the night queue (`logs/_night3.ps1` was stopped at 23:26 with cold1 the only leg attempted, and the
   queue is pointless while the channel is missing) and the ul128 write plan, which needs ABL anyway.
