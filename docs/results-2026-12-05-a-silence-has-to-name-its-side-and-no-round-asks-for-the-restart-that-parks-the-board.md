# A churn that loses the sound now has to name its side, and no round asks for the restart that parks the board (2026-12-05, host-tested, built to be run)

The owner's report of 2026-12-05, second time: bilibili plays with sound, a few fullscreen in-and-out toggles later the
picture keeps moving and the sound is gone, and the animation itself is choppy on every transition. The same report keeps
the white control bar invisible until the pointer is on it. The instruments for both were already in the tree by the end of
12-04 (`sound:` and `audio feed:` from the churn leg, the alpha ramp and the streamed-clip arms for the bar); what was
missing was the half that separates the two candidate causes for the silence, so this change adds that and nothing else.

## What a silence now has to say

`tooling/native/fullscreen-leg.ps1` keeps the same trigger - our own stream playing while real fullscreen windows come and
go - and on the stop it records two new things before the round breaks:

* `driver reason at the silence:` - the driver's own words, taken out of oslog with
  `eventMessage CONTAINS "live: speaker"`. AudioLive prints why it took the speaker down and whether it latched the path off
  for the rest of the boot: three late stops of a path, or one amplifier fault on the fade to silence, and the path is
  `OFF for this boot` (package/PianoAudio/AudioLive.c:1466-1471, `AUDIO_LIVE_LATE_STOPS` in AudioLive.h:58). Nothing else in
  the tree can see that difference: the ledger records a stop, and the same stop looks identical whether the path came back
  down on its own or stopped answering for the boot.
* `a fresh stream after the silence:` - a brand-new `afplay` of the short sample, graded by whether it earns a start record in
  the ledger within 12 s. A stream that starts means this side is answering and the silence belongs to whoever let go of the
  old stream; no start record means the path will not start a new stream either.

Those two fold into one line, `silence cause: `, which `daily-checks.ps1` forwards as `fullscreen leg silence cause: ` and
`acceptance-summary.ps1` shows as the row `a silence names the side that went quiet`: `none (...)` when the churn never lost
the sound, PASS for a churn with no silence, FAIL with the named side when there was one, `missing` when the leg predates the
rule or neither read answered.

## The restart that leaves a board alive without userspace is gone from every round

`shutdown -r now` sent over ssh took the userspace down at 04:14 and the kernel never saw a restart: 31,615 captured console
lines hold no `Userspace teardown`, no `reboot: pid 1`, no `armed for the`, no `reboot_kernel`, while the kernel clock kept
counting (`docs/results-2026-12-05-a-restart-asked-for-from-macos-left-no-trace-in-the-kernel-and-the-monitor-that-could-restart-it-is-deaf.md`
- same file as the 0084 note). Every later leg then reads `board unreachable`, and the only way out is 15-20 s on the power
button, which is the one action with no software door.

`tooling/native/restart-door.ps1` is now the only way the switching rounds ask for a restart: `sync; launchctl submit -l
com.unixnu.restart.<round> -- /sbin/shutdown -r +1 round-<round>`, so launchd runs a timed shutdown as its own job and the
requester is not inside the session the teardown kills - the same shape as `cold-boot-round.ps1 -Mode detached`.
`android-door-chain.ps1` (both its asks) and `device-switch-round.ps1` go through it. `tooling/native/test-restart-door.ps1`
grades the command without a tablet: the label survives a tag with spaces and slashes, the delay never goes below a minute,
the string `-r now` may not appear, the sender receives exactly the composed command, and the two rounds must not mention the
immediate restart. Green here at 05:10.

`tooling/native/suite-on-board.ps1` waits for ssh on the installed set (and stops with a word if fastboot answers instead),
then starts `overnight-suite.ps1`. Its point is that the press on the button is the last human step: the write, the boot, the
read-back, the three cold doors, the two system round trips and the daily legs then run without a hand.

## Status of the two reported bugs

Neither change is a fix, and neither has been on the tablet: the board has been parked since 04:14, so the churn leg, the
`-Mse` streamed-clip arm and the fresh-stream probe have all run on a host and not on the panel. What they were written to do
is make the next round decide instead of the next guess: whether the sound went because the page let go of its stream, or
because our path latched itself off, and whether the white bar fails to reach the panel over a streamed clip as well as over
a file-fed one. `reduceTransparency` is answered separately and negatively (see
`docs/results-2026-12-05-the-glass-setting-never-reached-the-page-and-the-instrument-that-said-so-was-throwing-away-its-own-path.md`):
that pair of frames never moved, so the glass arm says nothing either way.
