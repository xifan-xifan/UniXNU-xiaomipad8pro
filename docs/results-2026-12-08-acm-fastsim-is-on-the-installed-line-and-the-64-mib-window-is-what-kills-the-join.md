# 2026-12-08 - acm_fastsim reaches the kernel, the 64 MiB window is what kills the join, and the cursor plane costs nothing

Three things were graded on the unit today, in two unattended writes (no key press, no user restart).

## 1. `acm_fastsim=1` is on the installed boot line and AppleCredentialManager is in software mode

`ul170-acm.img` (image `ed980f639da72895e2466adcfad7c3177bada198e297496f5c65e78f3cd7fbf3`, payload unchanged: kernel.macho still
`717cac1bb6adcc6b...`) puts the argument on DarwinBoot's line, not in the ADT tail: the entry line is 744 bytes. The console of its
first boot answers for both halves:

    piano-boot-args: /chosen/piano-boot-args-macos (1022 bytes): 1021 bytes appended, boot-args 1766 bytes (line 744)
    ACMTRM: initU32FromBootArg: acm_fastsim = 0x1.
    ACMTRM: isFastSimTarget: isFastSim = YES.
    ACMTRM: init: called, starting TRM service [BUILT: Oct 30 2026, 01:29:00]  (and PersistentStore, TRM Analytics, AccessoryCache)

Before this image the same chain ended in `waitForSEPEndpointOutsideACMCommandGate: giving up waiting for SEP endpoint after 30000ms
(cmd=25/36)` and `AppleCredentialManagerUserClient: extPerformCommand: DEVICE OFFLINE (err=e00002d7)`, which is what every credential
context - the password sheet the owner is shown when a permission is granted - goes through (`docs/attended-desktop.md` 1.1 records the
13 s authorizationhost timeout it causes). The collection keeps `com.apple.driver.AppleCredentialManager` (`tooling/kc/kc-keep.txt:17`)
and `ARMPlatformStandIn` stands in for AppleSEPManager, so nothing else was needed but the argument.

What is still not graded: an actual password sheet. Auto-login means no SecurityAgent runs, so the software mode is proven only to the
point where ACM starts its own services; the authorization path needs a right requested against a real app. `AppleKeyStore` is a separate
hole on this unit: `launchctl print system | grep -c AppleKeyStore` is 0, and daemons report
`failed to open connection to AppleKeyStore: -536870174` (amsengagementd) plus a sandbox denial
`deny(1) iokit-open-user-client AppleKeyStoreUserClient`.

Side effect of the boot line growing: the legacy `kern.bootargs` view keeps the first 1023 bytes of the merged text, so 14 fewer bytes of
the ADT tail are visible to userland readers of that sysctl (`docs/boot-args-length.md`: the tail is a legacy view up to the clip, and
everything after it belongs to post-merge readers). The kernel itself sees all 1766 bytes of merged text out of its 4095-byte budget, so
the note in `HANDOFF.md` that "the ADT tail is full at 1002 bytes" was really the clip on `kern.bootargs`, not a limit on the ADT.

## 2. The join dies at level 4 for want of a 64 MiB contiguous run, with and without `piano-wifi-delay`

Both new images lose Wi-Fi the same way, so the ladder's start time is not the cause:

    PianoWifi: level 3: done (L0 at Gen2 x2, the endpoint answers 17cb:110e, BAR0 2048 KiB at 0x40400000)
    vm_page_find_contiguous(num=16384,low=16777215): found 0 pages ... scanned 3294032 pages ... wired count is 806302
    PianoWifi: dma: no 64 MiB contiguous below 2^36
    PianoWifi: FAILED at stage 400: level 4: no DMA window; nothing was given to the endpoint

`ul170-acm.img` still carried `piano-wifi-delay=90` (level 7 begins 90 s in, desktop already up); `ul171-nowifidelay.img`
(`3d10f975980eaeb9dfc9065bc9504753d2f38ac26ce831ee080082c16430076b`) drops it and level 4 runs early, with the same answer. Six ladder
restarts each boot, all ending at level 4, so `en0` never associates and `machdep.piano_wifi_tx_stats` stays all zero. The earlier joins
(`docs/results-2026-12-08-airportd-off-is-what-lets-our-own-supplicant-join.md`) were therefore luck about fragmentation, not a
behaviour anyone can rely on: 16384 contiguous 4 KiB pages below 2^36 with ~806k pages wired (the video arena alone wires 717 MiB) is a
request this unit answers only sometimes.

Fix owed: `dmaWindow()` in `package/PianoWifi/PianoWifi.cpp` asks for `gArgs.dmaMib` once and returns false. It should halve the window
and retry down to the floor `piano-wifi-dma` allows (12 MiB), noting each attempt - the SBL image and the MHI buffers fit inside a smaller
window, and a join on 24 MiB beats no join. That is a kext change, so it needs a rebuilt kernel collection, not just a new ESP.

## 3. The hardware cursor plane is not what caps the desktop at ~58 Hz

`machdep.native-gop-display-cursor-plane` is a runtime switch, so both arms shared one boot. `tooling/native/daily-checks.ps1 -FlipRate`
(with the same `/Users/Shared/piano-frametime --fps 120 --seconds 60 --load 16` window in each arm):

| arm | glass presentations | display-link target cadence | p50/p99 | missed vsyncs |
|---|---|---|---|---|
| cursor plane on (`-Tag cp1`) | 3578 in 66.2 s = 54.04 Hz | 56.27 Hz over 3375 intervals | 17.82 / 28.35 ms | 3831 |
| cursor plane off (`-Tag cp0`) | 3761 in 65.9 s = 57.10 Hz | 58.67 Hz over 3519 intervals | 16.94 / 27.95 ms | 3690 |

An earlier run of the same leg on `ul169b` read 58.12 Hz, so nothing moved: the ~58 Hz ceiling is the swap-completion path
(`docs/results-2026-12-02-the-desktop-is-pinned-to-58-hz-by-the-swap-completion-not-the-gpu.md`), not the cursor plane. The console's
`flip mode:` line still names 655 copies against 21 flips with the reason set "PianoDpu refused them, is not serving, or a cursor was on
the panel", and `refusals=` was cut off by the log's line limit - that counter, not the cursor, is where the next read should start. The
switch was left at its default (1).

## Also recorded

- `ul170-pre.txt` was read back over the root pipe after the ESP write and a reboot: one more copy of the evidence that an ESP write, an
  erase and a fresh ADT leave the bound Data store (`linux_data`, LBA 117735999, seed `b2583ea517732505`) alone.
- The unit's USB gadget address changes on every boot (169.254.107.240, 169.254.144.87, 169.254.38.141 today), so a round that pins
  `-Board` reaches phase 4 against an address that no longer exists while `Wi-Fi` is down. `tooling/native/find-tablet.py` does find the
  new one over the COM6 root pipe - but only while nothing else holds that port, which a round's own capture does.
- `tooling/native/daily-checks.ps1:204` was prose without a `#` and ran as a cmdlet, so every run since `b99ea414` carried a red
  "The term power is not recognized" (commit `8b322430`).
- The ESP builds moved to the Mac (`ssh mac-lan:~/Codex/upstream-tip`, `mtools` from Homebrew): Windows has neither mtools nor WSL any
  more, so `build-k273-esp.py` cannot run there. Built on the Mac, `scp`'d back, flashed from Windows as before.
