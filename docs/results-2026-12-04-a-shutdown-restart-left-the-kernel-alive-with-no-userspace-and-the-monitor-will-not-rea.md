# 2026-12-04 21:1x `shutdown -r +1` on the installed set left the kernel alive and the userspace gone, and the monitor will neither reset nor panic

The acceptance pass `ul102acc` started its first cold leg (mode `shutdown`, i.e. `shutdown -r +1`) at 21:13:39 and wrote its marker
before asking for the restart. The console kept its normal heartbeat until 21:18:54 and then went quiet for ten minutes. What the
port says when asked, with `piano-console.ps1 -Port COM5` while the board is in that state:

    reset
    PianoDwc3: port 0 opened (DTR/RTS 3)
    machdep.piano_restart_started: SDAM restart reason 0x00 -> 0x00 (APID 586)
    piano-restart-word: the restart ...          (the word did not move: 0x00 -> 0x00)

    status                     -> PianoTouch raw, PianoPower buck, PianoA830 R3b all still being produced, uptime 3844 s .. 4043 s
    panic                      -> the line echoes; no panic, no backtrace, uptime keeps counting
    ping 192.168.31.98         -> answers in 7-9 ms; tcp/22 and tcp/2222 closed; `fastboot devices` empty

So the machine is not hung in the usual sense: the kernel is running, its threads print, its network stack answers, and its own
monitor answers on COM5. What is gone is the userspace (sshd with it), and what is stuck is the restart that was asked for - the
failover armed by `piano-restart-failover=120` (in this set's boot arguments, `out/persistent/ul102-rootuuid.json`) never bit, and
the monitor's own `reset` reports that the restart reason did not move, which is the same PMIC restart word 0078 and 0081 are about.

## What is ruled out, and by what

- Not a dead console: `status` and `uptime` answer on COM5 while the board is parked, so a diagnostic that needs the monitor can run
  in this state. The earlier "COM5 0 bytes" observations were the *mirror* of the periodic log stopping, not the port dying.
- Not thermal, not the GPU, not the pool: the last full heartbeat lines before the silence and the ones after are the same normal
  duty (`buck-*`, `R3a/R3b`, `PianoTouch raw`), and `machdep.piano_gpu_state` still reads `lvl=2 mhz=222 why=demand` afterwards.
- Not a lost slot: nothing appears on `fastboot devices`, so the board did not park in ABL fastboot (0078's failure mode) either.

## The door that is missing, and the one the machine already has a driver for

`PianoPower`'s own report, in the middle of the parked boot's `spmi` answer:

    [3900s] wdog: WD_CFG 0000 timeouts 0000 (bite does not disable charging), MISC 00 00 02 00 00 00 00 05 rt 0;
            CHGR state 5 (terminated) ...; pets 0 (0 failed, not petting), clears 0 (0 failed)

The PMIC watchdog is read, reported, and never armed (`WD_CFG 0000`, `pets 0 ... not petting`). A PMIC watchdog bite is the one reset
that does not depend on the firmware honouring a PSCI SYSTEM_RESET and does not depend on userspace, which is exactly what this state
needs: arm it on the way into a restart, stop petting, and a restart that does not finish turns into a PMIC-level reset by itself.
Until that exists, this state has no software door - which is why `reset` and `panic` on COM5 both echo and do nothing, and why the
owner's hand on the power key is the only way back.

## What this costs, and what to run after recovery

The `ul102acc` pass cannot grade cold1 from here: `cold-boot-round.ps1` is waiting on a macOS shell that is not coming back, and its
own record of that is the honest verdict for the leg. After the board is back, re-run
`tooling/native/overnight-suite.ps1 -Prefix <tag> -Note <set-name>`; nothing before this pass needs redoing, and the installed set is
untouched (`out/persistent/installed.json` still names `ul102-rootuuid.img` `fbd8683f...`).
