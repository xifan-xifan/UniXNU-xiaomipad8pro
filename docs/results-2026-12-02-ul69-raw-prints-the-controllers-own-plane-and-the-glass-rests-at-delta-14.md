# 2026-12-02 ul69-raw prints the controller's own plane: the glass rests at delta 14

`ul69-raw` (ESP `95763381c54027991712edef3a8ea5e08c976e4d296feba0198e3101fb391581`) is `ul68-cadence` with a fresh kernel collection
and two line changes: `piano-touch-inject` dropped (the synthetic slide had no business in a round that judges the glass) and
`piano-touch-raw=2` added, which makes PianoTouch print the 40 x 60 plane exactly as the NT36532 sent it - before the decoder, the
tracker, the threshold and the HID path. Console: `logs/usb-console/ul69raw-first-com.log`.

## The plane at rest

Seven one-minute bins of a quiet board (nobody within reach of the tablet):

```
13:18  lines   32  plane 9944..10071  delta -14..12  quiet
13:19  lines   30  plane 9948..10071  delta -11..13  quiet
13:20  lines   29  plane 9949..10071  delta -11..10  quiet
13:21  lines   30  plane 9950..10071  delta -12..13  quiet
13:22  lines   31  plane 9948..10076  delta -11..11  quiet
13:23  lines   29  plane 9950..10075  delta -11..14  quiet
13:24  lines   15  plane 9948..10071  delta -12..12  quiet
```

The sensor is alive and steady: a baseline of about 10000 counts, a total idle spread of about 130 counts across the whole plane and
a frame-to-frame delta of about +-12, with the strongest node always at row 24 col 1 (the same node every frame, so it is the
plane's own DC structure and not a transient). A fingertip is a few hundred counts on the affected nodes, so on this scale the
verdict is not subtle: `tooling/native/touch-raw-envelope.ps1` prints these bins and calls MOVED at |delta| >= 40, and its
self-test (`logs/touch-raw-selftest.log`) proves it says MOVED for a delta of 4980 and refuses a log that carries no raw lines.
The same numbers at 23:08 on the same boot (`delta -11..12`) mean nothing has drifted in ten hours.

## What this does and does not decide

The read path is intact (frame 5449 B, `payload 5192`, checksums clean), the controller is in active scanning (`mode 1 taken`,
`reset state 0xa3 calibrated`, `baseline command (1) taken`), and the plane is being sampled continuously. What is still open is
whether the analog front end is configured the way the vendor configures it: the panel image comes from one GPIO, and the vendor
also loads a per-panel `mp_` blob and reads a per-panel `thp_config.ini`, neither of which is in the upstream firmware directory.

Two identity facts, learned the hard way today:

- The DPU's panel choice is not an independent witness. `PianoDpu: panel id gpio100: cfg 00000000 io 00000001 -> p81 35-02-0b`
  and `PianoTouch: firmware: lcd-id gpio100 = 1: BOE panel` are the same single input, so a working display does not corroborate
  BOE for touch. `piano-touch-panel=N` is what A/B's it.
- The unit's own vendor files exist but are not readable from the running HyperOS as `shell`: `/odm/firmware` lists
  `novatek_nt36532_piano_fw_{boe,csot}.bin`, `novatek_nt36532_piano_mp_{boe,csot}.bin` and `piano_nova_{boe,csot}_thp_config.ini`
  by name, and reading one answers `Permission denied`; `/proc/device-tree` lists directory names but refuses every property file.
  macOS offers no raw path either (`ls /dev | grep sd` there is just `sdt`), so the only channel that can pull them today is the
  maintenance image's `tablet.sh` (`peek`/`send` read any LUN 0 region), which is a read of the medium and writes nothing.

## The Android leg, run today

`switch-round -To android` brought HyperOS up (`slot _a`, `OS3.0.309.0.WPYCNXM`, `sys.boot_completed=1`), and `adb shell getevent
/dev/input/event11` - `NVTCapacitiveTouchScreen` - is readable by `shell` without root: 60 s produced zero events and exited 124
(`timeout`), i.e. the channel works and the untouched glass is silent, which is the correct negative control. A finger there would
be one command away, and it is the test that separates hardware from our initialisation; the owner had not touched the glass inside
the window, so no verdict was taken and the board was handed back to macOS (`switch-round -To macos`, `boot_a` back to
`df6d5a18...`).

## Install record

`esp-write-round -Tag ul69raw` (`logs/ul69raw-flash.log`, `maint-session exit=0`): the store at LBA 117735999 on `linux_data`
(seed `b2583ea517732505`, generation 6, bound) is the one this ESP resumes, the ESP was written and read back, the pre marker
`67acf7ea8bf139848687f10b17363d33` came back after the reboot, `mode: live 120 Hz`, `shot: source=flip` 5,787,134 B, slot bits
unchanged (`retry:a 6`, `successful:a no` - this set has no selector to consume the boot flag, see the selector row of the
`ul68-cadence` record), no FAIL line.
