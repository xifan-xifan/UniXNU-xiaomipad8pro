# TASK.md - current state (2026-12-10 07:3x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, with unattended Android<->macOS switching
(no button presses, no new confirmations, no new backups). Running log: HANDOFF.md, newest entries at the end.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset
self-heal; desktop and full-screen video without churn; input (both touch axes and the cover touchpad, including
pointer cadence and axis direction); network; audio; Data persistence.

## The one bug that explains most of the rest
Open fails by link count alone on the k27 union at `/`: nlink 1 opens fine (`/usr/bin/login`, `/sbin/launchd`,
`/usr/bin/true`, `/bin/sh`), nlink >= 2 answers ENOENT (`/usr/bin/grep` nlink 5, `/usr/sbin/appleh13camerad` nlink 2).
Caught live: launchd logs `Missing executable detected. Job: com.apple.appleh13camerad` every 5 s. Best explanation for
the blank vibrancy and empty desktop widgets, the failed auto-login, and a third of the probes needing the rescue bin.
Detail: docs/results-2026-12-10-every-multi-linked-file-on-the-root-volume-answers-enoent.md, and the 06:4x HANDOFF entry.

## Blocked on a kernel build, which is blocked on the patch series
`--top` is `base_series_top`, a split point (`tooling/repro/k27-inputs.py:159`): always `--top 89` for the k273 line.
A clean stage (`mac-lan:~/Codex/series-wc89`) stops at **116 of 135, k27/0131**, refusing in `bsd/kern/kern_shutdown.c:284`
and `osfmk/arm64/piano_pm.h:79`. Five patches (0131-0135, the restart-failover line) need re-anchoring; 0134 needs symbols
0131 introduces. Tool: `tooling/native/k27-series-apply.py` (`--retry` after a fix, `--show` for position).

## Where the board stands
Running macOS at the login window, no session (console root, loginwindow up, no SecurityAgent process this boot although
the console proves it runs on a boot). ACM is present and in software mode (`acm_fastsim = 0x1`). Login config restored
(`autoLoginUser=piano`, `autoLoginUserScreenLocked=0`). `com.apple.appleh13camerad` and the h16 twin are disabled through
launchctl (Data-side, survives reboot) to stop the console flood. Pointer over the HID gadget is 1:1
(84 reports -> cursor plane moves 79, swaps 81, copies 0), so pointer lag is not that lane; no physical input reached macOS
in 32 min of sampling (`piano_keyboard_pointer reports=0`, `piano_touch_native reports=0`).

## Habits that saved time
`-Resident` console captures open every advertised port: always pass `-ExcludePorts COM6,COM7`, or COM7 (HID input) answers
Access denied. Do not pipe a board probe through `tr -d \015` - BSD tr deletes NUL, `1` and `5`. Board probes go over
`mac-lan:~/Codex/pb.sh` (rescue bin first on PATH) and `mac-lan:~/Codex/board-run.sh <body>`; the screen is captured by the
arm64 `gop-shot` (`~/Codex/shot-run.sh`), whose `source=flip` surface is stale while direct scanout owns the panel.
Reboot from ssh (`/sbin/shutdown -r now`), not from COM5: in macOS COM5 is kernel-console only and swallows typed lines.

## Then, in order
1. Re-anchor 0131-0135, build the 135 kernel, and fix the union so a shared APFS record opens; that is the gate to a desktop.
2. Prove auto-login at boot, then grade the pointer round (both touch axes, the cover, the fullscreen leg) with the sampler.
3. Make the A slot stay successful from macOS (bit 54 plus both GPT copies) so a plain reboot can never park.
4. Run the un-run acceptance list: 3 cold boots, 2 Android-macOS-Android rounds, hard-reset self-heal, write/read-back.
