# 2026-12-12 06:30 the retry budget was one boot from refusing the slot, and every macOS boot was spending it

## What was wrong

`slot-retry-count:a` read **1** (logs/usb-console/slot-rearm-1212-062250.log 06:22:59) with `slot-successful:a = no`.
ABL spends one retry of Android slot A on every boot attempt that does not end with the slot marked successful, and our
macOS boots are exactly that: ABL starts them, the boot_a selector hands over to k27, and nothing ever comes back to tell
ABL that slot A worked. So each macOS boot in the last two weeks had been burning a retry, and at 0 the firmware refuses
the slot and waits in fastboot for a host - the park shape this suite kept hitting (see
docs/results-2026-12-05-the-authors-switch-tool-audited-line-by-line-why-the-local-leg-writes-only-boot_a-and-where-the-slot-success-bit-belongs.md
for why the bit belongs in the GPT attribute, not in a fastboot verb we do not have).

## What was written

One unattended pass of `tooling/native/slot-rearm.ps1 -Board <link-local>`, no key press, no hand on the tablet:

- `--set-active=a` refilled the budget: retry 1 -> **7**, unbootable stayed `no`. A/B metadata only.
- `tooling/persist/maint-session.py maint-boot map backup slot-success-crc check maint-exit --new-backup`, `exit=0`
  (out/persistent/session/session.log 82961-83309): both LUN 4 GPT copies verified against fresh read-backs before the
  write, **9 bytes** computed to differ - entry 13's attribute quadword and the two CRCs, protective MBR untouched -
  then `lun4-gpt-backup-entries-bit54` (7f577ac76d835a80), `lun4-gpt-backup-header-bit54` (45492a275cf3e705) and
  `lun4-gpt-primary-bit54` (64a51c637b3d81d5) each written and read back equal to the computed bytes; `sgdisk -v`
  "No problems found" on both LUNs; final read `boot_a attributes 0x7f000000000000: bit 54 set`.
- Rollback if ever needed: `maint-session.py rollback slot-success-crc` (backup entries, then backup header, then primary,
  each read back). The verified copies are on the NAS and in `out/persistent/session/lun4-gpt-*.img`.

The tablet was back in macOS at 06:30:33 with the daily set unchanged (`fastboot reboot`, no image written; boot_a was
only read to prove it still matched the written image).

## What it changes for the acceptance

The three cold boots and the switch legs can no longer walk the budget to zero on their own, so a park during the
acceptance is a fault to be read rather than a bill coming due. The rounds themselves record the before/after values
(`switch-round.ps1:148`, `cold-boot-round.ps1:39`), and the next switch leg is the proof that a macOS boot leaves the
count alone now.

## The other thing that round caught

`ul242-cold1` aborted at 06:36:58 with "no tablet on the LAN ... and no -Board given" on a board whose root pipe was
answering that minute. `tooling/native/find-tablet.py` reaches the USB address through `win-user-pipe.py`, which opened
COM6 with no handshake, so it died on the resident console capture holding the port - the failure board-address.ps1
documents from 2026-12-08, in the one caller nobody had fixed. `win-user-pipe.py` now makes the same `logs/usb-console/.busy`
handshake and retries the open (d80e61c5); `find-tablet.py` answers 169.254.191.147 in 3.6 s with the capture running.
