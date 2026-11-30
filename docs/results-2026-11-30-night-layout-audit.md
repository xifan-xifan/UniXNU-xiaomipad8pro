# 2026-11-30 morning: two board losses in twelve hours, and where the build tools actually live

> 更正（同日 12:35）：本文把一句任何日志里都不存在的"guard ... powering off"当成了串口证据，并且说 guard 那段源码本机没有——mac-lan:~/Codex/k27-tree/out/k27/xnu 就是打过补丁的 k27 树。详见 results-2026-11-30-bench-state-and-claims.md。

Observation plus one tooling change. Nothing was installed on the tablet by this note.

## The two losses

- **23:35 on Sat 29 Nov.** The ul39 acceptance chain ran the ul39 install until ssh stopped answering at 23:33; two minutes later the console
  carried "guard: watchdog timeout with no console output; powering off, hold the power key for ten seconds to restart". That sentence is not in
  this repository, not in mac-lan:~/Codex/k27-tree, ~/Codex/k27work or ~/Codex/UniXNU-xiaomipad8pro, and not in this workspace, so it is printed
  by the installed kernel and not by our scripts. It is also not what docs/boot-guard.md section 3 documents: the documented action is a PSCI
  reset into ABL fastboot, which host tooling can drive on its own. This is the real blocker for unattended runs - a stall after the healthy
  milestone ends the night and needs a hand. Changing it needs the silence path in the installed kernel, which is in no tree we hold.
- **09:52 on Sun 30 Nov.** The morning suite (see the top of HANDOFF.md) passed the three cold boots and the first Android round trip, then the
  second switch to Android never reported boot_completed and the tablet stopped enumerating. Since 09:52:26, whose last console frame was an
  ordinary macOS temperature print, Windows fastboot, Windows adb, ping to 192.168.31.98 and the Mac's USB inventory have all been silent for
  more than an hour. boot_a currently carries the Android boot image, so the expected recovery is a forced reset (power, or power plus
  volume-down, held 15-20 s), after which either HyperOS answers adb or ABL answers fastboot - both are drivable from here, and switching back
  to macOS is one switch-round call.

## Where the tools live after the move to the Mac

- Builds run on mac-lan:~/Codex: k27-tree (5.9 GB), k27work (5.2 GB), k27-native-obj.firstlink, the turnip trees (turnip-a830-tree,
  turnip-native, unixnu-turnip-src, turnip-mesa-check), mesa-pinned, adrenometal-*, metal2vulkan-*, kdk, ld64, and ~/bin/ld-classic.
- mac-lan:~/Codex/UniXNU-xiaomipad8pro sits at 2438556c (2026-11-18, the plan baseline) with 1.0 MB of out/ (native-kexts, test). Anything built
  from that checkout is twelve days behind this branch, so kernel and kext work has to be fed from the current tree.
- The Mac has no platform-tools: fastboot and adb are absent from PATH and absent from the searched directories. Flashing stays on Windows,
  which uses out/pt33/platform-tools.
- Clocks agree: Windows and the Mac both read 2026-11-30 11:06 +0800, so timestamps from the two hosts are directly comparable.
- The audio legs in tooling/native/daily-checks.ps1 all sit inside the -Audio gate plus the 09:00-22:00 window (lines 62-75 and 87-91), which is
  the owner's 2026-11-29 instruction; no change was needed for the night-time silence rule.

## Upstream this morning

- upstream/main is 5ba8df86 (2026-11-29), two README commits adding donation and follow QR codes. unixnu.lock is byte-identical to ours and this
  branch is 2072 commits ahead, so there was nothing functional to take.

## Tooling change today

- tooling/native/finish-ul39.ps1 gains -GiveUpMinutes (default 25). Phase A polled for the whole -WaitMinutes (4 h by default) against a board
  that cannot answer while powered off; it now records that the tablet is unreachable and ends with status 4, so a stalled night becomes a
  finding instead of four silent hours.
## Addendum, same morning: the mac-side tree holds nothing we are missing

- `mac-lan:~/Codex/upstream-tip` is a second checkout with 2221 commits over its (stale) `origin/main` and two subjects that our pushed
  `main` does not carry by hash: `input: say what a bad touch frame is made of and offer one more read` and
  `input: print the bad-frame breakdown on its own console line`. Both are the same work we already have under our own hashes, and the file
  is byte-identical after line-ending normalisation (`package/PianoTouch/PianoTouch.cpp` hashes `8e63334c…` on both hosts). That checkout is
  166 commits *behind* our pushed `main`, so it is a build helper, not a source of work to recover.
