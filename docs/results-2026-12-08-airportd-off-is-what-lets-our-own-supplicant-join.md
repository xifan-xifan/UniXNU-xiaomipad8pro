# 2026-12-08: keeping airportd off the interface is what lets our own supplicant join

## The verdict

One switch, same image: with `com.apple.airportd` disabled in launchd's override database, the installed
`ul169b-wifidelay.img` (image `0eeb8e41`, ADT `9b5d7aae`) associates by itself at level 7 and the desktop boots
with a working network. It is the first time this unit has had an IP and an answer from the internet.

    kern.boottime 1796681620 (Tue Dec  8 06:13:40 2026), board answered over the USB link at 169.254.43.113
    en0: inet 192.168.31.98 netmask 0xffffff00 / status: active
    route: gateway 192.168.31.1 interface en0
    ping 192.168.31.1: 3 transmitted, 3 received, 0.0% packet loss (4.330/5.444/7.554 ms)
    curl https://www.apple.com/library/test/success.html -> https=200 time=0.354
    machdep.piano_wifi_tx_stats: submitted=3205 completed=3205 acked=3156 not_acked=0 (still climbing 4 min later)

## What airportd was doing to the join

Every boot that had airportd running reached level 7's ladder and then cancelled it. The ladder got as far as the
peer's data set-up, 22 ms later our own power handover arrived, and the ladder took it as the user turning the
radio over:

    step 701: waiting for the join profile                     [+5667 ms]  handed over after 2 ms
    step 705 the peer / step 706 the peer's map / step 707 the peer's data set-up   [+5898 / +5930 / +5938 ms]
    PianoWifi: PianoWifiPowerLifecycleV1 request on serial 0: power 1, join 1, cycle 0
    step 715: the teardown [+5961]   step 717: stopped [+5993]
    machdep.piano_wifi_tx_stats: submitted=0 completed=0 acked=0     PianoWifiEndsV1 ... noassoc 1     en0: status: inactive

`PianoWifi.cpp:4676/4686` cancels a join whose owner is not the native one on any power ON or user OFF, so a
file-sourced join loses to whoever asks for power. With airportd gone the handover never comes, and the same
`piano-wifi-supplicant` that had never sent a frame submits 3205 and has 0 unacked. airportd was also reading the
driver's scan list all the way to its end (`scan 46..54 ... 32 record(s) served`) without ever associating, and its
session to SEP timed out (`ACMTRM: waitForSEPEndpoint: timed out ... timeoutMs=5000`).

## What is codified

* `tooling/native/piano-wifi-airportd.ps1` applies, grades, and rolls back the state:
  `-Mode off` (disable + bootout), `-Mode check` (the PASS line below), `-Mode on` (enable + bootstrap). PASS needs
  the override set, no airportd process, `en0 status: active` and a 200 from an https request. Rollback is
  `tooling/native/piano-wifi-airportd.ps1 -Mode on`.
* `tooling/native/daily-checks.ps1` now reports the association, the gateway, one real https request and who owns
  the join, and calls FAIL when `en0` is not associated.
* `tooling/userland/piano-airportd-kick/piano-airportd-kick.sh` exits 0 when the owner has disabled the daemon
  instead of waiting 10 s for an adoption that cannot happen and then asking launchd for a disabled service.

    06:31:31 | WIFI-AIRPORTD: PASS airportd=disabled en0=active https=200 acked=3156

## Where the state lives, and what is still owed

`launchctl disable` writes `/var/db/com.apple.xpc.launchd/disabled.plist`, which is on Data: it survives reboots
and ESP swaps (verified across the 05:5x and 06:13 boots) but not a rebuilt Data. Re-run `-Mode off` after reseeding.

Not done, in the order they matter: the root cause is still the cancel itself (a join the ladder started must not be
cancelled by the power ON that the ladder itself causes), the acceptance rounds are still unrecorded, and the ladder
is still a one-shot per boot, so a failed join means a reboot rather than a retry.
