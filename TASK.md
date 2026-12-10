# TASK.md - current state (2026-12-11 06:1x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, unattended Android<->macOS switching (no button presses, no
new confirmations, no new backups). Running log: HANDOFF.md, newest entries at the end. Line: `ul224-keeprace` (ESP `b4a5c039...`,
kc `kc-ul224.bin` `905b4e5c...`), on the tablet and booted into a logged-in desktop; boot_a holds the selector
`ul145-selector-sealed.img` (`a3dd49b0`), so macOS is the default boot and HyperOS boots on the one-shot flag.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset self-heal; desktop
and full-screen video without churn; input (both touch axes and the cover touchpad, pointer cadence and axis direction); network;
audio; Data persistence.
Graded now: `ul224-cold1/2/3` PASS (marker, console `reset`, marker md5 identical after a new boot epoch, session up); the same
marker read-backs also grade cross-boot Data persistence five times over; two Android<->macOS rounds, four legs, every `target check
PASS`, with the macOS-side marker intact after each trip and the Android-side marker intact across the return; `shutdown -r now`
self-heal into a GUI session; `slot-successful:a yes` with the retry budget steady at 3. Hard reset is graded as the cold legs,
because a console `reset` reaches the board through `piano-halt: console-restart` with no userspace teardown and the boot reports
`reset-reason: previous boot invalid`. Still zero: the input round (needs a hand on the glass), audio, full-screen video without
churn, and the network item, which has a stall to explain.

The question now
The chain has a bottleneck with a length. One 10 s period of a running frame source on the installed set: 219 swaps submitted (21.6 Hz), programmed in 1.8-4.2 ms, then held a mean of 25.4 ms (max 32.3) before being completed, because `native-gop-display-defer=2` waits for the copy thread to report the job - in the same period in which the driver made no copies at all (3472 flips, 3 copies, `0 copies mean 0 us`). The app's display link reads 22.18 Hz against a 120 Hz target, which is the present *completion* rate: the client is paced by completions, not starved of a tick. 27.3 recycles a CoreAnimation page only when the swap *after* it finishes (`docs/drivers/m120-throughput.md:167`), so the tax is paid twice over, and 1/45 ms is the 22 Hz both ends of the chain report. The panel takes 9.493 new surfaces a second (854 in 90 s, p50 83.335 ms) and every frame still returns `presentedTime` 0, so the flip ring is the only present count. Write-up, with the period quoted in full and the A/B pre-registered: `docs/results-2026-12-11-the-present-round-trip-is-45-ms-and-25-of-those-milliseconds-are-a-swap-waiting-for-a-copy-thread-that-never-copies.md`.
Secondary: the cold3 boot lost all TCP (~15 min in, ICMP alive, Wi-Fi counters moving) and came back only on a reset; the 55 s
ICMP+TCP probe writes `logs/ul224-net-probe.log` and stops after three misses, which also happens while the board is in Android.
Owner-visible faults still open: white controls invisible until hovered, and the three blank desktop plates.
## Board and habit notes that still hold
Board: `mac-lan:~/Codex/pb.sh '<cmd>'`, `cd ~/Codex && bash board-run.sh <file-relative-to-Codex>` (LAN 192.168.31.98:2222,
per-boot link-local from `tooling/native/board-address.ps1`). Build on the Mac: `~/Codex/ul220-kext.sh` (PianoDpu + B1b host
tests), `<tag>-kc.sh`, `<tag>-esp.sh`, scp the `.img` and `.json` back, then `esp-write-round.ps1 -ESP <name>.img -Expect <sha>
-Tag <tag> -ViaFastboot`, which publishes the ledger from the record. After pushing here: `git fetch fork && git merge --ff-only
fork/main`, and `git checkout --` any scp'd file the merge complains about. Switches: `switch-round.ps1 -To android|macos` with the
marker flags; `cold-boot-round.ps1 -Marker X -Name X -Mode console`. Measurement traps found tonight: `sample` needs `-file`
(a bare path is a usage error that writes nothing), Safari opened with `-g` does not animate (background rAF is throttled), and
`ps %cpu` averages over process lifetime. `note()` truncates at 480 bytes. Audio only 09:00-22:00 unless the owner is at the tablet.

## Then, in order
1. `sample` runs as root with `-file` (the 06:1x claim that it cannot is corrected in `docs/results-2026-12-11-nothing-in-the-driver-is-late-so-the-30-hz-the-clients-see-is-the-tick-we-stop-when-nothing-moves.md`). Use it on WindowServer during the defer A/B only if the A/B leaves the 25 ms unexplained.
2. The 25 ms, without a boot argument (that channel cannot carry one any more): a flipped swap's completion travels submit to the copy worker, then `fJobDone` to the work loop, and while the direct lease is held the worker's idle wait is a 16 ms deadline sleep rather than an uninterruptible one (`NativeGopDisplay.cpp:5189-5198`) - a mean of 22-25 ms with a max of 32 ms is that rhythm, not a 25 ms of work. Instrument it with a runtime sysctl, which is the channel that does reach a driver: time from `fDeferStart` to the worker taking the job and from there to `jobDoneAction`, and count the jobs settled with no copy. Then decide whether a flipped swap should settle its serial on its own latch instead of round-tripping through a polling worker.
3. The map, not the clean: `workUs` (the flip thread before the flush) measures 10.325 ms p50 per flip while `clean_skip=1`
   has already taken pixel-clean to ~1 us, the run holds 3 backing surfaces, and the report reads `surface maps: 0 prepared
   read-only`. Make a repeated flip reuse its mapping (a small map cache keyed by surface, bounded by `machdep.piano_dpu_snapshot`'s
   `maps`/`evictions` and `gopgpu::needsRepair`), graded on `piano-frametime`'s new `work_ms` p50 (10.325 ms now) and the
   link cadence (22.36 Hz now, `/Users/Shared/piano-frametime-work` on the board, build in `out/piano-frametime/` on the Mac).
4. The owner-visible faults: the ink ladder with the bilibili control family, the chronod plates, and the blank desktop widgets.
5. The list that needs a hand: touch axes and the cover touchpad (the axis flip is a gate in `esp-write-round.ps1`), pointer cadence
   and direction, audio in the allowed window, full-screen video without churn - and the network stall, which the probe may catch
   on its own timeline.
6. Restart the resident serial capture before any round that wants COM5: `logs/usb-console/resident/com-1211-0637.log` has held 0 bytes since 06:37, so nothing was being captured during the ul229 and ul227restore2 rounds (driver reports came over ssh instead, which works: `log show --predicate "sender == \"NativeGopDisplay\""`).
