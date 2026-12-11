# 2026-12-12 - the opt-0 line is not a park: the console's USB function dies before PSCI SYSTEM_RESET

Owner-visible effect: an unattended cold-boot round could report a clean restart as a parked board, end its own leg on that
verdict, and write a fault into the acceptance record that never happened. Three cold boots on 2026-12-11 (m1211c1 13:06,
m1211c2 13:12, m1211c3 13:33) were affected; m1211c2 lost its read-back this way.

What the captures say, for every one of those three (logs/usb-console/m1211c1-com.log, m1211c2, m1211c3):

    reboot: pid 1 launchd opt 0 error 0
    ### 13:12:17.734 CLOSED COM5
    ### 13:12:17.806 open failed COM5 : port COM5 does not exist
    ### 13:12:41.328 OPEN COM5
    PianoDwc3: piano kernel console on USB (piano-usb=2); the retained boot log follows. Type 'help'.
    reset-reason: previous boot invalid (unknown reset cause)

`PE_halt_restart` appears in none of them. PianoDwc3 joins the power tree and stops its console function as part of the halt,
so the platform handler's line is written to a port that is already gone: on this console a successful restart can never show
the line that `Grade-Restart` required for `RESET`, while the opt-0 fallback line that launchd prints for every orderly restart
was being read as proof the board would sit there forever.

The genuine park looks different, and the difference is the port. ul113acc-cold1 (2026-12-05 02:15) printed its opt-0 line,
kept COM5 open until morning and filled 14k lines with kernel statistics behind it: no `CLOSED`, no `open failed`, no boot
banner. A parked board is a board whose console is still talking.

The change, in tooling/native/restart-evidence.ps1: the capture's own markers are read positionally after the restart was
asked for (the tail also carries the previous boot's banner and the previous reset's port loss), which adds two states -
`RESETTING` for the port loss alone, `RESTARTED` once the next boot's banner is there - and they outrank the opt-0 park
without outranking `RESET`, `BITTEN` or `CONSOLE-RESET`. cold-boot-round.ps1 now measures the capture file in bytes for the
park wait: its previous line count came from a window capped at 3000 lines, and the boot after a reset replays the retained
log into that window, so a restarting board and a parked one both looked frozen.

Graded against the captures as they stand: m1211c1, m1211c2 and m1211c3 all read `RESTARTED` (m1211c2 with its 7232 ms
teardown), and the window taken from ul113's park night still reads `PARK`. tooling/native/tests/test-restart-evidence.ps1
pins both directions, including that an earlier boot in the same tail cannot vouch for this restart.

What this retires: the PARK rate recorded for 2026-12-11 (1 in 3, and 1 in 2 the day before) was an artefact of this grader,
not a kernel fault, so the launchd opt-0 root cause that was next on the list is not a restart fault at all. It does not
retire the restart budget: the failover is still what ends a restart that genuinely does not finish, and `BITTEN` still
grades that as the safety net rather than the restart that was asked for.
