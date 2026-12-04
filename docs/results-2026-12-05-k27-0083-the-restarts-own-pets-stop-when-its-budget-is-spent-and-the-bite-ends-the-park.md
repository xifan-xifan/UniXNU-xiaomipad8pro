# k27 0083: the restart stops petting the watchdog once its own budget is spent

Built and host-tested on 2026-12-05, not yet on the tablet (the set on the unit is ul110-audioguard, kernel-k273-0082-s0001).

## What 0082 permits that the parks of 2026-12-04 needed

0082 gives the watchdog to the restarting CPU and lets it pet for as long as the halt stages keep advancing. The two parks measured
that evening (docs/results-2026-12-04-midnight-a-restart-asked-for-on-ul110-parks-the-board-twice-and-no-watchdog-bites.md) are not
restarts that stopped advancing in 0082's sense:

| park | asked | console | ssh | ended |
|---|---|---|---|---|
| 23:30:16 | `machdep.piano_restart_started` set at uptime 877340 ms | only PianoA830 / PianoTouch / PianoDwc3, 400 lines in 4 min, no `piano-halt:` | TCP open, no banner, then silent | by itself at 23:41:19 |
| 23:46:40 | console `reset fastboot`, mark line printed | same shape | same | macOS again at 23:50:26, not ABL |

`proc_shutdown`'s SIGTERM and SIGKILL rounds and `bufferclean`'s retry pet from inside the loop precisely because they may outlast a
bite, and none of those rounds is bounded (0082's own text calls unbounded petting intended behaviour). A restart waiting on a process
that will not die therefore feeds its own backstop forever, with nothing printed - which is what an unattended plan cannot tolerate,
since every acceptance leg reboots the unit.

## The change

`piano-restart-failover=<s>` is already the caller's promise about how long a restart may take, and
`piano_restart_failover_arm` already computes the instant (`piano_restart_failover_at`). 0083 enforces that same instant with the
thing a restart cannot deschedule: `piano_watchdog_ping_stage()` asks `piano_restart_budget_spent()` before it pets, and past the
deadline it refuses. The refusal prints once and names the restart, the overrun in ms, the budget in s and the last stage completed:

```
piano-restart-budget: the <who> restart begun at <ms> ms is <overrun> ms past its <s> s budget; last stage completed: <stage>
piano-restart-budget: the watchdog is not petted any more, so its 32 s bite ends this restart
```

`piano-restart-wdt-budget=0` keeps 0082's unbounded petting for a diagnostic round that wants no backstop; `piano-restart-wdt=0`
keeps 0080's arrangement, unchanged. The bite, not a second reset path, is the end: 0078 keeps a restart asked for with a normal
reason, so the boot lands in the installed system rather than ABL fastboot.

## Built

`kernel-k273-0083-s0001-native.macho` `05ddcf72654683361ee0c952ba4693bdfe953fa422fa0103a0692318a07e8312`, 27672512 bytes, built on
the Mac (`~/Codex/upstream-tip`, `K27_TREE_TOP=0082 bash tooling/k273/prepare-k27-tree.sh 0066`), and it carries both
`piano-restart-budget:` lines (`strings` count 2). Patch: `patches/k27/0083-k27-piano-restart-budget-a-restart-that-outlives-its-own-budget-stops-petting-the-watchdog.patch`,
verified to apply to the 0082 tree's source (`git apply --check` against the pre-edit file).

## To be run

The unit has to be asked to restart with the budget armed (the installed line carries `piano-restart-failover=120`), and the
witness is a console that prints the two lines above and goes silent for 32 s, then boots the installed system. Until that is on a
panel, 0083 is measured and built, not verified.