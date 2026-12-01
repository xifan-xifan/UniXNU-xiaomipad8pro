# 2026-12-01 — the display-off mute put the pointer in a drag that never ended

Owner-visible symptom, in the owner's words: 鼠标卡死了，拖动不管用 (09:0x), then 触摸刚开始管用，后面不管用了，怎么触摸都不动了, with an external touchpad still moving. The desktop itself was alive: `launchctl asuser 501 open -a Calculator` from the host put a Calculator window on the panel and the menu bar followed it.

## The screen was not looping, and the panel was presenting

Eight `gop-shot` frames 1.5 s apart (`tooling/native/drag-burst.sh`, pulled and hashed) gave 4 distinct hashes over 8 shots, and `tooling/native/img-diff-bbox.ps1` put every changed pixel of f-1 against f-3 in one box: `(2264,1984)-(2480,2112)` — 92.9 % to 98.9 % of the height, the Dock's hover area. Everything else was identical, and `machdep.piano_dpu_snapshot` says `mode: live 120 Hz (every timing word matches the plan on both links)`. So the panel was scanning a still picture: the pointer really was not moving, and this was not the frame loop of the Safari fullscreen case.

## macOS was holding the left button

`tooling/native/piano-pointer.c` (built on `mac-lan`, copied to `/usr/local/bin`) reads what the owner cannot:

    cursor 1167.3 1002.9 buttons left=1 right=0 held-left=1
    watched 60 samples in 12 s: 45 position changes, left held in 60 of them, 0 failed reads
    range x 1166..1167  y 1003..1029

The cursor sat at one x and alternated between two y values 25 px apart, with the left button down in every sample, while the owner was pressing on the glass. WindowServer was mid-drag for a finger that had never lifted, so every later touch looked like part of that drag: this is the "frozen pointer, dragging does nothing". `piano-pointer release` posts the missing button-up and it did not take — the kernel's contact state kept re-asserting it. One `pmset displaysleepnow` plus `caffeinate -u -t 3` did clear it (`left=0`), because the display's return runs PianoTouch's `restart()`, which resets the tracker and the gestures; `piano-pointer watch 25` after that showed the cursor pinned at (1115.9, 531.1) with nothing held — the stuck button was gone, and touch still did nothing.

## Why touch goes quiet thirty seconds after every wake

`pmset -g log` pairs every `Display is turned on` with an `off` 30–31 s later (09:26:32 → 09:27:02, 09:31:54 → 09:32:24, 09:38:26 → 09:38:57), each preceded by powerd's `Powerd - Prevent sleep while display is on` releasing at 00:00:30. It is not `pmset`: `displaysleep 0` on both power sources. It is not the user's screensaver: `/Users/piano/Library/Preferences/com.apple.screensaver` and the system-wide `/Library/Preferences/com.apple.screensaver` both hold `idleTime = 0` (`tooling/userland/piano-login-idle.sh`), and there is no ByHost screensaver plist. And it is not short of an assertion: with `caffeinate -di` running, the panel still slept 31 s after the wake. This is the same WindowServer-side request the login-idle note describes, and this unit still obeys its own timer.

The panel sleeping is survivable. What makes it fatal is that PianoTouch follows it: the serial console says

    display off: touch muted (nothing reported), the latch looked at once per 250 ms (piano-touch-display=0 ignores the display)
    PianoTouch: idle: 284 wakeups in 60 s, irq 0 (284 frame reads; ...; pace display off)

and the frame rate drops from the 120/s a finger produces to the 8–11/s rest rate. While the owner was pressing, no `gestures at` line appeared at all — nothing reached macOS, and a finger cannot wake a panel that the driver has stopped listening to. That is the trap: the panel sleeps, touch goes mute, and only the power key or the host can bring the screen back.

## The install set that ignores the display: ul46

One boot argument separates them. `ul46-touchwake.img`, 1073741824 B, SHA-256 `9f91aa55a94d12d947e952d45328488293519c975926debe9dcca5ddefce1b62` — `tooling/k273/build-k273-esp.py --base out/persistent/ul45-touchflip.json --entry macos --root-part linux_rootfs --name ul46-touchwake --switcher --arg piano-touch-display=0` on `mac-lan:~/Codex/piano-esp`@`45ef4b3a` with `PIANO_UNIT_PROFILE=/Users/zhangqi/Codex/piano-unit/piano-7ccdd855-shim.json` (without the profile the tools compute the reference machine's `data-store-lba=117998394` and refuse this unit's 117735999). Store unchanged: `linux_data` LBA 117735999-124027647 bound, seed `b2583ea517732505`; boot_a still `boot-a-combined-ul18-sealed.img` (`624535ff...`).

`tooling/native/esp-write-round.ps1 -Tag ul46` (`logs/ul46-flash.log`) wrote it ESP-only: the pre marker went into Data before the reboot, the console's `reset fastboot` took the board to ABL, 266 extents read back byte for byte against the build record, the previous ESP backup and `boot_a`/`init_boot_a`/`boot_b` verified unchanged, and the marker read back afterwards on a different clock. The first boot is booked on that marker read-back alone: this time `logs/usb-console/ul46-first-com.log` ended up 0 bytes, so the kernel lines the round printed while it ran (`piano-touch-flip X 0, Y 1`, `pool=793/1280M`, the store resuming at LBA 117735999) are not in this checkout and are not counted as evidence — the next round re-captures them.

**Not yet verified**: whether `piano-touch-display=0` makes a finger wake the panel. The bench lost the tablet right after the install's final `fastboot reboot` (`fastboot devices` empty, COM5/6/7 gone, 192.168.31.98 silent since the 09:44:35 `pulse LOST`), so the wake-by-touch leg and ul46's acceptance legs are still to run.

## One thing this could not be measured through

`stats()`'s line ends in `matrix …, decoded N, peak N; contacts N`, and `note()` cuts a line at 400 characters — the console output stops at `matrix`, so the contact count that would have named the phantom directly never reached the port. The `frames bad detail` line exists for the same reason (its note says so); the tail of the `frames at` line needs the same treatment before the next round that depends on it.
