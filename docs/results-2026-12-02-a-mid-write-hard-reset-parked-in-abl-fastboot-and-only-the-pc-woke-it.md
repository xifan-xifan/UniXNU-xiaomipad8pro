# 2026-12-02 - a mid-write hard reset parked the board in ABL fastboot, and nothing about the A/B attributes said why

Round `ul48i-hard1` (`tooling/native/hard-reset-round.ps1 -Dirty`) on the installed set, from 03:18:46 to 03:43:15. This is
the first time the leg really ran: the earlier rounds either had no shell to begin with or, once `hard-reset-round.ps1` was
pointed at the same `UserKnownHostsFile` the rest of the chain uses (1de43038), stopped refusing the board it was asked to
test. The leg's own words:

    03:18:47 | pre: fd4b7a57de6aea779b089c58e23cd731
    03:18:47 | writer: started
    03:19:07 | writer lines before reset: 1940
    03:19:07 | reset: COM5
    03:19:36 | gone after 5 s -> reset seen
    03:43:12 | macOS back 1416 s after the reset
    03:43:14 | restart reason: 0
    03:43:14 | markers: ul47i-cold1.txt 16b69e44...; ul47i-cold2.txt f6385f07...; ul47i-cold3.txt 775ea272...
    03:43:15 | writer after reset: 2057

## What the board did for those 23 minutes

It sat in ABL fastboot. `fastboot devices` answered `7ccdd855 fastboot` the whole time, and the attributes looked healthy:

    slot-successful:a   yes
    slot-unbootable:a   no
    slot-retry-count:a  6

The installed set carries no `piano-reset-to` (artifacts/ARTIFACTS.md, the `macos` entry line), and the console `reset` is
documented as "restart through PSCI (with piano-reset-to, back to ABL fastboot)" (package/PianoDwc3/PianoDwc3.cpp:791), so the
same command at 02:12 produced a normal cold boot with `piano-boot-guard: healthy after 180 s`. The difference this time is
what was in flight: 1,940 lines of an unsynced writer on Data. ABL came up, did not get macOS to stick, and offered fastboot -
while reporting nothing that a `getvar` can see. This is the same shape as the 2026-12-01 note on ul50, where two `fastboot
reboot`s came back to ABL fastboot after about 50 s with the slot attributes healthy, so it is not specific to this ESP.

## What brought it back, and what survived

`fastboot --set-active=a` and `fastboot reboot` from the PC at 03:42:11, after which macOS was up, reachable and answering ssh
in 67 s - far faster than the same board's 5-6 minute wifi path after a cold boot, which is worth remembering for how the
rounds wait. The boot guard printed `armed; restart reason bootloader; health at 180 s (now 59 s): exec of launchd at 1 s`.
The three cold-boot markers were byte-identical, and the dirty writer's file was readable at 2,057 lines against the 1,940 it
held when the reset landed.

## What this does and does not prove

It proves the Data store came back: nothing was lost, nothing had to be re-seeded, and the machine that came up is the same
installation. It does not prove unattended recovery. The `macOS back 1416 s after the reset` line is true but incomplete on its
own, because the thing that broke the 23-minute stall was a command from the PC; left alone, this board stays in ABL fastboot
indefinitely with a slot that fastboot calls successful. So the acceptance item "write in progress, hard reset, recover" is
measured and honest only with that clause attached, and the unattended rule (nobody presses anything, nobody reflashes) is not
yet satisfied for this path.

Two things to test next, both cheap: whether ABL's own boot-reason flag can be read from macOS after such a boot (the guard
already prints `restart reason bootloader`, so the question is whether ABL distinguishes "user asked for fastboot" from "the
boot I tried failed"), and whether marking the slot successful sooner - or issuing the boot-once selection that the ESP menu
uses - makes ABL retry macOS instead of offering fastboot.