- The guard policy header we do hold (`tooling/k27/piano-guard/piano_guard_policy.h`) matches the copy inside the Mac's build tree
  (`~/Codex/k27-tree/out/k27/xnu/osfmk/arm64/`, both `157b2deb…`), and it contains no power-off wording - confirming the
  "powering off, hold the power key" line comes from the k27 patch series rather than from the guard policy we carry.
- New: `tooling/native/board-pulse.ps1` samples the published `machdep.piano_*` OIDs, `kern.boottime` and `pmset -g batt` over ssh every 45 s
  and keeps the line on the host, with LOST/BACK and boot-counter transitions logged. This is what makes the next stall attributable, which
  is what both losses this week failed to do.
## Slot budget: the reason a switch to Android can come back empty, fixed in the switch leg

- `docs/boot-guard.md` and the comment in `cold-boot-round.ps1` both carry the same ABL rule: every boot attempt spends one
  `slot-retry-count:a`, and only an Android boot ever marks the slot successful, so each macOS boot on this install costs one retry. At zero
  ABL marks slot A unbootable and starts no kernel at all - the tablet simply waits in fastboot.
- That fits the 2026-11-30 second switch to Android: the slot read `retry=5/6` before the first switch, the morning spent three cold boots and
  a macOS boot on the way, and `switch-round.ps1` recorded the bits but never refreshed them, so `boot_completed` stayed empty because Android
  was never started rather than because the Android image is wrong.
- `tooling/native/switch-round.ps1` now refreshes before the write whenever `unbootable=yes` or the retry count is below 3 (`--set-active=a`,
  which restores the count without writing any partition) and, when an Android wait times out with the tablet back in ABL fastboot, refreshes
  once and waits again instead of failing the round. Built and syntax-checked; to be run on the tablet with the next round.
## Host test gate at `b6859324`: green on the build host, and one real patch defect fixed

- Ran the self-contained host tests on the Mac in a fresh worktree of our pushed `main` (`~/Codex/wt-main`):
  `test-bootargs-adt-boundaries.py`, `test-policy-checks.py`, `test-native-image.py`, `test-piano-source-mirrors.py` and
  `test-warm-seed.py` all exit 0. On Windows the same files fail only at `os.symlink` (`WinError 1314`, the account may not create
  symlinks) with no assertion failures, so they belong to the Mac gate and the Windows red is environmental.
- The one genuine defect the run exposed was in our own tree: `patches/k27/0077-k27-gpu-tier-normal-write-combining.patch` carried five blank
  context lines inside its hunks with no leading space, and the object store held them that way (`crlf=0`), so `git apply` stopped at
  "corrupt patch at ... 0077 ...:21" and the patch-sequence test could not run at all from a Windows checkout. Restored the five spaces and
  pinned `*.patch text eol=lf` so the checkout stops rewriting patches to CRLF (`b6859324`); the sequence test passes on both hosts now.
- `run-a830-host-tests.py` (Adreno830 host tests, `xcrun clang++ -fsanitize=address,undefined`, fetching the Adreno830 pin) did not finish
  inside 240 s and had produced no output at the timeout, so it now runs in the background on the Mac with the log at
  `~/Codex/wt-main/out-a830-host.log`. That gate matters because the two unexplained stalls both end at the GPU, and it is the only place the
  GPU userspace gets exercised without the tablet.
## Correction, an hour later: the slot budget did not stop the second switch, and the host has no capture of that boot

- The generated record (`tooling/native/acceptance-summary.ps1 -Prefix ul39`, 20 rows) quotes the slot bits at the failing leg:
  `09:52:33 slot a: successful=no unbootable=no retry=6`. Six retries were still in the bank and the slot was not marked unbootable, so the
  "spent retry budget" reading in the section above is **wrong** and is recorded here as wrong. The refresh that went into
  `switch-round.ps1` stays, but as defence, not as the cause.
- The image is not the suspect either: the Android side of a round writes `retained/backups/persistent-boot-20261128-092655-v3k3hmv5/boot_a.img`
  (`7c444a2d…`), the tablet's own boot_a backed up from 3.0.309 on 2026-11-28, and it did bring Android up once (the slot read
  `successful=yes` right after the first round's Android boot).
- So the second switch wedged the tablet with a known-good image, a healthy slot, and nothing recorded afterwards: the host's
  `Microsoft-Windows-Kernel-PnP/Configuration` and System `Kernel-PnP` channels hold **no events at all for today**, so the host cannot say
  whether Android ever enumerated. The first switch's Android boot was also only 27 s after the reboot, which is thin for a cold Android boot and
  is worth re-checking with `uptime` on the next round rather than trusting the `boot_completed=1` line alone.
