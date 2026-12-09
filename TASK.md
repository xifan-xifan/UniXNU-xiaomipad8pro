# TASK.md - current state (2026-12-09 21:3x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, with unattended Android<->macOS switching
(no button presses, no new confirmations, no new backups). See HANDOFF.md for the running log.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset
self-heal; desktop and full-screen video without churn; input (both touch axes and the cover touchpad, including
pointer cadence and axis direction); network; audio; Data persistence.

## Now
1. `ul206-net188` is installed and boots healthy: the clean 0130 kernel `1ceae75f`, KC `926f5238`, header set
   `53c18612` (IONetworkingFamily tag 188 in `inc-net-piano` and in `inc-hid`, whose stale 27.2 copy is what left
   `PianoUsbNet.o` referencing thunks the base does not have). All 11 inherited classes match `kc273-mac17j.bin` and
   the kext suite is green (29 object trees rebuilt; `dpu_vblank_client_host` failed once on `firedAfterDrain == 1` and
   passed 5/5 on the binary). Artifact row: `artifacts/ARTIFACTS.md`.
2. Graded on this image without a hand: five orderly `shutdown -r +1` restarts, each one reaching
   `machdep.piano_boot_guard: healthy; restart reason normal` decided at 180 s, and a Data write read back after the
   first of them (`/Users/Shared/ul206-persist-2cd8e74e.txt`). Not graded: pointer cadence, both touch axes, full-screen
   switching, the blank vibrancy widgets, audio.
3. `closeDirect()`/`directReopen()` are on the board (`direct_scanout hits=1 fallbacks=20 dpu-off=9`, no reopen counter is
   published), so the pointer fix is measured on glass, not in the log: `tooling/native/board-tunnel.ps1` then
   `tooling/native/pointer-lag-probe.ps1 -Board 127.0.0.1`, finger on the cover touchpad, plus the up/down axis check.
4. The tablet sits at the login window with nobody logged in (`/dev/console` owned by root, no Dock/Finder, SecurityAgent
   up). `dscl . -authonly piano 123456` returns 0, so 123456 is the password; `dscl . -passwd` fails with
   eDSOperationFailed (-14483), so it cannot be changed from ssh. Autologin does not take: `com.apple.loginwindow
   autoLoginUser`, `com.apple.autologin AutoLoginUserName`, and an `AutoLogin` System-keychain item with and without `-A`
   each booted back to the login window; the keychain item has been deleted again. A login has to be typed by a person.
5. Windows reaches nothing on 192.168.31.98 since aTrust's virtual NIC appeared (TCP times out even with `ssh -b` bound to
   the WLAN address), while mac-lan answers at once: `tooling/native/board-tunnel.ps1` forwards 2222 through mac-lan and
   prints `127.0.0.1` for `-Board`. On the board `grep`, `uptime` and `sysadminctl` fail to exec (rc=127) while `ps`, `sed`,
   `awk`, `cut`, `sysctl`, `defaults`, `security`, `dscl` work, so remote probes avoid `grep`.
6. Then: Android->macOS->Android rounds on ul206, full-screen switching with its audio continuity, the blank widgets, and
   the rest of the v2 daily list.

