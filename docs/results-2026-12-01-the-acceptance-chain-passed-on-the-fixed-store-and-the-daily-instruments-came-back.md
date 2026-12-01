# 2026-12-01 - the acceptance chain passed on the fixed store, and the daily instruments came back

## What the pass ran against

The daily set `ul47-backlight.img` (`42f09c8423620107656b9d96f9c75fd2659a1568e0ce1f4dac8666d8703464d3`, record
`out/persistent/ul47-backlight.json`, `daily-args: PASS`) on the store the same evening restarted - seed `b2583ea5`,
generation 6, `state=2 resumed` on every boot (`logs/ul54-flash.log`, `logs/ul54h-suite.log`). `boot_a` untouched at
`df6d5a18…` except the A/B bookkeeping the re-arm leg writes. `tooling/native/overnight-suite.ps1 -Prefix ul54h` ran
18:42:04 to 19:17:05 and ended `suite done, failures=0`.

| leg | result |
| --- | --- |
| cold1 `shutdown -r +1` - the way a user reboots | pass 18:46:55; marker `b2c24135f5d5baf1abc60dddb4f13f04` written, read back after the boot, `boot 1796121828 after 1796121727`, healthy on the console |
| cold2 the console's `reset` | pass 18:50:49; marker `6c42d0eb1f0fd811ac6c865b0aad9c07` read back |
| cold3 through ABL fastboot | pass 18:54:41; marker `38b6552f1aaf918abca4850f9254e08c` read back |
| sw1 macOS -> HyperOS -> macOS | pass; `ro.build.version.incremental = OS3.0.309.0.WPYCNXM` at 18:55:20, back in macOS 19:00:36, marker `3e2a2132…` written, `mismatches=0` |
| sw2 the same again | pass; HyperOS prop again at 19:01:15, macOS 19:06:31, marker `d3cb2cd5…` |
| PMIC hard reset with a writer busy | pass 19:08:25 (`logs/ul54h-hard1-hard.log`, `DONE-HARDRESET`) |
| slot re-arm after that | pass 19:17:05; `writing bit 54 of boot_a in both GPT copies (slot-success-crc)`, `macOS again` at boot epoch 1796123767 |

Three things this settles. The normal reboot path is the installed path: cold1 reached macOS on its own, and the boot guard
said `healthy; restart reason normal` afterwards, so the earlier "`shutdown -r now` lands in ABL" was the A/B retry budget
(`docs/persistent-boot.md` §7, and the re-arm leg had to write bit 54 again for exactly that reason), not the guard parking the
tablet. Data survives a reboot on the restarted store three times over, one of those reboots being a full ESP swap. And HyperOS
came back `OS3.0.309.0.WPYCNXM` on both Android legs, so nothing on the Android side moved.

## The daily instruments after the pass (`-Tag ul55 -Audio`, inside the 09:00-22:00 window)

Both frames of the still-panel gate are the same bytes: `source=flip … 6,915,395 B` at 19:18:05 and again after 45 s idle, so the
panel is genuinely idle rather than animating. `intf1`/`intf2` counted 22308 -> 23419 frames over 9.264 s = 119.92 Hz. The
single-frame decode leg came back with content - `track 1920x1080 … frame0 pts=0/1 1920x1080 fourcc=BGRA planes=0 iosurface=yes
bytes=8294400 sha256=afc32c16…` - because the two inputs it reads had been rebuilt and restaged that evening (they had gone with
the store; `artifacts/ARTIFACTS.md` 2026-12-01 row; board digests `a015bdee1e8a3ff577c97daad1352647` for `piano-play-probe`,
`7d3b7e6527edfd9d3732606c4a4966b4` for `piano-1080p30.mp4`). Continuous playback: `end played=28.00 s of 30.00 s wall=30.12 s
stalls=0 rate=0.93`, with `NativeAdreno: BO clear early (under the retire lock)` on the same line. The speaker leg moved the
ledger to `written=69` mid-loop. Class A graded `PASS` in both units. Store, boot guard, battery and Wi-Fi all read as expected.

## What is still owed, and what the pass left behind

- `presented cadence unavailable`: `piano-frametime` wrote its 519,884-byte JSON and then said `capture invalid, 60.000 s,
  preferred 120 fps, CoreGraphics 120.000 Hz (matches)` - the cadence summary is the part that did not come out, and it needs a
  read of `/tmp/ft-ul55.json` before the smoothness claim can be made again.
- `class A crash reports: 2` - both are `AppSSODaemon-2026-12-01-021213.ips` and `-021733.ips`, which are *before* the Class A
  policy was reinstalled on this store (~02:20, when the layer came back). Nothing from the nine has reported since, through
  seven boots. The v2 wording is "none of the nine may be generating crash reports", so these two stay visible until another
  clean day passes on this store.
- `shutdown_stall_2026-12-01-024321_Xiaomi-Pad-8-Pro.shutdownStall` (1,599,069 B, spindump binary) is cold1's shutdown: the
  reboot itself worked, but the shutdown took long enough to earn a stall report. `spindump -i` decodes it; it is the next thing
  to read if the shutdown time ever matters.
- The owner's four still need a person: touch Y/X by feel, the sound of continuous playback, loudspeaker level, and choosing an
  entry in the ABL menu. `touch axis measured: inconclusive (0 taps)` is the instrument saying the same thing.
