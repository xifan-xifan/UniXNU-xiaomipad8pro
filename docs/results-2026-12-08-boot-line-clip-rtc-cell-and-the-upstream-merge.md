# 2026-12-08 - the boot-argument clip, the PMIC offset cell, and the upstream merge

## ul165-rtcline (ESP `5728a4b2436fa074`, written 02:16 from macOS, unattended)

Built on the mac (`~/Codex/upstream-tip`) from `ul164-rtc.json` with `--arg piano-rtc=1`,
`--drop-arg piano-rtc-offset`, `--drop-arg droidvm-utc`, `--clock-floor 1796667200`.

- `tooling/native/esp-write-round.ps1` ran the whole round with no key press and no user step: the marker
  written before the reset read back with the same md5 (`07cd327d75add6c8e00c5e6691ff8ae0`), so Data persistence
  holds across the write; slot `a` reported `slot-successful: yes` with `slot-retry-count: 5`.
- `live args: MATCH`: the board runs the arguments this record built (loader line 707 chars, merged 1684,
  `kern.bootargs` 1012). `piano-rtc=1` is now inside the legacy prefix, and `piano-usb-shell=1` is the first word
  the ADT appends.
- The first boot's console (`logs/usb-console/ul165b-first-com.log`, 49,892 bytes - the round's own capture,
  after `e6852845` stopped the resident capture first) replays the retained boot log from `PianoDwc3` and carries
  k27 0066's append line (`976 bytes appended, boot-args 1684 bytes (line 707)`).

## The clock is still wrong, and the reason is not the boot arguments any more

`kern.boottime` after this boot is `1795585949` (2026-11-25 05:52:29 UTC), 12.52 days behind. What that pins down:

- The stale instant was never the RTC. The loader line carried `droidvm-utc=1795478400` (2026-11-24), and
  `settime.sh` stamps that baked value on every boot. ul165 drops it, so nothing stamps 11-24 any more.
- The kernel does set the calendar from the PMIC now: the KC carries k27 0060 (`piano-rtc: count ... the calendar
  starts there` is in `kernel.macho`), and the resulting instant is only explainable as `count + the SDAM offset
  cell`. The cell is stale by the same ~12.5 days, so it needs a rewrite, not a reboot.
- The cell's keeper is not on this unit: `/usr/local/libexec` has no PianoPower and no `com.unixnu.piano-power`
  daemon, so `keepRtcCell` (docs/drivers/rtc.md sec 10) has never run here.
- This KC predates the clock-floor part of 0060 (`piano-clock-floor` is absent from the binary), so the
  `/chosen/piano-clock-floor` stamp ul165 carries is inert. The floor is not what produced the wrong date.
- The kernel's `piano-rtc:` line cannot be read back from a round console: the retained log mirror starts with
  "150 early bytes" and the calendar runs before that, so its absence in a capture proves nothing.
  (This corrects the acceptance wording in the previous handoff.)

What is needed to finish the clock, in order: the RTC `count` itself (the only unknown; `count + cell` is known),
then either PianoPower on the unit to write the correct cell, or `piano-rtc-offset = UTC - count` baked once.
Android keeps the same quantity as `persist/time/ats_2` (8-byte LE ms), which the Android leg of the switch could
read without a guess.

## The clip fix behind this (`4e5d048a`)

`piano-usb-shell` reached the board only while it happened to sit inside k27 0066's 1023-byte clip of
`kern.bootargs`: it sat at byte 928 of the merged 1735, and any longer loader line pushed it out. `fit()` now
places the arguments that `kern.bootargs` readers need at the head of the ADT tail, so the position stops depending
on how long the entry line is; `check_userland` still verifies the placement, and
`tooling/adt/test-boot-args-length.py` asserts the ordering instead of the old refusal.

## Upstream merge `bc1bb7e2` (16 commits, `upstream/main` at `db68336a`)

Adopted: the slot-role series (`33c09c3d`, `dcf4be0d`, `29ceb760`, `d5da2e2d`, `be02d6c9`, `46ae8efe`, `77090bfe`,
`db68336a`) - layer roles, desktop and cursor resolved across every swap slot, direct scanout driven from the slot
roles; and `874365c1`, which reverts the dual native HEVC sessions back to one session with synchronous completion,
because on the tablet the arena alias forced `wide=false` and two 4K aerial sessions do not fit the 1 GiB IOVA.
Also the PianoWifi HE 80 MHz join rows (`177e68ab`, `2834644f`, `cbf5d5b4`) and two host-test-only changes.

One conflict, in `tooling/k27/args-governed-defaults.txt`: two rows name a source line. The merged `PianoVideo.cpp`
reads `piano-sensors` at 2069 (upstream's number) and `PianoBluetooth.cpp` reads `piano-bt` at 137 (this tree's);
`check-args-defaults.py` reports 222 governed defaults, 0 failed.
