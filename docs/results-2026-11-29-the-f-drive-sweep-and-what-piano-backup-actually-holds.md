# 2026-11-29 - the scratch-drive sweep finishes on F:, and piano-backup is real

Follows `results-2026-11-29-account-password-and-the-e-drive-sweep.md`. The user
corrected the drive letter: the leftovers to look at were on **F:**, not E:.

## Deleted after hash comparison

Three directories on `F:` were byte-identical to copies already inside
`retained/` in this repo. SHA-256 was compared file by file before removal, and
the retained copy is the one that survives:

| removed from F: | size | retained copy |
| --- | --- | --- |
| `piano-verified-readonly-20261119-073450` | read-only baseline captures | `retained/android-a-slot-captures-20261119` |
| `piano-gpt-boundaries-20261119-075429` | GPT/LBA dump | `retained/gpt-boundaries-20261119` |
| `piano-android-backup-3.0.309-20261119` | userdata tar, 4,202,692,608 B | `retained/android-userdata-3.0.309-20261119` |

The userdata tar in that last pair is exactly 4,202,692,608 bytes in both
places. HANDOFF has always described it as an incomplete partial pull, not a
recovery copy, so nothing depended on the F: instance.

## Kept: `F:\piano-backup`, 184.31 GB, 6298 files

This is the 11-16/11-17 pull of the tablet's **pre-factory-reset** `/data`. It is
the only copy of that data, so it stays where it is; it was not moved and not
deleted. `F:` has 1177 GB free, so there is no space pressure forcing a decision.

The big members, as measured now:

| file | size |
| --- | --- |
| `media\media.tar` | 50.90 GB |
| `data-data\data-data.tar` | 49.21 GB |
| `data-local-tmp\tmp.tar` | 37.93 GB |
| `app\app.tar` | 26.04 GB |
| `adb\adb.tar` | 3.40 GB |
| `user_de\user_de.tar` | 1.65 GB |
| `media\media0_DCIM.tar` | 0.99 GB |
| `v3\data_app_*.tar` | per-app, largest 2.14 GB |

Plus `system\system.tar`, `boot\` (nine partition images), `packages.txt` and the
backup/verify logs.

## Why `verify.log` called five of them corrupt, and why it was wrong

`verify.log` reports `data-data.tar`, `user_de.tar`, `system.tar`, `media.tar`
and `app.tar` as `Unrecognized archive format`, and `tmp.tar` and `adb.tar` as
OK. The five failures are not damage. The puller let the tar subprocess inherit
stderr into the same file descriptor, so GNU tar's warning line

    removing leading '/' from member names

- 39 bytes including the newline - got glued in front of the archive. The
  archive itself starts at offset 39. Reading the first 48 bytes of
  `media.tar` shows exactly that: `removing leading '/' from member names` then
  `data/medi`.

All five were re-opened from offset 39 and all five yield their first member
without complaint:

| archive | first member at offset 39 |
| --- | --- |
| `data-data.tar` | `data/data` |
| `user_de.tar` | `data/user_de` |
| `system.tar` | `data/system` |
| `app.tar` | `data/app` |
| `media.tar` | `data/media` |

`user_de\user_de.fixed.tar` is `user_de.tar` minus those 39 bytes, and lists
5943 entries cleanly - that is the repair already demonstrated on one member.
`repair.log` shows `system.tar` being re-listed after the skip and then dying on
`bad header checksum`, so the skip is necessary but the deep integrity of every
member has not been established. Nothing here has been read end to end.

`v2\` is an aborted second pass: four zero-byte tars whose `.err` sidecar reads
`error: device '7ccdd855' not found`. Harmless leftovers from a run where the
tablet had already dropped off USB.

## `boot\boot_a.img` is not the boot we are running

`F:\piano-backup\boot\boot_a.img` is SHA-256
`019be6f99a1c9a3d3f7d53fec7b7d18f0bff4b7b119422d36b82b7d8f05e53b7`. The Android
`boot_a` installed today is `7c444a2d6aa930cd79e2d48c569f6c891fbaff054c63fc85c3a57fb61c660ac2`.
Different image, so the F: copy is the pristine HyperOS boot from before this
project touched the slot. One more reason the tree stays.

## Open offer to the user

Producing repaired copies of the five tars means `dd skip=39` plus a full verify,
roughly 152 GB of new data. F: has room. Not done yet because it is a batch job
with no deadline, and the recorded offset is enough to read anything in place.
