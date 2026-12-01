# 2026-12-01 - the lock window slept the panel thirty seconds after every wake

## What was being chased

The panel went dark on its own while the system stayed up: `pmset -g log` posted `Notification Display is turned off`, the
serial console showed `request_power_change fId 17 second_external 0 powerstate 0 fdisplaytype 1` and
`NativeGopDisplay: display off`, and `PianoBacklight: display off ignored (piano-backlight-stay-lit=1)` kept the backlight lamp
lit over the dark panel. A frame taken while it looked like that came back `source=boot` at about 90 kB instead of
`source=flip` at about 9 MB. Two kernel rounds went into it before the request itself was read: ul47-backlight held the
backlight only (`docs/results-2026-12-01-the-backlight-hold-left-a-lit-lamp-over-a-dark-panel.md`), and ul48-gophold, which
refused the power change inside `NativeGopDisplay::do_power_state_change_gated()` without ever completing it, did not boot at
all - WindowServer waits for the completion of the power change it asked for, so userland readiness never arrived and the image
reset itself (slot `success=yes`, `retry=5` untouched, so ABL never saw a failure). Both were treating a request that should not
have been made.

## Who makes the request

`log show --last 30m --info` does work on this build (`--start`/`--end` returns nothing, which is why the earlier rounds gave up
on the unified log). With `--info` the sequence around a wake is unambiguous:

```
14:42:37 powerd       Display is asleep on activity tickle. Lets turn it on
14:42:37 kernel       request_power_change fId 17 ... powerstate 1 ...   -> PianoBacklight: display power: system 1, WindowServer 1: on
14:43:07 loginwindow  PMDisplaySleepIsBlocked | intValue ...
14:43:07 loginwindow  -[LWScreenLock handleUnlockResult:] ...
14:43:07 loginwindow  SleepDisplay | enter
14:43:07 WindowServer (SkyLight) [ Display:Power ] Broadcast: Will Sleep
14:43:07 powerd       Received WindowServer call back { ... NotificationStateKey = 0 }   (powerd is told, after the fact)
```

The actor is **loginwindow**, on its own: its `LWScreenLock` user-activity semaphore goes inactive and it calls `SleepDisplay`.
powerd only reacts afterwards, so no powerd timer is involved and `pmset` cannot be made to stop it:

- `AC Power: displaysleep 10` was set and read back (`/Library/Preferences/com.apple.PowerManagement.plist` shows
  `AC Power.Display Sleep Timer = 10`) and the panel slept 30 s after the wake all the same;
- the screensaver is off in every domain that is read - `/Library/Preferences/com.apple.screensaver` (the file
  `piano-login-idle` writes), the owner's own plist and its ByHost plist - all `idleTime = 0`;
- powerd's own view of the window (`systemLoad`) is `hidActive:0 displayOff:1 assertionActivityValid:0 now:0x4f2
  assertion_ts:0x4d3`, i.e. the decision is 31 ticks after the assertion, not after a timer it owns.

What does stop it is a held `PreventUserIdleDisplaySleep` assertion, because `LWScreenLock` only makes the request once its
user-activity semaphore has gone inactive. A `caffeinate -d` inside the GUI session held it 3 min 19 s over an idle window on
this boot, and the panel slept 24 s after that assertion timed out.

This corrects two older notes. `piano-login-idle`'s unit text (2026-11-29) records the request as stopping for neither
`pmset displaysleep 0` nor a held assertion; on 2026-12-01 the assertion does stop it, and the difference is which path was
firing: before that unit existed the sleep came from the screensaver's own default idle time, and once the system-wide
`idleTime` is 0 the remaining path is `LWScreenLock`, which obeys the assertion. `docs/userland.md` U10 is updated to match.

## Fix

Unit `piano-display-hold`: one `/usr/bin/caffeinate -d` per Aqua session (`LimitLoadToSessionType Aqua`, `RunAtLoad`,
`KeepAlive`), so the hold exists exactly while there is a GUI session - not at the login window, not over SSH alone, and it
stops when the session does. No boot arg, no kernel change, no Data pref written: the failure would be a dark-but-booted
machine only in the sense that the panel would be as dark as it is today.

Verified on the running ul47-backlight install before anything was rebuilt (the plist hand-copied to
`/Library/LaunchAgents/` and `launchctl bootstrap gui/501`):

| window | hold | idle with no user input | result |
| --- | --- | --- | --- |
| 14:42:37 wake | none | 30 s | `Display is turned off` at 14:43:07, `powerstate 0` on the console |
| 14:46:56 wake | `gui/501` `caffeinate -d` | 4 min 32 s and counting | no `Display is turned off`, no `powerstate 0` in the console since the wake, `gop-shot` at 14:51:28 `source=flip format=&BGA layout=8-bit`, 9,234,646 B |

`pmset -g assertions` attributes it: `pid 10335(caffeinate): ... PreventUserIdleDisplaySleep ... Details: caffeinate asserting
forever`. `tooling/native/daily-checks.ps1`, which fails a `source=boot` shot taken 45 s into an idle window, now passes that
gate on this install for the first time.

## Left out of this, and why

- `piano-backlight-stay-lit=1` stays as it is. With the hold in place the panel is not asked to go down, so it is inert on the
  daily path; it is still the thing that turns "display off" into "lit lamp, dark panel", so any future kernel work on
  `do_power_state_change_gated` must complete the power change it is asked for - refusing without acking is what made ul48
  unbootable.
- The `a859b086` GOP-layer hold (`gopcompose::stayLitHeld`, `fStayLitHeld_`) is reverted by the change that ships this unit.
  It is not part of the daily answer, and `piano-backlight=3` - which every macOS entry on this device passes - arms it: with
  it in, `do_power_state_change_gated()` keeps `on` true, so the transition WindowServer asked for is never reported back, which
  is the working explanation for ul48-gophold not booting. An acceptance set built from `main` after this commit is free of it
  again; a kernel-side hold, if it is ever wanted, has to complete the power change it is asked for and refuse only the teardown.
- `routined` sends `SACShieldWindowShowing` to loginwindow every 10 s from a different short-lived pid each time (8952, 9004,
  9073, ... over 14:43:11-14:45:25). It did not cause this sleep - the hold stops the sleep with it still running - but a
  process re-execing on a 10 s cycle is worth its own look.
- The 10:02-10:28 unexplained loss of the machine is untouched by this, and the display sleep above is not its cause: that
  window lost the LAN and all three COM ports, not just the panel.
