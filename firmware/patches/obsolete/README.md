Obsolete at the pinned piano-uefi.

`tooling/firmware/setup-mu.sh` applies `firmware/patches/*.patch` (non-recursive) onto the worktree at the
`unixnu.lock` pin `31545f9392d5f5c2acae14cec2fa3a0aa1de51d4`, so a file in this directory is not applied.

0007 removes the Pogo-quiesce gate from `fastboot reboot` and `fastboot continue` in `pianoPkg`. The pinned
revision has no quiesce gate to remove: its `uefi/pianoPkg/Library/DeviceBootManagerLib/PianoFastboot.c` is
755 lines, its `reboot`/`continue` branch replies `OKAY` and resets without touching Pogo, and it declares no
`FbQuiescePogo` (checked against the pinned commit and against the repository's public `unixnu`, `main` and
`master` branches, whose `PianoFastboot.c` is the same 21198-byte blob). The patch's hunks are written against
a larger `PianoFastboot.c` (context at lines 736 and 780), so applying it at the pin fails outright. The
behaviour 0007 asks for is what the pinned tree already does, so it stays here as the record of that decision.
The Pogo yield that the native boot does need lives on the UniXNU side: `firmware/patches/unixnu/0010-...`
wires the Tools Suite and the PianoFastboot USB yield in `UniXNU.efi`.
