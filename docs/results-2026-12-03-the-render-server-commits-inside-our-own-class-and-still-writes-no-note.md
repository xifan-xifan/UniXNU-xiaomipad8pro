# 2026-12-03 11:45 the render server commits inside our own class and still writes no note

## What is on the medium

Three install sets went onto the ESP today, each one the previous set with a single thing added, the boot line byte for byte the
same, seed `b2583ea517732505`, store `linux_data` LBA 117735999 and `boot_a` `df6d5a18...` untouched:

| set | ESP sha256 | plugin sha256 | CDHash | what it adds |
| --- | --- | --- | --- | --- |
| ul78-hold | `76ac3275e862fa14...` | - | `4eeb074d...` | frontend 0015: `available()` names the gate that closes instead of answering a bare `false` |
| ul79-hold | `e5fcf817c76afbc8...` | `d86fbf6b25aa7f44...` | `769b1f80...` | frontend 0016: the hold moves from `commitAndWaitUntilSubmitted` to `commit`, ended by the runtime's `didSchedule` |
| ul80-hold | `a108a52570d68329...` | `689efe07ada5a800...` | `992556e2...` | frontend 0017: the hold's own verdicts go to a file, with the thread name and the queue of the first commits |

`ul78-hold` is the first set whose daily table is complete: `daily-checks -Tag ul78hold` exit=0, and the same on `ul79hold`
exit=0 with exactly one FAIL, `cadence: 59.99 Hz with WindowServer at 1.9 % CPU`. Nothing else moved.

## The ABL park was our own reboot, not the plugin

After the `ul79` bundle swap the tablet sat in ABL fastboot for 17 minutes and the swap declared `exit=11`; a host
`fastboot reboot` reached the desktop 48 s later, running `769b1f80`. The reason is in `docs/boot-guard.md` 3: the guard holds the
restart reason at "bootloader" until its `piano-boot-guard=180` health decision, so a `shutdown -r now` issued before that
decision parks the *next* boot in ABL. `metal-bundle-swap.ps1` rebooted at whatever moment the push finished. Fixed in
`c8f378ae`: the swap waits for uptime 190 s before rebooting and reboots a host-detected fastboot park up to three times. The
same commit gives `ul77-resume.ps1` a `-LogName`, so a round no longer appends to ul77's log.

## The file sink works - for everyone except the render server

`ul80` writes, per process, `/private/var/ngpu/debug/hold-<progname>.txt`. On the boot it came up on, six processes had written:
ControlCenter, NotificationCenter, `com.apple.dock.extra`, `piano-frametime`, `piano-play-probe`, `sips`. With the census gate
file created by hand (`touch /private/var/ngpu/debug/census-log`, removed afterwards) ten more census files appeared within
12 s. There was no `hold-WindowServer.txt`, and no `census-WindowServer.txt`.

Meanwhile the render server is certainly running this binary and this code:

- `lsof -p 158` maps `/Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/NativeAdrenoMetal` - the file whose CDHash the
  swap proved - and no other copy of the bundle exists on the system.
- `sample WindowServer 40` during the silent animation page (`logs/ws-samples/ws-ul80wsh.txt`) puts 116 samples on
  `-[NBCommandBuffer commitAndWaitUntilSubmitted]`, 84 of them in `waitUntilScheduled -> encodeDrain -> condition_variable::wait`
  and 32 further in `waitUntilScheduled`, on `Thread_590: ws_main_thread`. That is the method 0016 rewrote to
  `[self commit]; [self waitUntilScheduled]`, and `frontend.mm` defines `- (void)commit` exactly once (line 4359) inside
  `@implementation NBCommandBuffer` (line 4052), with `self.committed=YES` only at 4370 - after the new note.
- `Thread_947: com.apple.coreanimation.display.external-0` exists in the real WindowServer, so `displayhold::displayThread()`'s
  name test is satisfiable, and `native-metal-encode` (0008) is live in the same process.
- WindowServer runs as uid 88 (`_windowserver`), and uid 88 owns `/private/var/ngpu/debug` as `drwxr-xr-x`; `tu-debug` in that
  directory carries the same uid. A `sudo -u _windowserver touch` there succeeded.

So one of two things is true and they lead to different work: either `[self commit]` does not reach the patched implementation in
the render server - in which case the hold belongs somewhere the sample already shows moving, `waitUntilScheduled` or the encode
handshake - or the render server cannot write where the notes go, in which case every earlier "the plugin says nothing" reading is
a blindness rather than a verdict.

## What ul81 settles

`ul81-hold.img` `ea359268a58ea88d...`, plugin `f1512ab6c55925...` CDHash `c45e8eb0...`, moves the notes to the world-writable
`/private/tmp`, adds a `__attribute__((constructor))` line per process that loads the plugin, and leaves the `errno` behind when
an open is refused. A `hold-WindowServer.txt` with only `loaded` in it means the frontend in the render server never reaches
`commit`; no file at all means the notes had nowhere to go and every silent round so far was blind.

## Finger verdict on the touch axis

The owner was at the tablet on the `ul78-hold` boot (09:45, `piano-touch-stage` 7, `piano-touch-flip=2 piano-dpu-flip=4`, inject
absent) and answered the protocol run with "the cursor follows, the directions are right" - both legs. Recorded as
`logs/touch-axis-ul78-finger.json` and `logs/touch-axis-ul78-finger-lr.json`, which is what `esp-write-round.ps1`'s FAIL-0c
guard and `daily-checks` 4b3 read. `ul79`-`ul81` change only the Metal plugin and the trust cache, so they run the graded knobs.
