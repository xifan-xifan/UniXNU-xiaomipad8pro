# 2026-12-07 — the pianoPkg series against the pinned piano-uefi

Host-side only; nothing was run on the tablet.

`tooling/firmware/build-fd.sh` → `tooling/firmware/setup-mu.sh` applies `firmware/patches/*.patch` onto a worktree at the
`unixnu.lock` pin `piano-uefi = 31545f9392d5f5c2acae14cec2fa3a0aa1de51d4`. Against that pin, `0001` and `0002` apply;
`0007` and `0008` do not, so the FD step of the v0.2.0-dp2 line stopped with
`error: uefi/pianoPkg/Library/DeviceBootManagerLib/PianoFastboot.c: patch does not apply`.

## What the pinned tree actually contains

`uefi/pianoPkg/Library/DeviceBootManagerLib/PianoFastboot.c` at the pin is 755 lines. The combined
`reboot`/`continue` branch is at line 580 and replies `OKAY` before `FbNextReboot`, whose handler (line 612) calls
`gRT->ResetSystem (EfiResetCold, ...)` with no Pogo call on the path; the file contains no `FbQuiescePogo`. The same
755-line/21198-byte file is what the repository serves on its public `unixnu`, `main` and `master` branches
(raw fetch, 2026-12-07), so this is not a stale local checkout.

`0007`'s hunks carry context at lines 736 and 780 and add `FbQuiescePogo` calls around a gate the pin does not have.
It is therefore set aside in `firmware/patches/obsolete/` (see that directory's README): the un-gated reboot it asks
for is the pinned tree's existing behaviour. The Pogo yield the native boot needs is on the UniXNU side
(`firmware/patches/unixnu/0010-UniXNULib-piano-tools-suite.patch`).

## What was ported

`0008-pianoPkg-record-preboot-reset-sites.patch` keeps its intent and was re-cut onto the pinned tree: the
`PianoMenu.c` hunks are unchanged, and the `PianoFastboot.c` reset-site record moved from the upstream hunk at line 802
(an `if (Next == FbNextBoot)` else-branch that does not exist at the pin) to the `case FbNextReboot:` arm at line 611,
marking `PF_FASTBOOT` before the cold reset and clearing it if the reset returns. `piano_fw_halt.h` and `halt_site.h`
are copied into `DeviceBootManagerLib` by `setup-mu.sh`, which is where the `#include "piano_fw_halt.h"` resolves.

The re-cut was produced with `git diff` inside a worktree at the pin that already had `0001` and `0002` applied, so the
hunk offsets are the pinned tree's own, and `git apply` of `0001`, `0002`, `0008` in that order is the check that it
holds. Neither `firmware/patches/0008` nor the pin is a dependency bump: `unixnu.lock` is unchanged.
