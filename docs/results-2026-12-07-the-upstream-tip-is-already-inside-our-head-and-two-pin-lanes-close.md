# The upstream tip is already inside our head, and two pinned lanes close as "nothing to take" (2026-12-07 evening)

`docs/upstream-pins-2026-12-07.md` scanned all 32 pinned sources in the morning. This is the second pass: the
repository's own upstream branches, the pull queue, and the two pin rows that scan ranked highest for the
display and GPU complaints, measured against our own code rather than against the pin.

## Upstream itself has nothing left to give

- `upstream/main` is `f5163c9` ("NativeUfs IRQ race test"), pushed today 15:18, and it is an ancestor of our `main`:
  `git rev-list --left-right --count HEAD...upstream/main` is `2758 / 0`. v0.2.2 came in at `665d0b13` and nothing has
  landed since. There is no merge to do today.
- `lenzhang/openarmboot`: our pin `64a50606` is its `origin/main` tip (`0 / 0` after a fetch). The switcher and the
  spec suite remain ours.
- The pull queue is closed except one: `#2`, `#3`, `#4`, `#5`, `#10`, `#11`, `#12` are closed upstream (the verdicts in
  `docs/results-2026-12-07-the-rest-of-upstream-is-the-pull-queue-and-the-metal-lane-and-only-one-item-was-takeable.md`
  hold), and the one open request, `#14` "ArmCpu: serialize concurrent spiIpiConfigure() RMW updates", is the content of
  our own `patches/armcpu/0008-serialize-spi-ipi-configure.patch` (`0879316c`). Its blob checks still line up
  (`28b1f54877` after 0001-0007, `f1f49b2093` after 0008).

## GopFramebuffer's snapshot-lock pair is not our drag flicker

`d711e8c9..2bb3503f` (19 commits) has the two rows the morning scan pointed at. Read in full:

- `2b9c953` "acquire gSnapshotLock around gDirectDisplay lookup and stop() teardown" guards exactly two things: the
  `extern "C" native_legacy_direct_snapshot()` entry (the diagnostic screenshot that reads the boot mapping) and the
  `gDirectDisplay = nullptr` clear in `stop()`. It makes the lock allocation race-free with a CAS and renames the body
  `snapshotLocked()`.
- `fd3079e` "synchronize direct snapshot with slot pinning and deferred swap retire" adds `NativeSnapshotPin.h`: a
  capture pins the scanout slot so the retire path cannot recycle a buffer the snapshot is reading, plus the state
  machine in `NativeScanReturn.h`. Host tests only (`test_snapshot_pin.cpp`, 387 lines).

Both belong to the capture path; nothing on a mouse drag takes either route. Our own display kext is guarded
differently and earlier: `NativeGopDisplay::stop()` sets `fCopyStop` under `fCopyLock`, wakes the slot waiters, and
unregisters `fShotOid` (which drains an active handler) *before* `releaseDisplayResources()` gives the boot mapping
back, and the shot readers take `fCopyLock` and answer `gopshot::BusyReason::copyLock` while it is held. The panel
that stops latching -- the symptom that reads as the same complaint -- is the class our timed-present path already
handles, `goptimed::Decision::LatchEscape` at `package/NativeGopDisplay/NativeGopDisplay.cpp:2697`.

Verdict: closed. This pair is a cross-check that our teardown ordering is right, not a fix to take, and it does not
explain the flicker while dragging. That stays open on our own side (swap/compose path, not the snapshot path).

## ArmSmmu4K's four commits are behind what our paged builder already does

`3ba92451..83969cd8` is four commits, 333 insertions across `ArmSmmu4KContext/Live/Program` and their tests. The two
that matter for the GPU SMMU path are `48dbd6c` "allocate page tables on demand" and `9fcf406` "walk each 2 MiB leaf
table once per pass" (their note: 2.2 million spans walked five times through a per-level binary search, 4.8 s of batch
maps under the driver's lock). Their fix is a one-entry `leaf_cache` per pass.

Our tree already goes past both: on-demand tables are the whole design of
`package/PianoA830/kits/ArmSmmu4K/ArmSmmu4KPaged.h` ("a table page is taken from an injected page allocator when a map
first needs it and handed back once it is empty"), and `ArmSmmu4KLive.c:57` replaced the per-leaf binary search with a
forward cursor ("one cursor per range list replaces a binary search for every leaf: lower_bound once per leaf page, then
forward"), which holds for a whole ascending range rather than the last 2 MiB block only.

Verdict: closed, nothing to take. Re-read only if we ever drop the cursor.

## Taken: QcaBluetooth's standard BLE 4.1-5.1 LE event mask

`QcaBluetooth 279e1ca` patches the type-zero controller's default LE event mask from Apple's `0x1f` to `0x0086fa7f`,
because the standard meta-events a BLE 5.x link waits on -- 5 Remote Connection Parameter Request, 6 Data Length Change,
9 Enhanced Connection Complete, 11 PHY Update Complete, 12 Extended Advertising Report, 13-15 Periodic Advertising
Sync Established/Report/Lost, 17-18 Advertising Set Terminated/Scan Request Received, 23 PAST Received -- are masked out.
Our `H4LeMaskPatcher` already ORs bits 6 and 11 into bluetoothd's own mask (which is why `bt-lemask1` logs
`0x101f -> 0x185f`), so the ingest is the wider set as a mode rather than a new mechanism:
`piano-bt-lemask=2` and `machdep.piano_bt_lemask=2`, default unchanged at 1. An event of that set only reaches the host
for a command that asked for the extended path, so the daily line's byte stream is identical to `=1` until something
uses extended scanning or periodic sync.

`package/PianoBluetooth/tests/bt_host.cpp` gained the mode-2 case (every mask that enables LE Connection Complete
becomes `0x0086fa7f`, the one that does not is passed on, only the three mask bytes move); the host test passes on the
desk Mac under ASan/UBSan. The tablet leg is open: a BLE 5.x peripheral reaching GATT with `=2`.
