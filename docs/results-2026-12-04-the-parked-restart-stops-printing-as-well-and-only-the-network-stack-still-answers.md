# 2026-12-04 06:23-06:25 - the parked restart stops printing as well, and only the network stack still answers

Board: the same boot that the 05:4x entry measured (installed set `ul96-restartword.img'', written 03:52:44; no `piano-restart-failover'' on its boot line, so no deadline was ever armed for this restart). Nobody touched the tablet between the two measurements.

| what | 05:4x | 06:23-06:25 |
| --- | --- | --- |
| COM5 (console, PianoDwc3 port 0) | 622,185 B in 12 s; `PianoThermal [4346s]'', `PianoPower [4350s]'', `PianoA830'' every 5 s, `PianoTouch: frames at 4587 s'' | 0 B in 22 s, no reply to a newline |
| COM7 (PianoDwc3 port 2, HID/command) | host-to-device alive: `R''->ok 1, `P 0 1 0''->ok 2, `?''->`status keyboard 1 pointer 1 commands 2 errors 7'' | `status'' and `uptime'' both unanswered |
| Wi-Fi 192.168.31.98 | answered | `arp -a'' still `02-50-49-41-4e-01'' (the PIAN address this project writes), ping 8 ms, ports 22, 2222, 5000, 5900 all closed |
| fastboot / adb | empty | empty |
| panel | flickering in a loop | the owner reports the flicker stopped |

What this decides:

1. The parked restart is deeper, not recovering: the kernel's own periodic prints (5 s and 10 s cycles) have stopped within the 41 minutes between the two windows, while IP keeps answering. A boot whose timers have stopped and whose command channel is silent has no software path left from the host; the power key is the only door, which is what k27 0080 is for.
2. The flicker was a symptom of this state and not of a separate display bug: it stopped when the timers did. Any future flicker observation has to record whether the console is still printing, or the two get conflated.
3. `piano-restart-failover'' has never run on this tablet: ul96 (installed) does not carry 0079 and `out/persistent/ul97-failover.img'' (`8a398af6...'') has never been written. Every statement about what the deadline does is therefore about a build under test, not about observed behaviour, until the resumed chain writes ul97 and runs its four restart rounds.

Host side: `logs\ul97failover-resume.log'' 06:24:30 carries the restarted chain (PID 39940), which waits for the board to answer as fastboot, macOS or adb and then runs the whole acceptance pass without further hands.