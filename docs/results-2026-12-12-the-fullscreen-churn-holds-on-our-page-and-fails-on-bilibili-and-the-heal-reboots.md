# 2026-12-12 - the fullscreen churn survives on our own page and does not survive bilibili, and the heal daemon is what brings the unit back

Board `7ccdd855`, `ul247-nobase.img`, boots `1797062302` (15:58:22) and `1797065052` (16:44:12).

## 1 Our own page: the sound stayed, and the choppiness is finally measured

`tooling/native/fullscreen-leg.ps1 -Tag ul247fs1 -Toggles 8 -PeriodMs 4000` on the local repro page:

    sound: PASS (1 start and 1 stop, in that order)     # the stop is the harness's own teardown
    animation: enter 708 ms 85/85 frames
    animation buckets: 1 profiles, 1 with a stall, 1 blanked the panel
    audio feed: FAIL (the driver fed 0 periods with sound across the churn (0 periods, guard run)

So the complaint "after a few toggles the sound is gone" did not reproduce on this set through this path: eight toggles, one start,
one stop, in order. The feed probe's own caveat applies - it watches the mix graph and a passthrough stream is silent to it - so its
FAIL is an instrument limit rather than a second finding, and it is recorded as such.

What did reproduce is the choppiness. The window animation asks for 85 frames in 708 ms and the panel receives 85 of 85, so nothing
is dropped across the transition; inside it, though, the 100 ms buckets run `18 16 11 12 12 12 12 12 12 12 12 11 12 13 11 5 19 12 13 11`
against a median of 12: a bucket of 5 and a tenth of a second with nothing on the panel at all. That is what "the animation is choppy"
is on this machine, and the leg now fails the round on it rather than reporting 85/85 as a pass.

## 2 Bilibili still takes WindowServer down, and the heal rebooted the unit without anyone being asked

`-Tag ul247bili -PageUrl https://www.bilibili.com/video/BV1GJ411x7h7/` never reached a beat: the harness host printed
`[no output yet]` for its whole window and the leg finished INCONCLUSIVE. The reason is in the unit's own log, not in the leg:

    2026-12-12 16:39:20 heal: console=root want=piano miss=6 up=2458s heals=0 - rebooting, auto-login runs at boot
    2026-12-12 16:39:20 Df shutdown[18787:d46e] reboot by root:
    2026-12-12 16:39:20 Df launchd[1] System shutdown initiated by: shutdown[18787]<-bash[270]

`bash[270]` is `/usr/local/libexec/piano-session-heal`, whose condition is "the console belongs to the auto-login user and Finder is
running". At `up=2458s` the console had become `root` with no Finder, which is the shape a dead WindowServer leaves behind, and the
heal's budget rules (60 s unhealthy, past a 240 s boot grace, at most 3 per boot, 300 s apart) let it reboot. So the chain is
loading a real page in a WKWebView → WindowServer gone → session parked → automatic reboot about 41 minutes into the boot. No hand
was asked for, which is the point of the daemon, and it is the same crash family as
`docs/results-2026-12-12-the-windowserver-crashes-all-land-on-the-metal-encode-thread.md`.

## 3 The gap this exposed in the unattended promise, and the tool that closes it

After that heal reboot the unit arrived in ABL and stayed there: `slot-retry-count:a: 0`. Every native macOS boot spends one of the
seven, and a day of rounds spends them, so the reboot that was supposed to be self-healing parked the tablet until
`fastboot --set-active=a` put the budget back to 7 and a second reboot was issued. A heal reboot is therefore only unattended while
the budget lasts.

`tooling/native/door-loop.ps1` is the host-side half that was not running: it watches the wire, reboots whatever arrives, and can
write a queued boot set or roll back a write that never printed. Running it is what makes "rebooted by the heal into ABL" a blip
instead of a stop. It also reboots whatever it sees for its whole `-Minutes` window, so it is a deliberate choice while somebody is
watching the panel; it was not started this round.

Both boots after that came back clean: boot `1797065052` at 16:44:12, `piano-session-heal status` reporting
`console=piano want=piano finder=1246 up=214s state=1797065052:0:0`.
