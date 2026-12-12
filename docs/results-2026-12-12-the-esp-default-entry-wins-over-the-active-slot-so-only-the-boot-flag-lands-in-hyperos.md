# 2026-12-12 - the ESP default entry wins over the active slot, so only the armed boot flag lands in HyperOS

Board `7ccdd855`, installed set `ul257-blendalpha.img` (`3359452e5cb5e63dddea800894f2101f8608be3888fbaeef8c716b4db45bbd20`). The owner
asked for the tablet back on HyperOS, which is the second time this week the switch has been done by hand, so the two routes are
written down here with what each one actually does.

## 1 Setting the active slot does not select HyperOS while a UniXNU boot set owns the ESP

    20:59  piano-console -Port COM5 -Line 'reset fastboot'   ->  7ccdd855    fastboot
    20:59  ensure-hyperos.ps1: slot=a unbootable=False retry=3 ; reboot
    21:05  fastboot devices: empty, adb devices: empty
    21:05  UART: PianoA830/PianoPower lines, at-us=265000000 (265 s of uptime)

The board restarted at 21:01 and came back into macOS: the UART is speaking our kexts, and `at-us` is four minutes old. ABL took the
ESP entry rather than slot A, which is what `android-door-chain.ps1` recorded on 2026-12-04 for `reset fastboot` and re-records for
`--set-active` here. `ensure-hyperos.ps1` is still the right repair for a board parked at ABL with a spent retry count - it clears
the unbootable mark, which is what its header says it is for - but a `fastboot reboot` out of ABL is not a way to HyperOS.

## 2 The flag is the way, and it is the packaged phase A of the android door

From the running macOS, over the ssh port:

    sysctl -n machdep.piano_bootflag                 -> 0
    sysctl -w machdep.piano_bootflag=1               -> machdep.piano_bootflag: 0 -> 225
    shutdown -r now

    21:04  adb devices                                -> 7ccdd855    device
           ro.build.display.id       BP2A.250605.031.A3
           ro.build.version.incremental OS3.0.309.0.WPYCNXM
           sys.boot_completed          1

HyperOS 3.0.309 is back and untouched. `tooling/native/android-door-chain.ps1` phase A is this same pair of calls plus the restart
through launchd; it was the tool for the job and was used by hand here only to record the two answers separately.

## 3 What has to be quiet while the owner is on Android

`door-loop.ps1` decides on every fastboot arrival, and with an empty queue its decision is `reboot` - which, by section 1, boots
macOS. A loop left running therefore pulls the tablet out of HyperOS by itself, so it is stopped (pid 47264, killed 21:03) rather
than left with an empty queue, and it has to be started again deliberately when the macOS rounds resume.
