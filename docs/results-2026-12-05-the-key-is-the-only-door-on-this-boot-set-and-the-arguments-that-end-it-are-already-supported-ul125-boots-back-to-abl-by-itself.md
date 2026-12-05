# The key is the only door on this boot set, and the arguments that end it are already supported: ul125 boots back to ABL by itself

Answering "why does every round need a hand on the power key" on the installed set (`ul113-budget.img`, boot up since
04:19, ~1 h 56 m at the time of the probe). The kernel is alive and talking: `PianoA830: R3a TEMP at-us=` advanced
6,884,402 ms -> 6,963,525 ms while the wall clock moved 79 s, and `PianoTouch: raw 3435` and `PianoPower: [6960s]` were
still being produced. Nothing on that live system can be reached:

| channel | what it said |
| --- | --- |
| `ssh piano@192.168.31.98:2222` | `Connection timed out`; ARP had no `.98` at all |
| WiFi (kernel side) | `level 8: the station is up 9 ms after the association`, but every RX round reports `0 delivered: no queue` and `RXDMA 223 (errors 3:223)`, so no DHCP, no client |
| USB `net` | `link up, (no name yet) down; from the Mac 0 frames (713 NTBs); drops: receive 727 (queue)` |
| COM5 | log stream only; `piano-console.ps1 -Line reset fastboot` drew no reply and `fastboot devices` stayed empty for 22 s while the counters kept walking |
| COM6 | the `pianousb-shell` user pipe, silent because userland is the stuck side |
| COM7 | answers `n` to everything: the HID injection parser, no verbs |
| `adb` / `fastboot` | empty |

So this boot set has no software door, which is the entire reason a person was needed: a new boot set is only writable from
ABL fastboot, and ABL was only reachable with a 15-20 s power + volume-down hold. Recorded the same way as
`docs/results-2026-12-04-the-console-monitor-goes-silent-in-the-parked-restart-so-the-unattended-door-needs-the-power-key.md`;
this table is the second observation of it, on a boot that reached the desktop rather than a parked restart.

What ends it does not need new code. `tooling/k273/build-k273-esp.py` already knows the pair from k27 0056 and 0057, and
`docs/boot-guard.md` has the table: `piano-reset-after=N` owns the Gunyah watchdog and ends the boot with a restart, and
`piano-reset-to=bootloader` keeps the SDAM restart reason at 2 so ABL lands in fastboot instead of booting again. Putting
both on the *default* entry, rather than only on the builder's `-diag` entry, is what makes every boot self-returning:

    --arg piano-reset-after=1200 --arg piano-reset-to=bootloader

`out/persistent/ul125-adcwatch-door.json` confirms it on the line the loader reads: `cmdlines/macos` carries
`piano-long-boot-args=1 ... piano-reset-after=1200 piano-reset-to=bootloader` (749-byte entry, split layout), `default = macos`,
and the seed `b2583ea517732505` / `linux_data` LBA 117735999 bindings are unchanged. `check-daily-args.py` says PASS and
`check-image-carriers.py` says all seven needles CARRIED, including `adc-stall-line` from `1f68bcfa`, so ul125 is ul124's
kernel plus two boot arguments and nothing else.

The other half is `tooling/native/door-loop.ps1`, which serves the arrivals: with a queued image it writes that boot set
through `esp-write-round.ps1 -FromAbl`, with an empty queue it reboots the installed system so the tablet keeps cycling
into macOS instead of sitting at ABL, and it holds instead of guessing when the queue names a file that is not there or a
hash that does not match. `door-loop.ps1 -SelfTest`: PASS, 7 arrivals graded, no wire and no write.

This is a diagnostic boot set, not the daily line. The boot guard defers while `piano-reset-after` owns the watchdog, and
the end of the boot is a restart with `data-persist=2` mounted rather than a clean shutdown, which is why the daily line
stays without those two arguments (`docs/boot-guard.md` section on the installed sets) and why acceptance rounds are built
without the door.

What this does not decide: whether the ADC stall of `docs/results-2026-12-05-the-board-temperature-froze-at-boot-26-s-and-the-adreno-stayed-at-160-mhz-for-the-rest-of-that-boot.md`
recurs on these self-returning boots - that is ul125's first job, now with the phase stamps in the report line - and whether
the arrival is the arguments' own restart or the watchdog's bite behind it.
