# 2026-12-01 - the ul47h suite passed every leg that does not need a finger

## What was being chased

The daily set had just gained the session hold that keeps the panel lit (`83d02f8c`,
`docs/results-2026-12-01-the-lock-window-slept-the-panel-thirty-seconds-after-every-wake.md`), and the acceptance list still
owed its unattended legs on a written ESP: three cold boots, two Android-macOS-Android switches with a marker on each side, a
hard reset in the middle of a write, and the A/B slot re-arm that follows it. `tooling/native/overnight-suite.ps1` runs all of
that with no key press, so the round was started at 14:58:58 against the ESP that was already installed - `ul47-backlight.img`
(`42f09c8423620107656b9d96f9c75fd2659a1568e0ce1f4dac8666d8703464d3`, record `out/persistent/ul47-backlight.json`).

## What the suite saw

`logs/ul47h-suite.log` runs 14:58:58 to 15:33:38 and ends `suite done, failures=0`:

| leg | result |
| --- | --- |
| cold1, cold2, cold3 (shutdown, console, ABL each time) | pass; cold1 wrote the `ul47h-cold1` marker, md5 `6c4b82f9` |
| sw1 and sw2, Android -> macOS -> Android | pass; `logs/switch-rounds/1201-151752-to-macos-ul47h-sw2-macos.md`, target check exit code 0 |
| hard reset during a write | pass, `logs/ul47h-hard1-hard.log` |
| slot re-arm after that reset | pass; `writing bit 54 of boot_a in both GPT copies (slot-success-crc)`, back in macOS at 15:33 with `kern.boottime` 1796110359 |

HyperOS came back on every Android leg with `ro.build.display.id` still `OS3.0.309.0.WPYCNXM`, so the install set did not touch
the Android side. `tooling/native/daily-checks.ps1 -Tag ul47h` after the suite is in `logs/ul47h-live-daily.log`, with the idle
panel assertion (`source=flip`) green, which is the same gate that first passed at 14:56 in `logs/ul47r-daily.log`.

The panel assertion that the suite relies on is the session hold, and on this round it was still the hand-installed copy
(`/Library/LaunchAgents/com.unixnu.piano-display-hold.plist` on Data, `launchctl bootstrap gui/501`). The staged copy
(`configs/userland.toml`, 37 units, `tooling/userland/test-stage.py` green host-side) had not been through a restage yet, so
what passed here is the behaviour, not the installer that will carry it.

## Still owed after this suite

- the touch Y axis, finger wake, speaker level by ear and the ABL menu all need a finger, and the owner was away;
- the installed set is not git-reproducible: `ul47-backlight.img` was built on `mac-lan:~/Codex/upstream-tip` at `2b2f6753`
  with the PianoBacklight change applied in the tree rather than committed, so nothing on `origin/main` names this kernel.
