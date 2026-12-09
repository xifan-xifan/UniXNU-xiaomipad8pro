# TASK.md - handoff sheet (rewrite it whenever the state moves; read it first after a compaction)

## Goal
Native macOS 27.3 on the Xiaomi Pad 8 Pro (piano, SM8750) with HyperOS 3.0.309.0.WPYCNXM kept, and an unattended
Android <-> macOS switch that needs no hand on the tablet (no key press, no confirmation, no new backup).

## Acceptance (nothing counts until it is measured on this tablet)
- normal restart heals itself; 3 cold boots; 2 x Android -> macOS -> Android; write-then-reboot read-back; hard reset self-heal
- desktop, GPU (full-screen video without churn), input (both touch axes and the cover trackpad), network, audio, Data persistence
- owner feel items: trackpad pointer smoothness, no reversed touch axis - both must be graded numbers, not impressions

## Now (2026-12-09 19:3x)
1. BUILD PROVENANCE: the kernels ul202-ul204 shipped 48 of 72 k27 patches (0080 orderly reason and 0097 halt trace were
   absent). Proof: tooling/native/k27-patch-presence.py; write-up docs/results-2026-12-09-...patch-series.md.
   Consequence: every kernel-side restart/halt/sleep claim made from the tablet since Dec 1 has to be re-graded.
2. ul205-cleankc is being built on the Mac from a CLEAN tree (K27_BUILD_ROOT=~/Codex/kbuild-0141, proxy needed for the
   Apple xnu fetch: http(s)_proxy=127.0.0.1:1087). Drivers: tooling/native/ul205-clean-build.sh (build + re-run the
   presence checker; only the WC pair 0077/0089 may be missing) and tooling/native/ul205-stage-esp.sh (ESP from the
   installed ul204-haltwatch base, same args). Logs on the Mac: ~/Codex/ul205-build.log.
3. tooling/repro/k27-inputs.py had to stop putting 0089 (edits pmap_piano_gpu_wc.h, which only 0077 creates) into a
   non-WC series; without that the standalone train dies at the first owned patch. Commit it once the build proves it.
4. The tablet has been unreachable since 18:39 (console bytes stopped at uptime 164 s, gadget off USB, no ssh, no
   fastboot, watchdog never bit). The owner is asked to reseat the data cable, then long-press power. Until a channel
   is back nothing can be flashed or measured.

## Next after the kernel
stage ul205 -> flash through the fastboot door -> tooling/native/normal-restart-round.ps1 -Tries 4 -> resume-and-accept
suite -> then the queued items: full-screen churn audio, transparent controls (white buttons, widget glyphs),
bad 8 producer=0 (package/PianoDpu/DpuFlip.h:1696), disk3s1/UFS death (DMA ocs=ff), trackpad dpi 400 vs the panel's
865 counts/inch (package/PianoKeyboard/PianoKeyboard.cpp:46) - measure reports/s with the driver touch N: trace first.

## Rules that bite
Never git add -A; never touch unixnu.lock/feeds.toml; never force-push main; commit messages are "<module>: <imperative>";
run the host tests under tooling/native/ before committing; say "built, to be run:" when a change was not run on the tablet.