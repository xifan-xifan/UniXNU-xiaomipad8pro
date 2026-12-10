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
The ceiling has a number and a place. One boot, the DPU flip ring and its own cadence line: a 60 s frame source hands the panel 474 new surfaces (7.896 Hz),
p50 83.336 ms - exactly ten 8.333 ms periods, 0 off-grid - and the DPU says `arrive p50 67171 us` against `work p50 10500`. Two thirds of every frame is spent
before the flip is asked for, and WindowServer sits at 1.9 % of a core while it happens, so it is a wait rather than a backlog. Retired with evidence: the
copied-frame story (`flips=24584 lossless=21519 copies=4`) and the parked-GPU story (`mhz=734` mid-window against `mhz=160` idle). The lease A/B, 60 s a stage,
same source: drain proof +640 hits and +644 `ring-not-drained`; owner proof +828 hits, zero lease refusals, +2717 leases acquired and +4071 `cur-retiring`, so
the owner proof lets the offer through and loses the frame one step later, when the client asks to write into the surface being leased
(`NativeAdrenoVm.cpp:833`, `:1173` answer `kIOReturnBusy`). Requests reaching the DPU per 60 s: 1944 drain, 1414 owner.
Also measured, still unexplained: the client display link fires 30.5 times a second on a panel whose mode, preferred range and `IOMFBDisplayRefresh` all say 120
(both proof stages, the same number), and every submitted frame returns `presentedTime` 0 (`zero_presented_time: 1828` of 1828) - which is why `piano-frametime`
can only be graded through the flip ring. A quiet desktop holds Finder at 98.8 % of a core with no log lines at all and kernel_task at 52 %.
Write-up with the tables: `docs/results-2026-12-11-the-panel-takes-a-new-surface-8-5-times-a-second-and-two-thirds-of-every-frame-is-spent-before-the-flip-is-asked-for.md`.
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
1. Get `sample`/`spindump` readable on the board (the rescue bin holds six names today), then 10 s of WindowServer with a frame
   source running and 10 s of Finder on a quiet desktop. The first names the 67 ms wait; the second names what Finder repeats
   without logging it.
2. The coupling, not the argument (`docs/results-2026-12-11-the-stopped-tick-really-was-the-30-hz-cap-and-freeing-it-collapses-presentation-to-three-a-second.md`):
   with `native-gop-display-vbl=1` clients reach 119.93 Hz and the panel falls to 2.974 new surfaces/s with `clean: shown` frozen at
   2184 across a 35 s window. Find the code that lets a composed frame become a presentation only while the tick is idle-stopped
   (`gopcompose::vblIdleStops`, `NativeGopDisplay.cpp:3114`, and the damage path under it), graded on client cadence plus
   `clean: shown` moving together.
3. The direct lease: a leased surface must stop being one the client wants to write, or the retire-and-Busy round trip has to
   end the lease instead of holding it. `cur-retiring` says which of the two it is, and it is now countable.
4. The owner-visible faults: the ink ladder with the bilibili control family, the chronod plates, and the blank desktop widgets.
5. The list that needs a hand: touch axes and the cover touchpad (the axis flip is a gate in `esp-write-round.ps1`), pointer cadence
   and direction, audio in the allowed window, full-screen video without churn - and the network stall, which the probe may catch
   on its own timeline.