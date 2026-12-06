# The sealed selector went onto boot_a and the tablet chose its own OS both ways (2026-12-07)

The installed set had the menu dispatcher in its FD but no pre-UEFI reader, so a one-shot boot flag written from inside macOS
had nothing to consume it and every switch had to go through the PC (`docs/results-2026-12-05-the-installed-boot_a-carries-no-selector-*`).
`out/persistent/ul145-selector-sealed.img` (100,663,296 B, `a3dd49b06cefa8e9b78c478735baf7a459ddfec7f44d5171b38925b930102d3d`)
carries `out/selector/selector-ul145.bin` (`63909e8c438acd61829bbdb5519987d620cff44b210783c47b838e31f0069822`, 12,528 B, `make test`
green) and the FD byte-identical to the installed `out/fd/mac-nov28.fd`, so the write added a reader and changed nothing else.
It went in through `tooling/native/switch-round.ps1 -To macos` at 06:52 (send 2.539 s, write 0.174 s) after `piano-maint fastboot`
walked the board into ABL by itself; slot A read `successful=yes unbootable=no retry=5` before the flash.

macOS came back at 06:57 with the marker written over Wi-Fi (`logs/wifi-rounds/ul145-sel1.md`, PASS) and the store still itself:
`machdep.piano_bootflag: 0`, `machdep.piano_boot_guard: healthy; restart reason normal`, and
`machdep.piano_data_io` on `seed=b2583ea5 lba=117735999` with `store_rd=35300/5545863us store_wr=19485/2469681us errors=0`.

## The tablet-menu round trip

`tooling/native/device-switch-round.ps1 -Direction android -Tag ul145 -WriteMarker ul145-dv1-android`
(`logs/device-switch-ul145-android-065751.log`):

```
06:57:52 | marker written: 88a6c28c3a9ea720b2675ce3210dd055
06:57:53 | flag before: flag 0x00: default macOS, next boot once: none
06:57:53 | request once-android: bootflag: read back 161, want 225
06:57:53 | flag after: flag 0xa1: default macOS, next boot once: Android
06:57:54 | guard: healthy; restart reason normal; ... 33 pings, longest gap 10.0 s
07:00:41 | boot_completed=1
07:00:41 | prop ro.build.version.incremental = OS3.0.309.0.WPYCNXM
07:00:41 | prop ro.boot.slot_suffix = _a
```

No fastboot, no cable-side command, no key press: the flag reached the selector and HyperOS `OS3.0.309.0.WPYCNXM` was up in 2 m 47 s.
The return leg (`-Direction macos -WriteMarker ul145-dv2-macos -MacReadMarker ul145-dv1-android`) wrote
`78bede2eaaf345da8430ebdd18e4d65b` under `/data/local/tmp` on HyperOS, rebooted, and macOS answered at 07:02:22 with the one-shot
spent (`machdep.piano_bootflag: 0`) and the macOS-side file intact at `88a6c28c3a9ea720b2675ce3210dd055`
(`logs/device-switch-ul145-macos-070106.log`). `tooling/native/acceptance-summary.ps1 -Prefix ul141,ul141acc2,ul144,ul145` now
grades both `switch to HyperOS on the tablet menu` and `switch to macOS on the tablet menu` PASS, the latter quoting the digest
pair across the two logs rather than the boot alone.

## What this boot does not prove, and one thing it caught

The selector image passed the static gate (`record-selector-boot.py`: the Android half of the container, the selector file, the
64-byte metadata mask, the proven kernel field, the FD embedded once, the container size) and was never RAM-booted first, because
a RAM boot of the combined image is not representative and costs the owner a long press
(`docs/results-2026-12-07-the-selector-image-booted-from-ram-*`). Both directions here are the real thing: written to disk, chosen
by the tablet, cold.

Two notes for the next round. The first `kern.boottime` read 1 s after the HyperOS-to-macOS boot said
`Tue Nov 24 21:52:29 2026`, 11.7 days in the past; the same read 30 s later said `Sun Dec 6 15:01:34 2026` with `up 1 min`, so it
was the RTC before time sync, and any verdict that proves a fresh boot from `kern.boottime` has to re-read after sync or use uptime.
And the boot that HyperOS handed back carries `armed; restart reason bootloader` until the guard's health decision at 180 s, so a
macOS-initiated restart inside that window parks the board in ABL and spends nothing - `device-switch-round.ps1` already asks the
guard first, and this is why.
