# TASK.md - current state (2026-12-09 21:3x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, with unattended Android<->macOS switching
(no button presses, no new confirmations, no new backups). See HANDOFF.md for the running log.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset
self-heal; desktop and full-screen video without churn; input (both touch axes and the cover touchpad, including
pointer cadence and axis direction); network; audio; Data persistence.

## Now
1. `ul206-net188` is installed and boots healthy: clean 0130 kernel `1ceae75f`, KC `926f5238`, header set `53c18612` (IONetworkingFamily
   tag 188). Five orderly `shutdown -r +1` restarts each reached `machdep.piano_boot_guard: healthy; restart reason normal` decided at 180 s,
   and a Data write read back after the first (`/Users/Shared/ul206-persist-2cd8e74e.txt`). Artifact row: `artifacts/ARTIFACTS.md`.
2. Root-volume defect, measured and documented: every file on `/` with more than one link opens as ENOENT, so 407 userland binaries
   (`grep ioreg pgrep rm ln chown mount uptime base64 unzip python3`) cannot exec, and the 41,351 shared names on the OS volume carry the
   same failure outward - the current best explanation for the blank vibrancy surfaces and the empty desktop widgets.
   `docs/results-2026-12-10-every-multi-linked-file-on-the-root-volume-answers-enoent.md`, scan:
   `tooling/native/link-read-scan.sh`. Workaround in place and self-tested: `tooling/native/piano-bin-install.sh` laid the 407 real files at
   `/private/var/piano-bin/<dir>/<name>` on Data; board-side probes must prepend those five directories to PATH (`mac-lan:~/Codex/pb.sh` does).
   Not fixed: services that exec an absolute path, and the SystemOS-layer fix (clone the window with
   `tooling/k273/make-systemos-variant.sh`, which keeps the pinned volume UUID) or the union lookup itself.
3. Since the 00:36 boot nobody has logged in (`/dev/console` root, 0 users, no Dock/Finder, load average ~2.1 with no session), so pointer
   cadence, both touch axes, full-screen switching and the widgets are still ungraded: `machdep.piano_keyboard_pointer` has been `reports=0`
   all boot, and a 20 s drag on the cover touchpad is what grades it. `dscl . -authonly piano 123456` returns 0, `dscl . -passwd` fails
   -14483 and autologin does not take, so a person types the password.
4. Pointer mechanism to confirm against that drag: with gpio97 stuck high no edge arrives, so reads fall back to
   `PianoKeyboard.cpp:1946` `fEdgeSeen ? fPoll.readEveryMs(mode) : 100`, i.e. 5 s in `idle` and 10 s in `slow` between reads - the first
   report of a drag waits that long even though the loop wakes every 500 ms. Fix shape: shorten the interval whenever no edge has arrived
   for a whole interval, so an untrusted interrupt cannot gate input.
5. Windows still cannot reach the board directly (aTrust virtual NIC): `tooling/native/board-tunnel.ps1` forwards 2222 through    mac-lan, and `tooling/native/board-ssh.sh` (installed as `mac-lan:~/Codex/pb.sh`) is the ssh call that also puts the rescue bin    on PATH. Never `mount -u -o rw /` on this board: it drops the union lower layer, and only a `reset` from the kernel console    (COM5) heals it.
6. Then: Android->macOS->Android twice on ul206, full-screen switching with its audio continuity, the blank widgets (multi-linked resources
   first), 3 cold boots, hard-reset self-heal, and the rest of the v2 daily list.