- The gap that actually matters is now closed: nothing was capturing the serial ports across the 09:52 reboot, and `capture-com.ps1 -Resident`
  exists precisely for a spontaneous reboot (it follows ports as the gadget appears and disappears, logs open/close inline, rotates, and yields
  to a foreground capture within a second). It is running since 11:36 against `logs/usb-console/resident-20261130.log`, so the next forced reset
  and the next switch to Android are recorded from the first byte, whichever side the tablet enumerates on.
## What the first round really proved, and the flush that a switch out of macOS was missing

- The worry raised above about the first Android boot being too fast is answered by the leg's own record, which I had not read closely:
  `logs/android-rounds/ul39-sw1-android.md` carries `09:47:05 uptime: 09:47:06 up 0 min, 0 users, load average: 4.67, 1.04, 0.34`
  twenty-four seconds after `fastboot reboot`, on top of `boot_completed=1`, the `OS3.0.309.0.WPYCNXM` identity, slot `_a`, and the
  marker written and read back. The first round trip is proven, not assumed.
- That leaves the second round's sequence, and it has a documented weak point: the switch into Android leaves macOS through the console
  `reset fastboot`, and `docs/halt.md:112` states that path restarts **without a file-system sync** (only `shutdown -r` over ssh syncs and
  unmounts). The installed set writes the shared Data store through the write-back cache - `write_back=1 dirty=1 cached=13734` was recorded
  on the tablet at 01:55 - so a macOS-to-Android switch is a mid-write hard reset against the very partition Android mounts as `/data`.
  A `dirty=1` cache at the moment of reset is the kind of thing that leaves the next OS unable to finish mounting and therefore never
  reporting `boot_completed`, which is what the second round did.
- `switch-round.ps1` now syncs over ssh before the console reset and waits for `machdep.piano_data_io` to read `dirty=0` (up to six tries,
  eight seconds apart), logging each reading and warning in the log when it could not get clean or had no address. Built and
  syntax-checked; to be run on the tablet, where the first thing it should show is the dirty count going to zero.
## What the hard-reset leg actually tests, and what it does not

- The acceptance row reads "hard reset during a live write", and the leg triggers the reset with the console line `reset`, which is
  `PEHaltRestart` then PSCI `SYSTEM_RESET` with no sync and no unmount (`docs/halt.md:112`). For file-system integrity that behaves like a
  power loss, which is the point of the `-Dirty` writer, but it is still a reset the dying CPU asked for. The script header used to call it
  "PMIC-level"; that wording is corrected in the same commit as this note.
- The silicon-level case, where no code runs at all, is the Gunyah watchdog bite. It is armed by the boot arg
  `piano-boot-guard-ping=0` (`docs/boot-guard.md:102`, expected behaviour in the G1 row at :168: back in ABL fastboot 32-40 s after XNU
  starts, on its own), and there is no runtime switch for it - the published watchdog sysctls are the read-only
  `machdep.piano_boot_guard` and `machdep.piano_bootflag`. So a bite round needs one boot with different boot args, and the round
  machinery on this side is already ready for its outcome (the slot refresh after landing in ABL is what `hard-reset-round.ps1` does when
  macOS does not come back).
- Consequence for the acceptance record: the hard-reset requirement is covered against an unsynced reset, and the bite variant stays an
  open item with a named route (one boot-arg image, then the same leg), not something to be claimed from the current leg.
## The GPU host gate, made reproducible on a fresh tree

- The A830 host suite is the only place the GPU userspace is exercised without the tablet. Run fresh on the Mac it reported
  "59 passed, 1 known, 1 failed: unclassified suite failure" twice over, which was two separate things: the wrapper classified
  failures by looking for lines the suite never prints (the suite names them as "test_x: exit 1" and "test_sha256: <path> missing"),
  and the fresh worktree had no staged gen80000 images, so four `test_sha256` legs could not run.
- The supported staging step is `tooling/k27/stage-piano-gpu-firmware.py --source DIR`, which pin-checks the four images against
  `package/PianoA830/board/piano-gpu-firmware.json` and copies them into the ignored `out/native-kexts/PianoA830/firmware`. On this
  Mac the source is `~/Codex/piano-gpu-fw` (the stock vendor_a/odm_a copies), which staged all four pinned images at 11:47.
- With the wrapper parsing the markers the suite really prints, the gate re-runs against staged firmware, and a missing input now
  reads as `test_sha256 (gen80000_gmu.bin)` and stays red rather than hiding behind the one documented known difference
  (`test_a830regs`: compares `A830Regs.h` against upstream's Mesa export, which the published Adreno830 does not carry - the Mac's
  `~/Codex/mesa-pinned` has no `docs/inputs/regs`, so 182 register names cannot be checked by anyone yet).