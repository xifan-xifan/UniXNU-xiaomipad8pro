# TASK.md - current state (2026-12-10 04:4x)

Goal: native macOS 27.3 on the Xiaomi Pad 8 Pro next to HyperOS 3.0.309, with unattended Android<->macOS switching
(no button presses, no new confirmations, no new backups). See HANDOFF.md for the running log.

## Acceptance (measured on the tablet, not asserted)
normal-restart self-heal; 3 cold boots; 2 rounds Android->macOS->Android; write/read-back after reboot; hard-reset
self-heal; desktop and full-screen video without churn; input (both touch axes and the cover touchpad, including
pointer cadence and axis direction); network; audio; Data persistence.

## Now
1. The board is parked and unreachable. At 04:2x ABL refused the slot: `slot-successful:a no`, `slot-retry-count:a 0`,
   `slot-unbootable:a yes` (evidence: `logs/fv-1210.txt`), because nothing in macOS ever marks the A slot successful and ABL
   spends one retry per boot - tonight was the seventh boot since `ul206-net188` was written. `tooling/native/slot-rearm.ps1`
   refilled the budget (`--set-active=a`, retry read back 7) and then its maintenance door failed, so bit 54 is still unset and
   the budget is seven boots again, not permanent.
2. What the tablet is doing now: UsbNcm enumerated on Windows, no CDC-ACM ports, no fastboot device, no answer at
   192.168.31.98:2222 - consistent with the maintenance RAM image still running (NCM only, no ACM). `logs/park-watch.ps1`
   (hidden, 75 min) runs `fastboot reboot` the moment ABL fastboot appears and logs the return to macOS. Two ways out, both
   needing one thing from a person: elevation to put 192.168.88.1/24 on the UsbNcm adapter (ifIndex 23, which currently
   carries 10.80.216.85/30), or 15-20 s power + volume-down into ABL fastboot.
3. Auto-login is half proved and needs one boot to settle. `/private/etc/kcpassword` is byte-identical to
   `private/piano-auth-backup-20261201/kcpassword-123456.bin` (sha-256 `bd8608de…9bfa`) and `dscl . -authonly piano 123456`
   returns 0, so the secret was never the problem; `/Library/Preferences/com.apple.loginwindow` simply had no `autoLoginUser`
   at all. Written: `autoLoginUser=piano`, `autoLoginUserScreenLocked=false`, `askForPassword=0`. `pkill -x loginwindow` did not
   log anybody in (console stayed root), so only a boot answers it, and that is the boot that parked. Grade it with `who`.
4. Pointer lag: which channel moves the pointer is still unproven. This boot the cover sent only vendor frames
   (`alive at 1020 s: keys 0, touch 0, mouse 0`, `irq high in 38331 of 38340 polls`, hall closed) and the touch screen served
   120 reads/s of type-3 frames with `reports=0 downs=0` (nobody touched the glass since that boot). New instrument
   `tooling/native/pointer-path-watch.sh` prints per-second deltas of touch reports/downs, cursor moves/flips, cover
   reports/sent and presenter frames, so one 40 s drag grades the touch screen, the cover, the compositor and the host relay
   (`tooling/native/win-hid-input.py move --steps`) against each other; compare with board-side `l sweep` to separate the link
   from WindowServer.
5. Windows has no route to the tablet's USB link (the maintenance shell above, and the board's macOS link-local
   169.254.138.244): ifIndex 23 needs a static address, which needs elevation. Until then every door that goes through the USB
   network has to run over WiFi through mac-lan, and `maint-session.py` cannot run at all.
6. Then, in order: prove auto-login at boot; the pointer round (both axes, the cover, the relay, the fullscreen leg); make the
   A slot stay successful from macOS (bit 54 plus both GPT copies, the same edit as `slot-success-crc`) so a plain reboot can
   never park; then the un-run acceptance list (3 cold boots, 2 Android-macOS-Android rounds, hard reset self-heal).
