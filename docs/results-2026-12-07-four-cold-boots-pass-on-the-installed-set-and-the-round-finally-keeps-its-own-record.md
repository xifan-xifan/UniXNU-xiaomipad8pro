# Three more cold boots pass on the installed set, and the round finally keeps its own record

Measured 2026-12-07 between 05:00 and 05:35 local (board clock 13:00-13:35), on the installed set
`ul141-gpuview.img` (`out/persistent/installed.json`, image sha256 `26069e64dc73c0ce...`, written 2026-12-06 22:02).
Nothing here needed a key, a button, or a person.

## Cold boots, on this image, not on an earlier one

`tooling/native/cold-boot-round.ps1` ran four rounds: `ul144-cold1` (mode shutdown), `ul144-cold2` (mode detached),
`ul144-cold3` and `ul144-cold4` (mode shutdown). All four PASS: a marker file written before the restart reads back with
the same md5 after it, `kern.boottime` moves forward, and the board reports its own guard line at read-back
(`exec of launchd at 1 s; watchdog on (32 s bite), holders guard`).

| round | mode | boot before | boot after | marker |
| --- | --- | --- | --- | --- |
| ul144-cold1 | shutdown | 1796590848 | 1796591004 | `800394f6...` read back |
| ul144-cold2 | detached | 1796591210 | 1796591372 | `3f0017b3...` read back |
| ul144-cold3 | shutdown | 1796591965 | 1796592116 | `4231c7c8...` read back |
| ul144-cold4 | shutdown | 1796592418 | 1796592518 | `97695605...` read back |

The switch ledger for this same image was already green the night it was written: `ul141acc2-sw1/sw2` to HyperOS and back
(`logs/switch-rounds/1206-2254*` through `1206-2305*`), each leg ending with `target check exit code 0 PASS` and
`slot a: successful`. With the four cold rounds credited, `acceptance-summary.ps1 -Prefix ul144,ul141acc2` moved from
56 open rows to 45.

## The round wrote nothing down

`cold-boot-round.ps1` printed its verdict and stopped there, while `acceptance-summary.ps1` reads cold boots out of
`logs\*<prefix>*.log` looking for the line `### round <name> PASS`. So four passing cold boots were invisible to the
ledger, and every earlier session had to re-run them to prove them again. The script now keeps one transcript per round at
`logs\<Name>.log` (`Start-Transcript`, stopped on both exit paths), verified by `ul144-cold4`: the round passed and the
2744-byte record carries both the `### round ul144-cold4 PASS` line and the mode line. The three earlier rounds are
recorded by hand in `logs\ul144-cold{1,2,3}.log`, each file saying in its own first line that it was assembled from that
round's stdout after the fact.

## Two things this exposed about the console

`ul144-cold3` first ran in mode shell and stalled: `capture-com.ps1 -Resident` from 2026-12-06 17:34 was still alive, held
COM5, and its yield rule left it standing down (`standing down: the marker is 5.4 s old, no port opened`) instead of
handing the port to the round that had just claimed the `.busy` marker. With the stale captures stopped, the round opened
COM5, COM6 and COM7 in the same second. So a resident capture that outlives its session is not merely idle, it blocks the
next round's console, and the round loses the race for COM5 while still getting COM6.

The capture then showed something that changes what the host can ever read: the first console line of that boot is at
`at-us=359721284`, about 359 s after the kernel started, because the CDC-ACM gadget is created by PianoDwc3 and does not
exist before it. Everything a kext prints at load is therefore before the port. That is the same wall the carrier reads
hit from the other side: this boot's os_log store carries 42 `PianoAudio` lines and neither rule declaration
(`charger blip`, `late stops back to back`), so a load-time line is unreadable from the host on an installed set by either
route. The two `NOT CARRIED` carrier grades in `logs/ul144-carriers.log` are source-limited, not a missing fix, and the
image itself carries both needles (`check-image-carriers.py` on `ul141-gpuview.img`: all nine CARRIED, these two at
0x90c3f34 and 0x90c8aa4). `check-daily-args.py` on the same build record: PASS.

## What is actually failing now

The in-device selector switch is the real open failure, and it is failing on this image:

```
23:05:56 | flag before: flag 0xa1: default macOS, next boot once: Android
23:05:56 | request once-android: flag 0xa1: default macOS, next boot once: Android
23:05:57 | rebooting macOS; the selector on the tablet decides
23:14:15 | FAIL: HyperOS did not come up, the flag did not reach the selector
23:18:18 | FAIL: no adb to ask HyperOS
```

Two things to note. The flag already read `next boot once: Android` *before* this round asked for it, so a once-request
was pending going into a boot that still chose macOS. And the second leg grades nothing about the tablet menu, because
HyperOS was never up to be asked - only the to-Android direction was really tested. Right now
`sysctl machdep.piano_bootflag` reads `0` on the board, so nothing is armed and a plain reboot lands in macOS; note also
that `bootflag.sh` without `PIANO_BOOTFLAG_BACKEND=sysctl` always answers `no sdam@7100 nvmem device` on macOS, which is
the Linux backend talking, not a broken flag store.

Next: whether the selector consumes the once byte at all on `ul141`, and whether the `0` read now is a consumption or a
missing read - the Android-side path (`piano-boot` on HyperOS, and the PC legs) is the reference for both.
