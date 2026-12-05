# 2026-12-06 - `reboot_kernel` is reached, panics before its first halt stage, and the parked boot keeps printing

Unit `7ccdd855`, installed set `ul130-failoverdiag` (ESP `9b57254e...`, kernel `kernel-k273-0084-s0001-native.macho`,
`piano-boot-guard=180 piano-reset-to=bootloader` on the line, `piano-restart-failover=120 piano-restart-failover-panic=1`
in the ADT tail). Console held by one resident capture (`tooling/native/capture-com.ps1 -Resident`, `live on` asked on COM5,
`logs/usb-console/resident/com-1206-0302.log`).

## What was asked, and when (host clock)

- 02:58:02 the board booted the installed set; `machdep.piano_boot_guard` reads healthy at 180 s, but says
  `restart reason bootloader (kept: piano-reset-to)` - the reason never went back to normal, because 0057's argument keeps it.
- 03:04:21 `launchctl submit -l com.unixnu.restart.ul130rst1 -- /sbin/shutdown -r +1 round-ul130rst1` (`tooling/native/
  restart-timeline-round.ps1 -Name ul130rst1`, new this round).
- 03:08:07 port 2222 refuses three samples in a row. ICMP still answers. The console keeps writing.
- 03:09 - 03:21 the console keeps writing PianoPower/PianoA830/PianoTouch periodic lines with the kernel clock advancing
  (at-us 504 s to 1080 s and beyond). No `fastboot` device, no adb, no ssh. `help` typed on the console is not echoed: the
  monitor's command path is dead, so the reset door cannot be asked twice.

## What the console says about the restart itself

The same shape in two boots, one live and one replayed by PianoDwc3 when the capture reopened the port:

```
[System Event] ... [Subsystem: launchd] Userspace teardown took: 71015 ms
[System Event] ... [Subsystem: launchd] Will be calling reboot(2) with flags: 0x0
reboot: pid 1 launchd opt 0 error 0
piano-restart: reboot_kernel entered, howto 0
Nested panic string:

<end nested panic string>
```

and, in the same retained replay, the panic that the nested one is nested inside:

```
delta thread snapshot count mismatch while capturing snapshots for task 0xfffffff83cba57b0
Nested panic string:
<end nested panic string>
```

Three things follow from these bytes, and they are the whole diagnosis:

1. `reboot_kernel` was reached (0084's line is there), so 0079-0083's machinery had its chance.
2. Neither of 0084's two decline lines and not the `already started` line appears anywhere in the capture, and no
   `piano-halt: begin <stage>` line (0080) appears either: the restart did not get past the first statement of
   `reboot_kernel`, so no halt stage was ever entered and no deadline was ever reached.
3. A panic was attempted inside that first statement and it nested. The nested print carries an empty string, and after it
   the kernel keeps running its kext timers for ten minutes: nothing halted, nothing reset, nothing bit.

`piano-restart-failover-panic=1` is not the panic that fired: 0080 raises it only at the deadline, and the deadline is
120 s after the arm - which was never reached. The diagnostic this flag was installed for therefore produced no backtrace,
and it removed the one exit that is measured to work from this state (`piano_psci_reset()`, 72 s and 73 s back to a prompt
twice on 2026-12-04).

## Two channels that turned out not to exist on this unit

- **The retained pstore console does not survive this reset.** `tooling/native/console-witness.ps1 -Tag wit130` at 02:57
  staged 7 340 032 bytes from `0x9cb00000` after the previous boot's park: no `DBG3`/`DBGR` signature anywhere in it and no
  printable console at all (`logs/wit130-xnu.txt`: `no XNU log (signature 0x92470054)`). Reading a parked boot's last lines
  out of RAM is not available after a reset; only a capture that holds the port can see them.
- **Nothing bit.** The 32 s Gunyah bite (0063/0079/0080/0083 all lean on it) was asked for twice in this state - once by the
  parked restart at 02:43 and once, deliberately, by `tooling/native/park-exit.ps1 -Send` at 03:13:39 - and in both cases the
  board was still printing driver telemetry ten minutes later with no fastboot and no reboot. The PMIC watchdog is not ours
  either: `PianoPower: [1080s] wdog: WD_CFG 0000 timeouts 0000 ... pets 0 (0 failed, not petting) ... the DSP owns the`
  watchdog. Hardware evidence that any watchdog bites on this unit: none, in either direction.

## What was built from this, and what each half is for

- `out/persistent/ul132-normalreset.img` `7f747c18aeb3d50c8544ed5242ceb5a79e54f96a92405417bb58c37a4142b3ae` = ul130 with
  `piano-reset-to` dropped from the `macos` entry. The boot guard then owns the reason word: bootloader until the boot is
  healthy, normal afterwards, so a reset that happens late in a healthy boot comes back into macOS instead of ABL. The
  `macos-diag` (240 s) and `fastboot` entries keep `piano-reset-to=bootloader`, so the escape into ABL is still there.
- `out/persistent/ul133-failoverreset.img` `ab6df823e93a8e3aee642db223ff58fc70abf8193c29b8d8d72ba01e0e6cb187` = ul132 minus
  `piano-restart-failover-panic=1`, i.e. the deadline answers with `piano_psci_reset()` again. Its `macos` line is
  `piano-boot-guard=180` only (700 B) and its ADT tail carries `piano-restart-failover=120`, read back out of the built
  record: `cmdlines/macos`, `boot_args_split/tail` in `out/persistent/ul133-failoverreset.json`.
- Neither is on the board. Both were built on `mac-lan:~/Codex/upstream-tip` with
  `PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855.json ... --switcher --root-part linux_rootfs`, without which the store
  check asks for LBA 117998394 instead of this unit's 117735999.

## Open, in order

1. Something inside the first statements of `reboot_kernel` panics and nests on this kernel, before 0080's first halt stage.
   That is the defect that turns a stalled userspace teardown into a board nobody can reach: fix it, or make the deadline
   reachable anyway, and the parked restart stops being terminal.
2. The 120 s deadline never announced itself even though `piano-restart-failover=120` is in the tail and 0084 makes every way
   out of the arm print. Either the arm ran and its line never reached the console, or it never ran: ul133's restart is the
   experiment that separates those, because a deadline that fires resets the board within two minutes and cannot be missed.
3. Userspace teardown took 71 s and ended in `WAITING_ON_SHUTDOWN_STALL_REPORT` / `WAITING_ON_QUIESCE`. The stall report
   itself (`/var/db/system/*shutdownStall*`, `tooling/native/park-hunt.ps1`) is the next readable evidence, and unlike the two
   above it is readable from a live system.
