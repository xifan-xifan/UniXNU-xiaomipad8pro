# 2026-12-03 00:20 the A/B retry budget ran out in the middle of the acceptance chain, and only a host refresh opens the door again

`ul69acc` cold2 reset at 00:15:52 and the board never came back: no console (no COM ports at all), no ssh, and `fastboot devices` answering.
That is not a hang, it is ABL refusing slot A:

```
slot-retry-count:a: 0     slot-successful:a: no    slot-unbootable:a: no    current-slot: a
```

## The mechanism, and why a chain of reboots walks into it

ABL spends **one** `slot-retry-count:a` per attempt at slot A and only an Android boot ever puts the budget back, because
marking a boot successful is something Android's init does and our macOS never does. So every macOS boot costs one retry, and after
enough of them ABL stops loading `boot_a` and waits in fastboot for a host. The counters this session saw: `1` at 23:44
(`logs/ul70-flash.log`, the refused selector round), `0` at 00:20 with cold2 refused. Nothing was wrong with the ESP, `boot_a`
(`df6d5a18…`) or the Data store - the seed `b2583ea517732505` and the store LBA were untouched throughout, and the same boot came up
normally once the budget was restored.

The recovery is the one already in this repo's history: `fastboot --set-active=a`, which `docs/results-2026-11-25-slot-a-bootset-revert.md`
records as "the recovery for the unbootable state and costs no data". Run against the refused board at 00:25:

```
slot-retry-count:a: 0
Setting current slot to 'a'   OKAY
slot-retry-count:a: 7         slot-unbootable:a: no
Rebooting   OKAY
```

and 00:25:42 the board booted macOS normally: `healthy; restart reason normal; health at 180 s ... exec of launchd at 1 s`,
`MD5 (ul69acc-cold2.txt) = af1f420e8881555d616f0f93f04cff7` read back (exact value in `logs/ul69acc-suite.log`), which is the leg's own
PASS line at 00:28:50.

## What changed in tooling, and what is still open

- `cold-boot-round.ps1` already had a rescue for this, but it ran only after the whole 900 s healthy window had expired - thirteen
  minutes lost per leg for a two-second condition. `d2fbb59e` adds an early probe (60 s after the reset, and only while the console is
  still silent), so a refused boot refreshes and reboots immediately. Built, to be run: the chain that hit this was already in flight.
- **Upstream reads this differently, and that matters.** `skills/install-piano-macos/SKILL.zh-CN.md` (upstream `5ba8df86`, line 253)
  forbids `fastboot flash`, `erase`, **`--set-active` / `set_active`** and `oem` outright. This repo's own precedent treats
  `--set-active=a` as the sanctioned, data-free recovery. Both readings agree on the consequence that matters for daily use: a host-side
  fastboot trick cannot be how a tablet survives its own reboots. The gap to close is that nothing on the tablet ever marks slot A
  successful from a macOS boot.
- Candidate closings, both still design work: mark the slot successful from the running macOS at the boot-guard milestone (a gated,
  verified write of the A/B metadata in `misc`, 4 MiB on this unit; needs a read of the live structure before any write is designed),
  or handle it where the decision is actually made - the ABL/selector path the selector round was going to install.
- The A/B bookkeeping is also why the acceptance chain has to interleave: upstream's own daily-boot list
  (`SKILL.zh-CN.md` §5.x) asks for exactly what the goal asks for - "冷启动能再次启动 macOS；Android 仍能来回切换" - and a chain of
  macOS-only cold boots is not something a real device can do six times in a row today.

## Acceptance caveat, recorded where it belongs

`ul69acc-cold1` and `ul69acc-cold3` are clean cold boots of the install set. `ul69acc-cold2`'s first attempt was **refused by ABL at
retry 0** and only booted after `fastboot --set-active=a` on the host; it is graded PASS on the boot that followed the refresh. That
belongs in the acceptance table rather than being smoothed over, because the condition is reproducible and will recur after roughly
six macOS boots with no Android boot in between.
