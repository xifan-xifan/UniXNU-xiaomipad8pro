# A restart asked for from macOS left no trace in the kernel, and the monitor that could restart it is deaf

The unattended door at 04:14:25 asked the running macOS for one restart over ssh - `sync; shutdown -r now` - with
`machdep.piano_bootflag` already reading 161 (once-android), so the next boot was meant to be HyperOS, whose bootloader ask
opens ABL fastboot and lets the ESP write happen with nobody at the tablet. What came back was silence on every channel, and
the reading below says why: the restart was never asked of the kernel.

## The board is the same boot it was before the request

Two independent clocks agree. `uptime` over ssh at 04:05 read `up 13 mins`, which puts that boot at 03:52. The console at
04:44 prints `PianoA830: R3a COUNTERS at-us=3215924265` - 3215 s - which puts the same boot at 03:51. Between those two
readings the kernel threads are healthy and advancing: `vote=1919 sent=1927 ack=1927`, `seq=31401`, `PianoThermal: [3214s]`,
`PianoTouch: raw 1585`. Nothing restarted; userland simply went away.

## Not one restart line reached the console

The resident capture covers 03:33 to 04:30 in 31,615 lines. Grepping it for `Userspace teardown`, `reboot: pid 1`,
`armed for the`, `piano-restart`, `restart reason` and `reboot_kernel` returns **nothing at all**. The 03:36 instance on the
same set at least printed `Userspace teardown took: 71007 ms` and `reboot: pid 1 launchd opt 0 error 0` before parking, so
this is a second, earlier failure shape: the request died in userland, above everything the arm trace can see. That also bounds
what the 0084 kernel can answer - it traces `reboot_kernel` and `arm()`, and neither was entered here.

## Every software door is shut in this state

Wi-Fi ssh is silent. The USB network function enumerated (`USB\VID_1209&PID_0001\PIANODBG`, `MI_06` as UniXNU piano network,
the Windows side up with an APIPA address) and `169.254.80.2:2222` still times out, so there is no address to talk to. No adb,
no fastboot. COM6, the user pipe, answers nothing because `pianousb-shell` is userland. COM7 answers `err verb`, which is the
HID injection parser, not a monitor. COM5 is the only port with a `reset` verb (`package/PianoDwc3/PianoDwc3.cpp:850`) and it
did not reply to `uptime` in a 12 s window that carried 95,760 bytes of log - the same deafness recorded on 2026-12-04 in
`docs/results-2026-12-04-the-console-monitor-goes-silent-in-the-parked-restart-so-the-unattended-door-needs-the-power-key.md`.
So the one action that has no software door remains a long press of the power key (15-20 s) and a short press after it.

The design consequence is blunt: a restart asked of the running macOS is not an unattended door, and a board in this state
looks alive on the console while being unreachable. The next set therefore carries the arm trace so a restart that dies says
where it died, and the acceptance rounds should prefer the doors that end in ABL (the Android ask, or a fastboot `reboot`)
over `shutdown -r`.

## What was built for that, and a build-host correction

`kernel-k273-0084-s0001-native.macho` (27,672,584 bytes, `c71fe3d0...`) is the installed kernel plus the 0084 prints, linked
at the same addresses as the installed collection: a layout run that regenerated `k27/segaddrs.sh` one page over produced a
collection build that stopped at `pointer at 0xfffffff00c8a0018 is outside __DATA_CONST/__DATA`, and with the original
addresses restored the same kernel links and the collection builds. `kc-ul120-armtrace.bin` (115,130,368 bytes,
`20eecfb9...`) is the same size as the installed `kc-ul113a.bin` and carries `reboot_kernel entered`, `armed for the` x3,
`charger blips held`, `live: speaker: STOPPED:` and `already started by`. `ul120-armtrace.img` (`3f1e2b79...`) puts that
collection on the daily line plus `piano-touch-inject=1`: `check-daily-args.py` PASS, `check-image-carriers.py` CARRIED on all
three required needles.

Two things about the build host are worth keeping, because both cost an hour: the Mac clone still carried the stale
`LEGACY_READERS` pair that this repo reverted in `74434e7c`, and with it `build-k273-esp.py` refused every set with
`macos-diag: piano-usbnet-address cannot read piano-usb-net through kern.bootargs`; those two lines are removed there now.
And a needle for the trace is in `configs/image-carriers.json` under `reported` (not `required`, so flashing the daily set
stays allowed): it reads `CARRIED` on ul120 and `MISSING` on ul113, so the trace can be proven from the bytes before a cable
is needed.
