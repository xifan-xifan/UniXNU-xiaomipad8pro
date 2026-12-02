# 2026-12-02 ul68: a finger on the glass still never reaches the matrix, and what that rules out

装机集: ESP `ul68-cadence.img` `21bc8871...` (`piano-touch-inject=1 piano-touch-mode=1 piano-touch-dpu-cadence=5`),
`boot_a` `df6d5a18...`, seed `b2583ea517732505`, store `linux_data` LBA 117735999. HyperOS `OS3.0.309.0.WPYCNXM`, slot `_a`.

## 1. The negative control, with a finger on it

The owner touched the screen repeatedly while the console was captured and the watcher sampled `frames live` once a second
(`logs/touch-glass-ul68.jsonl`, 11:58:10 to 12:06:11): 17,477 decoded frames, `peak` between 8 and 10, `contacts 0`, one report
type (`types {3:N}`), no gaps. The decoder's threshold is 200 and `piano-touch-mode=1` keeps the controller scanning
continuously, so this is not the idle-pace case where nothing is announced: frames come, and none of them carries a finger.
The same run injected a slide through `machdep.piano_touch_inject` and moved the pointer 1505 px and 451 px, so everything from
the matrix decoder onward works. What is left is the controller's own report.

The frame header of the very first frames says the layout is what the decoder assumes (`logs/usb-console/ul68-cadence-first-com.log:1455`):
`frame 1 (5449 bytes, read 2412 us): ... marker 0xa5 counter 0 frame 21 scan 4 type 3 rows 40 cols 60 words 1219 checksum ok`.
`words 1219` covers `20 + 1219*4 = 4896` bytes of packet, and the matrix the decoder reads sits at `64 + 40*60*2 = 4864`, so the
plane is inside the checksummed window with 32 bytes to spare. The transport, the type lock and the offset are consistent.

## 2. Two things ruled out today, with the files

The two images compiled into PianoTouch are byte-identical to the ones the Ubuntu mainline release ships -
`out/tmp-upstream-mainline/firmware/novatek/piano/novatek_nt36532_piano_fw_boe.bin` is `b7999389d49decb1...` and
`..._fw_csot.bin` is `14b30bb7799d273f...`, the same SHA-256 the kext reports on the console (`firmware BOE: 245760 bytes (sha256 b7999389...)`).
So the driver is not carrying a modified or wrong firmware, and the download path is the same bytes Ubuntu's daily-use touch
stack loads. That mainline tree carries **no** `novatek_nt36532_piano_mp_*.bin`, so the vendor directory's `mp_` pair is not part
of any known-working touch path either: there is no second blob we are failing to send.

The unit itself: `/odm/firmware` lists `novatek_nt36532_piano_fw_{boe,csot}.bin`, `novatek_nt36532_piano_mp_{boe,csot}.bin` and
`piano_nova_{boe,csot}_thp_config.ini` for **both** panels, so the board's contents cannot say which panel is fitted; the
`ini` for this unit still needs a root shell on HyperOS, which a user build does not give (`adb shell` may list the directory
names but every `stat`/`open` is `Permission denied`). HyperOS's own touch path is the expected `nt36532_touch` module:
`getevent -p` shows `NVTCapacitiveTouchScreen` with `ABS_MT_POSITION_X` max 213599 and `ABS_MT_POSITION_Y` max 319999 - the
2136 x 3200 maxima of touch.md section 7 - plus the two pen devices.

What remains unproven is the one choice the driver makes from a single digital read: `firmware: lcd-id gpio100 = 1: BOE panel`.
The maintenance machine is a CSOT unit, and a firmware image built for the other panel's electrode drive would scan, checksum
and calibrate exactly as this one does while sensing nothing.

## 3. What went onto the driver because of it

`piano-touch-panel=N` picks the image (0 CSOT, 1 BOE) instead of the pin, so the panel question can be A/B'd without a rebuild,
and `piano-touch-raw=S` prints the plane as the controller sent it - `raw N: min A max B mean C at row R col Q | delta D..E |
type T, 40 x 60` - which separates "a live plane that senses nothing" (stable mean, small noise band, unchanged under a finger)
from "a plane read from the wrong place in the packet" (the numbers wander with the packet). Host-tested in
`package/PianoTouch/tests/touch_host.cpp` (a flat plane reads flat; a blob's raw peak reports its value and its node).

## 4. The device-side switch is not in this install set

`tooling/native/device-switch-round.ps1 -Direction android` set the SDAM flag (`flag before: 0x00` to `flag after: 0xa1: next boot
once: Android`), macOS restarted, and the board came back into macOS with the flag **still** `0xa1` - nothing consumed it. The
selector lives in the combined `boot_a` (`out/persistent/boot-a-combined-ul18-sealed.img` `624535ff...`, the image the 11-30
device-side rounds ran on); this install set's `boot_a` is `df6d5a18...` (`boot-piano-macos-persistent-v6-sealed.img`), which has
no selector. Until that image is back, switching means the PC-side boot-set exchange, and the acceptance leg "the menu on the
tablet itself" cannot pass.

The PC-side leg works and is what was used today: `tooling/native/switch-round.ps1 -To android` reached ABL fastboot by the
console reset, flashed `boot_a` with this unit's HyperOS boot image (`7c444a2d...`), rebooted, and HyperOS was up with
`sys.boot_completed=1`, `ro.boot.slot_suffix=_a`, `ro.build.display.id=BP2A.250605.031.A3` and its marker written
(`logs/switch-rounds/1202-122506-to-android-glassab-b1-android.md`, exit 0 PASS). One trap on the way: `piano-console.ps1`
cannot open COM5 while `capture-com.ps1` holds it, and `switch-round.ps1` sends its reset there - the first round died waiting
for ABL with no error, the round after releasing the port reached fastboot in 11 s.

## 5. Build tree rule learned

`~/Codex/native-main` had `out` symlinked to `~/Codex/upstream-tip/out`, and the kc build there stopped on
`native kext rule: .../out/k27/kext/PianoA830.json is not a descriptor of this repository (tooling/k27/kext/)` - the artifacts
under that `out` were built by a different tree. The kc build belongs in the tree that owns `out`: `upstream-tip` is now at
`fork/main` (`3e204e71`) with its old work in a stash (`tip experiments before building the ul69 kc from fork main`), and the
ul69 kernelcache builds there (`/tmp/ul69-build.log`, screen `ul69`).
