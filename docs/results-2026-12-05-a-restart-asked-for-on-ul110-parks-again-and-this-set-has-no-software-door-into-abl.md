# A park of ul110 ended in ABL fastboot, and it was ABL that decided it: the A/B retry budget is the door

Measured 2026-12-05 00:30-00:4x on the installed set (`ul110-audioguard`, kernel `kernel-k273-0082-s0001`).

## What happened

`shutdown -r now` over ssh at 00:30:10. From 00:31 on the unit kept a live kernel console (`PianoPower`, `PianoA830`,
`PianoTouch` at their normal period, uptime still counting), ssh's port 2222 answered with no banner and then timed out during
the banner exchange, and neither `adb devices` nor `fastboot devices` ever saw it. The capture for that boot carries **no**
`piano-halt:`, no `piano-restart-failover:` and no `piano-restart-budget:` line, so the restart sat where 0082 leaves a restart
that keeps being petted: the stage reporters never advanced, and `proc_shutdown`'s and `bufferclean`'s rounds are what keep the
32 s bite away. This one ended by itself at about 00:38, and it did not end in macOS: `fastboot devices` began answering with `7ccdd855 fastboot`
and ABL's own bookkeeping read `current-slot: a`, `slot-retry-count:a: 0`, `slot-successful:a: no`, `slot-unbootable:a: yes`.

The restart was asked for by `tooling/native/android-door-chain.ps1`, started by accident when I passed it `-?` - that argument
is not a help flag for this script, it is positional, and phase A ran. The chain's own `-?` story is in
`logs\ul110-android-door.log`; the run was stopped by hand in phase B so that the Android window could be spent on the set that
is actually in flight.

## Why nothing the running system can reach asks ABL for fastboot

(The byte that would do it is unwritable from userspace; the retry budget above is what actually opened ABL.)

* `piano_set_restart_reason()` (k27 0057, the only writer of the SDAM byte 0x48 = 2 that makes ABL show fastboot) is static and
  has three callers, all of them decided before userspace runs or at the reset itself: `piano_reset_init` (`piano-reset-to=bootloader`
  in the entry's line), the boot guard, and PianoDwc3's `reset`. `grep` finds no `SYSCTL_` handler for it, so nothing reachable
  from ssh can ask ABL for fastboot.
* `machdep.piano_bootflag` is a different SDAM byte (0x49, observed `00 -> a1`) and is not what routes the boot: with the flag
  reading 161 the next three boots all came back as the default `macos` entry, which is why phase B of the door chain has never
  seen adb.
* The three doors measured on 2026-12-04 - the console's `reset fastboot`, `switch-round`, and writing `machdep.piano_bootflag` -
  all came back as the installed system (docs/results-2026-12-04-three-software-doors-into-abl-fastboot-all-came-back-as-the-installed-system.md).

The upstream install skill says the same thing from the other side: the owner's escape is power + volume-down held 15-20 s, which
always reaches ABL fastboot because ABL is never written (skills/install-piano-macos/SKILL.md §97). So the unattended plan stops
pretending otherwise: the image is built and verified, `flash-on-arrival.ps1` sits watching for the unit in fastboot, and one key
hold anywhere in the window turns into a flashed ESP, a readback, a boot and a carrier read with no further hand.

## What this park is evidence for

This is the first park watched end to end with the console ledger intact, on a set whose kernel holds 0078-0082. It is the shape
0083 bounds: past `piano-restart-failover`'s instant the restart's own pets stop, the two `piano-restart-budget:` lines print the
stage and the overrun, and the bite ends the boot into the installed system. That witness is owed on the panel with 0083 on the unit.

## The door this opens, and what it costs

Nothing in the running system asks ABL for fastboot (see below), but ABL itself gave it: the repeated parks spent slot a's 3-bit
retry budget, `slot-unbootable:a` went to `yes`, and ABL stopped booting the slot and waited in fastboot for a host instead. That
is hands-free entry into ABL at the price of the retry budget - which is also the state `docs/persistent-boot.md` §7 and
`tooling/native/slot-rearm.ps1` describe as "one cold boot from stopping on its own", so it has to be repaired after every use:

| read | before the repair | after `fastboot --set-active=a` |
|---|---|---|
| `current-slot` | a | a |
| `slot-unbootable:a` | yes | no |
| `slot-retry-count:a` | 0 | 7 |
| `slot-successful:a` | no | no (k27's `slot-success-crc` step sets it, with both GPT copies backed up first) |

`--set-active=a` was used with the slot already current, which is what makes it slot-neutral rather than the switch the upstream
skill warns against (skills/install-piano-macos/SKILL.md §278); `slot-successful:a` is left to the repo's own GPT step because
`abl_check` accepts `no` and the ESP write's backup gate does the rest.

## The maintenance session carried two sets in one ABL window

`maint_boot` reuses a live maintenance shell ("a maintenance shell is already answering on PIANO_MAINT_HOST: no fastboot boot")
and the idle limit is 3600 s, so one ABL window is enough for a session that stops, changes its mind about which ESP is wanted,
and runs again. That is how `ul113-budget` (k27 0083) went on while `ul112-damage0` was the set the round had started with: the
first run was stopped inside its read-only `backup` step and the second run continued with the same shell, the same backup set and
`slot-success-crc` added to the step list.