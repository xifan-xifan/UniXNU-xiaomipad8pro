# 2026-12-04 late: the sound fix is on the unit, and the ledger that says so had to be repaired first

## The set landed without a hand on the power button

At 22:41 the installed macOS stopped answering on the command channel (ping fine, TCP 2222 open, no banner, 21 s with no
`ssh` answer), and the console's command thread stopped executing: bytes typed were still echoed, `piano>` never came back,
so `reset` and `panic` were both out. At 23:06 the unit was sitting in ABL fastboot on its own (`7ccdd855 fastboot`), which
is the door k27 0081/0082 cannot open from the running system - so the write that had been waiting on a hand went through
without one.

`tooling/native/esp-write-round.ps1 -ESP ul110-audioguard.img -Expect d1532bc6838af196d30df33b24912d8b711b4ca03519372614832618fa50a51b -Tag ul110 -FromAbl`:
local digest matched, ESP backup verified before the write, the Data store header read back as the same seed
(`b2583ea517732505`, generation 6, bound to LBA 117735999), the ESP written and read back through `/dev/sda37` and `/dev/sda`
as `d1532bc6838af196...`, `check` clean, `maint-exit` back into ABL, `reboot` into macOS. Log `logs\ul110-flash.log`,
phase lines in `logs\ul110-arrival.log`. First boot: `mode: live 120 Hz`, `clean: shown 445 ... failed 0`, panel shot
`source=flip ... 6172470 B` (a live frame, not the boot framebuffer). Slot metadata on the way out:
`slot-retry-count:a: 3`, `slot-successful:a: no` - unchanged from earlier rounds, still a thing to verify rather than assume.

That ESP carries the two audio commits that had never been on hardware: `6c0536d0` (hold a charger-domain blip instead of
muting for the rest of the boot) and `64ff6576` (name the guard verdict on the line every round already reads). The console
says so directly, 21 s into the boot:

    PianoAudio: dsp: a charger blip with the channel still up holds the stream and settles again, 3 time(s) this boot (piano-audio-guard-recover=3)

So the mute-after-a-few-fullscreen-transitions the owner keeps hitting was not a relapse of a fixed bug: no set on this unit
had the hold in it, and `docs/results-2026-12-04-the-sound-fix-was-never-on-the-unit-....md` was right. Whether it holds on
hardware is still open: that needs the fullscreen churn with the guard verdict line read afterwards, inside the 09:00-22:00
window (owner's quiet hours).

## The carrier ledger was grading reads that never happened, and four bugs came out of it

`tooling/native/set-carriers.ps1` is what tells a leg whether the fix it is grading is even on the board. Run against this
boot it said `READ FAILED | the boot log held no PianoAudio line at all` while the console printed that very line, and the
reasons were four separate holes, each of which had been silently reading nothing:

1. `ssh @SSH host 'sh -s'` with a redirected stdin: the joined `-oUserKnownHostsFile=<path>` array element arrives as
   `-o UserKnownHostsFile` with no value (`command-line line 0: no argument after keyword "userknownhostsfile"`). Every
   option is now spelled out in the call, as `esp-write-round.ps1` already did.
2. `kern.bootargs` is the 1024-byte legacy clip and `kern.piano_bootargs` is `unknown oid` on this kernel
   (`docs/boot-args-length.md` describes 0076's merged view; it is not in what we run), so an argument carried in the ADT
   tail read back as `NOT ARMED`. The driver's own line naming the argument is now accepted as arming evidence, which is
   what it is: the line above is proof `piano-audio-guard-recover=3` reached PianoAudio.
3. The predicate line was built with PowerShell quote-doubling and reached `sh` as a syntax error, and the CONTROL line lost
   its closing parenthesis; the fix builds the ask in `New-BootLogAsk` from named quote characters and the selftest grades
   quote counts and paren balance, because an unbalanced ask is exactly the silent-empty-read class of bug this file exists
   to refuse.
4. `log show --last boot` on this board is not this boot's log: the short grep returned the guard line dated
   `2026-11-24 21:52:30`, and the same CONTAINS phrase answered nothing on a second run minutes later (the RTC is re-read
   and the clock jumps, so the log store's boot boundary is not trustworthy). The ledger now takes `-ConsoleLog <capture>`
   and grades the boot from the console capture the PC already keeps - a file that covers exactly the boot the cable was
   open for - keeping the board's log store only as the fallback, and refusing with `READ FAILED` when the capture holds no
   line for that driver at all. `overnight-suite.ps1` forwards `-ConsoleLog` but only one its caller named: the resident
   capture spans reboots, so guessing there would let an older boot's line read as an installed fix.

Graded against this boot's capture (`logs\usb-console\ul110-first-com.log`):
`audio-guard-verdict: PRESENT`, `audio-charger-hold: PRESENT`, `damage-copies-off: NOT ARMED` - the last is correct, the
white-control arm (`native-gop-display-damage=0`, `ul109-damage0.img`) is not installed. Host side:
`tooling/native/tests/test-set-carriers.ps1` extended (predicate quoting, control parser, capture reader, capture transport
in `chain-damage-ab.ps1`, suite forwarding), all 12 host tests under `tooling/native/tests/` green.

## Also recorded, not yet chased

* The console monitor thread stops executing commands while still echoing them (`execute()` consumes a line once, and a
  thread blocked inside a command leaves every later line dropped in silence). It is the only unattended reboot path we
  have, so a wedged thread is worth a notice line and a timeout, not silence.
* Userspace was frozen for ~25 min before the unit landed in fastboot; nothing in `logs\usb-console\` marks a panic.
* `tooling/native/flash-on-arrival.ps1` is new: it waits for the unit in fastboot and then writes, reboots and reads the
  carriers without anyone watching, with a selftest for the wire sample so a stranger's phone in fastboot is never flashed.