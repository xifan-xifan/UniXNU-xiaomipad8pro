# The restart rounds graded a clock, and the retained console says the halt reached PSCI (2026-12-06)

## 1. What the two graded restarts said

`tooling/native/normal-restart-round.ps1 -Tag ul139nr2 -Tries 2 -UptimeFloor 200` on 0089 (`ul139-swapwait`, ESP `3309a6e7...`):

    17:48:27 | try 1 : guard=[healthy; restart reason normal; ...] uptime=3m
    17:51:05 | try 1 : FAIL-4 back after 151s, at or past the piano-restart-failover deadline
    17:53:27 |   issuing /sbin/shutdown -r now
    17:55:52 | try 2 : FAIL-4 back after 138s, ...   tally: failover=2 of 2

Without `-UptimeFloor` the same tool reported one park and two unreachable, which is the documented route, not a new fault: the boot
guard holds SDAM 0x48 at 0x04 (bootloader) until its 180 s health point, so a restart asked for in the first three minutes is a
restart into ABL fastboot (`docs/results-2026-12-04-both-witness-channels-close-at-shutdown-start-and-the-park-has-two-routes.md`).
The floor is what separates the two, and both graded tries ran past it: the board came back into the installed system every time.

## 2. The retained console reached the halt, and what that tail really is

`tooling/native/console-witness.ps1` (RAM-only: `fastboot boot` of the dump image, one `oem dump 9cb00000 700000`, one
`get_staged`, then back to the installed set) decoded 1,331,524 bytes of the retained XNU console ring into
`logs/wit1206-xnu.txt`. The last lines of that boot were PianoWifi's teardown and then:

    piano-restart-failover: armed for the machdep.piano_restart_started restart: the tablet resets on its own if it is still here at 402 s
    piano-psci-halt: PE_halt_restart(1) at 282891 ms: PSCI SYSTEM_RESET (0x84000009) through smc, the restart reason as it is

So the restart is not stopping at the swapfile wait 0089 named: it walks the Wi-Fi teardown, reaches `PE_halt_restart`, and asks
PSCI for SYSTEM_RESET. The print at `282891 ms` is the last thing the boot ever wrote.

One caution about this instrument, because it will otherwise be read backwards: `-FromMacos` asks the running macOS for the reset
over the console door before booting the dump image, and each XNU boot starts the ring again, so what decodes is **the boot that was
running** (including its own console-door reset), not the tail of an earlier stalled restart. A stall can only be witnessed from the
RAM UEFI before any XNU boots, which for a `restart reason normal` transition never happens - the board boots macOS again on its own.

## 3. What is still open, and the measurement that settles it

The FAIL-4 grade is a clock comparison: the tool treats a return at or past 100 s as the failover's doing. The two returns (151 s and
138 s) sit 38 s and 13 s after their `started + 120 s` deadlines, so a clock alone cannot tell whether PSCI landed slowly or 0079
ended the boot. The next arm is one argument, no code: `piano-restart-failover=600` (k27 0079, `SECONDS`, 0 off). A return near 140 s
with the deadline at 600 s is a self-healed restart and the grade needs the armed deadline instead of a fixed floor; a boot that waits
600 s is the failover saving the round, and then the halt path is the defect. If it waits, the same rebuild should carry
`piano-halt-trace=1` (k27 0068), whose phase and blocker lines are exactly what `tooling/native/halt-trace-verdict.py` grades - this
unit has never had that argument, which is why every halt so far has been read from what came before it.

## 4. The live console cannot see a restart

Neither restart produced a single byte on the CDC-ACM console in its own window: the USB gadget goes down with the restart, which is
also why 0079's hold exists. The supported holder is `tooling/native/capture-com.ps1 -Resident -Monitor COM5 -Supervised`; note the
port argument must carry a value, because a bare `-Monitor` binds to `-MonitorPort` and the capture dies at start. The restart tail is
therefore a pstore question, not a serial question, on this unit.
