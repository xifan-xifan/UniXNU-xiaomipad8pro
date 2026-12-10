# TASK.md - current state (2026-12-11 04:3x)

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

## The question now
13 frames a second, with a stack: `sample WindowServer 6 2 -file /tmp/ws-anim2.txt` during a running WebKit animation puts
`CA::OGL::ImagingNode::render`, `CA::OGL::render_layers`, `CA::OGL::LayerNode::apply` at the top - CoreAnimation's software
renderer holding about one core, consistent with `gpu presenter offered=0 gpu_frames=0`. The console says what the device claims:
`Metal accelerator AGXAccelerator on NativeAdrenoGpu (MetalPluginName NativeAdrenoMetal, CGL publication off (piano-gpu-gl=0))`,
and `machdep.piano_adreno_display_lease: 0` with every term at zero, so the zero-copy GPU-to-display lease has never proved. Both
leadings are upstream-owned (the Metal plugin) or gated on the GPU allocation pool, and `docs/drivers/soft-metal.md` explains the
compositor choice (the first device's `-acceleratorPort`; 0 means SkyLight composites in software). Next evidence wanted: what
`NativeAdrenoMetal` answers for that selector on this build, and what has to be true for the lease's `proof` term to go nonzero.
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
1. Answer the compositor question with evidence: read what `NativeAdrenoMetal` gives SkyLight (accelerator port, command queue) on
   this build, and what upstream's newer Metal translator/adapter would change; say which of the two lanes can actually move the
   13 frames/s before changing anything.
2. The `a shadow handoff that did not latch` closes (two in the ul224 boot, 5000 ms each, the whole remaining `closed 48`).
3. The owner-visible faults: the ink ladder with the bilibili control family (running as `ul226icon`) and the chronod plates.
4. The list that needs a hand: touch axes and the cover touchpad (the axis flip is a gate in `esp-write-round.ps1`), pointer cadence
   and direction, audio in the allowed window, full-screen video without churn - and the network stall, which the probe may catch
   on its own timeline.
