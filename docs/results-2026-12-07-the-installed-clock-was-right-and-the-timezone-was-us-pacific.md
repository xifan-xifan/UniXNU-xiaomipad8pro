# 2026-12-07 - the installed clock was right to the second and the timezone was US/Pacific

The plate and the clock row both ask "what time is it", so the time was read before anything else. At 13:03:40 on the PC
(`+08:00`) the tablet said `Sun Dec 6 21:03:41 PST 2026`, and its UTC was `Mon Dec 7 05:03:41 UTC` - the same second as the
PC and the desk Mac (`13:03:42 +0800`). So the kernel clock and PianoRtc are fine; what was wrong was
`/etc/localtime -> /var/db/timezone/zoneinfo/US/Pacific`, inherited from the seed image. An eight-hour display error is
enough to make a calendar row, a weather timeline and a TLS-validity check all look broken at once, so it gets its own
record.

## What was changed on the installed unit

```
systemsetup -settimezone Asia/Shanghai     # Set TimeZone: Asia/Shanghai
launchctl setenv TZ Asia/Shanghai
date                                        -> Mon Dec  7 13:04:06 CST 2026
readlink /etc/localtime                     -> /var/db/timezone/zoneinfo/Asia/Shanghai
```

`/var/db/timezone/zoneinfo/Asia/Shanghai` and `/usr/share/zoneinfo/Asia/Shanghai` both exist on the volume, and
`/usr/sbin/systemsetup` is present. `systemsetup` also printed one unrelated line - a `### Error:-99 ...
InternetServices.m` log about its own network check - and set the zone anyway, which is the behaviour worth knowing for
the next round. `timed` (pid 134) was already running.

## What is still open

The change lives on the installed root volume. A set built from the current Data seed still boots at US/Pacific, because
nothing in the install path sets a zone: `tooling/k273/make-root-image.sh` only assembles the root and the Data seed, and
the only first-boot userland job in the repository (`tooling/userland/login-items/piano-first-login.sh`) is scoped to
ServiceManagement login items, so bolting a locale onto it would be the wrong home. The right place is the post-boot
phase of `tooling/native/selector-install-round.ps1`, which already owns "first boot off the new pair".

Two rows have to be re-read with the corrected zone before they are believed: the widget plate (`chronod` timeline reloads
are zone-sensitive) and anything graded by a timestamp in a log the tablet wrote before this change - the widget-host
shots at 12:58 and the chronod lines at "21:00:05" were both taken while the unit was eight hours ahead of its own owner.