# 2026-12-12 07:16 three cold boots and two Android<->macOS round trips passed, and the retry budget stayed put

All seven legs ran unattended - no key press, no confirmation, no new backup - between 06:39 and 07:16.

## Cold boots (marker written, rebooted, read back byte-identical, console healthy)

| round | trigger | verdict | marker |
| --- | --- | --- | --- |
| ul242-cold1 | `shell` (the line typed at the root pipe) | PASS 06:44:45 | `f5e35eda229071fdbc454009fd0e0a5f` |
| ul242-cold2 | `detached` (handed to launchd) | PASS 06:57:37 | `d1a17e8003a0d533c2bf53178448cb3e` |
| ul242-cold3 | `shutdown -r +1` | PASS 07:03:46 | `6d2f79b5e02bea879058c3f2c2bbef69` |

`logs/ul242-cold{1,2,3}.log`, each ending `### round ... PASS marker ... read back, healthy console`. On the last boot the
guard reads `healthy; restart reason normal; health at 180 s ... 42 pings, longest gap 10.0 s`.

## Two Android<->macOS round trips

| leg | target | verdict | what was proved |
| --- | --- | --- | --- |
| 07:03:47 | android | PASS 07:04:48 | `sys.boot_completed=1`, `ro.build.version.incremental OS3.0.309.0.WPYCNXM`, `ro.boot.slot_suffix=_a`, `/data` mounted 376 G, marker `ul242-sw1-android.txt` written and read back |
| 07:04:48 | macos | PASS 07:10:10 | selector image (`ul145-selector-sealed.img`, `a3dd49b0...`) flashed, boot-flag reader `PIANO-UEFI-SEL1` found at byte 37490832, macOS up 07:05:25, marker `ul242-sw1-macos.txt` read back |
| 07:10:10 | android | PASS 07:10:53 | HyperOS up again, marker `ul242-sw2-android.txt` read back |
| 07:10:53 | macos | PASS 07:16:16 | macOS up again, marker `ul242-sw2-macos.txt` read back |

After both round trips the three cold markers still read the same md5s as before the first Android boot, so the macOS Data
volume survived two writes to boot_a and two Android sessions untouched. `logs/switch-rounds/1212-07*.md`.

## The A/B bookkeeping, which is what used to park the board

`slot a` at the four legs' doors: `yes/7` (07:04:18) -> `yes/6` (07:04:59) -> `no/6` (07:10:26) -> `yes/6` (07:11:04).
Two macOS boots sat between the first and last read and the budget moved by nothing - before today it lost one retry per
macOS boot and left `slot-successful:a = no` behind it (it read 1 at 06:22:59, one boot from ABL refusing the slot; see
docs/results-2026-12-12-the-retry-budget-was-one-boot-from-refusing-the-slot-and-every-macos-boot-was-spending-it.md).
`successful` is `no` after a leg that re-flashed boot_a because a fresh flash arrives that way, and the next Android boot
sets it back to `yes` - both readings in the table are that pair. The remaining honest caveat: an Android boot still spends
one retry (7 -> 6), which is stock ABL semantics for a slot that has to be re-verified, and `slot-rearm.ps1` refills it
without a hand on the tablet if it ever matters.

## What the first two attempts cost, and the fixes

`ul242-cold1` at 06:36:58 and `ul242-cold2` at 06:46:49 both died on "no tablet on the LAN" while the board was reachable:
the root-pipe helper opened COM6 without the resident capture's marker handshake (d80e61c5), and a capture stopped with
`Stop-Process` left `.busy` naming a dead pid, so the resident capture kept the ports by its own staleness rule.
`find-tablet.py` now reads the gadget's binding straight off this machine's neighbour table (MAC `02-50-49-41-4E-*`, no port
handover at all) and `win-user-pipe.py` clears an abandoned marker (6ba2080b).

## Still not accepted

Hard-reset (held power key) recovery, the in-tablet boot menu, touch polarity, and the white-on-translucent controls all
need a person at the tablet. The transition-gap measurement has a new instrument (`gop-flip-sampler` now also samples the
DPU's own `frames=`, f1e47102) but no board run yet.
