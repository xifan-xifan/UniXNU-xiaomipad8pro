# The panel is fresh at one hertz, white at 0.8 lands to the pixel, and the real-page arm was grading a login wall

Owner report of 2026-12-06, still open: bilibili's white controls stay invisible until the pointer is moved onto them,
and the desktop's translucent calendar plate "shows no content". The suggestion was that the two share a cause - that
whatever is missing from the calendar is the same thing missing from the controls - and that a panel shot would be the
place to start. This pass took the shots and read them numerically. Nothing here needed the kernel.

## 1. The plate does have content: it is ChronoCore's placeholder, drawn at low alpha, and it reaches the panel

`out/shots/alpha-desk-1206-2332.png` (gop-shot, 3200x2136, `source=flip`), cropped at 2x into `out/shots/crop/cal`:
the plate carries a title skeleton bar, a date skeleton bar, a dashed grid of minus marks and a circle with a minus.
That is ChronoCore's own no-timeline art, and it is *translucent content that arrived*: the dashes and the skeleton
pills are low-alpha white over a blurred wallpaper, and they are on the panel. A plate with no content and a plate
with invisible content look different, and this one is the former.

The supply side was then asked directly, on the boot that has `seserviced` registered and running:

    23:35:09 | hosts: calendar=0 chronod=1 notify=1 seservice=1
    23:35:09 | supply: /usr/libexec/seserviced ... launchd state=running
    23:36:31 | hosts after the fix: calendar=0 chronod=1 notify=1 seservice=1
    23:36:35 | ink in 60,160,180,240: ink 2367 (5.48%) mean-deviation 4.6 edge-energy 22079
    23:36:35 | verdict: NO SUPPLY - CalendarWidgetExtension is not running ...

`launchctl kickstart gui/501/com.apple.seserviced` had already been answered (the job was running before this round)
and `pkill -x chronod` gave chronod a fresh start, and the plate's ink is *exactly* the placeholder score recorded for
an empty plate, 2367. So the App Intent default-value connection that the 2026-12-06 note blamed is not the last door:
the chain stops one step earlier, at PlugInKit never launching the extension process at all. `logs/w-cal-fix1-widget-host.log`.
The row stays open and it is a supply question, not a painting question.

## 2. Where the two symptoms were assumed to share a cause, the panel says they do not

The control bar in the same shot was graded against the CSS the page itself reports for those elements
(`col=rgba(255, 255, 255, 0.8)`, `op=1`), with `out/shots/lum.py` reading the panel pixels:

    auto-txt      max= 213.1 p2= 207.0     (the 自动 label, fill 255,255,255 at 0.8 over a video near 10)
    play-tri      max= 231.0 p2= 231.0     (the play triangle in the same bar, opaque)
    cal-plate     mean= 143.4              (the placeholder plate, composited over the glass)
    safari-tab-text p2= 240.0 mean= 234.9  (Safari's own chrome in the same frame)

White at alpha 0.8 over a backdrop of about 10 composites to 0.8 * 255 + 0.2 * 10 = 206. The panel shows 207. That is
within one quantum of the arithmetic, so group alpha, element alpha and the plane blend are doing their job in a real
WebKit page over real video. There is no missing-alpha mechanism left to blame for the controls, and the dim look of
`rgba(255,255,255,0.8)` over a bright video is what the same CSS does on stock macOS.

## 3. Freshness, measured off the scanout instead of off an opinion

`/Users/Shared/clock.html` (one update per second, the wall-clock epoch in 340 px digits) was opened in Safari and
captured: at the board's own `date +%s` = 1796572891 the panel was showing 17965728xx (`out/shots/clock-warm.png`).
A presentation that lags by seconds would show a stale number, and it does not. Two related facts fell out of the same
page, both worth recording because they constrain the capture tools rather than the board:

- `gop-shot` refuses a moving frame - `gop-shot: scanout kept changing; retry on a still frame` - so any burst taken
  against a `requestAnimationFrame` page comes back with no files at all. The clock page is deliberately 1 Hz so the
  grader can always get a still.
- The idle desktop with a clip parked scans one distinct frame across ten shots
  (`logs/stall/idle-desk2-1206-233858`), so a burst of identical hashes is a *still page*, not a stuck panel. Ten
  identical shots are only evidence when the page was known to be animating.

`tooling/native/desktop-stall-snapshot.ps1` could not produce that number until now: its scp handed the host and the
path to scp as two arguments, so scp read the local destination as a second source, and its remote cleanup ran before
the guard, deleting the burst on the failure path (e2dd7c80).

## 4. Why the real-page arm's FAIL is not evidence, and what owns that row now

Two bugs were fixed in `control-on-panel-check.ps1` first. The click epochs came off the harness in milliseconds
(`Date.now()`) and the shots in seconds (`date +%s`), so every click sat a thousand times ahead of every shot, both
phase windows read empty and the tool could only ever say the burst did not cover the phases (44d69cd3). With the
clocks on the same scale the same burst classified 8 shown and 13 hidden shots and produced its first differential -
and that differential was still wrong, for a reason the log makes visible:

    23:46:40 | layout: ... eval at 12606 -> BTN 10 BAND 38,501,572x22 ... bpx-player-ctrl-volume css=502,501,36x22 ...
    23:59:28 | geometry: the graded pass never reported the named control, so the layout-pass boxes stand ...
    23:59:28 |   verdict: FAIL - the page raised its bar (0.026 of the frame moved) and the panel shows none of it

`BTN 10` in the layout pass and `BTN 0` at every eval of the graded pass is not the bar hiding: bilibili serves an
unlogged viewer a 30 s trial, and the shots from those runs show what replaces the player - the 登录 plate with the
试看30秒 pill (`out/shots/crop/wide-1.png`). Once the trial ends the page stops carrying the `bpx-player-ctrl-*`
elements the layout pass measured, so the boxes the grader used point at a different layout, where a "control that
does not move" is a box over nothing. The arm cannot grade a page that removes the controls mid-round, and the FAIL
rows in `logs/ctl-desk2-ctlpanel.log` and `logs/ctl-desk3-ctlpanel.log` say nothing about painting. The row belongs to
the staged arms, which put a known bar over a known clip and keep the page out of the loop:
`overlay-controls-check.ps1 -Backdrop` and `element-fullscreen-round.ps1 -FlipAB`. A geometry refresh from the graded
pass went in as well, so if a page ever does report its controls twice, the boxes follow the reflow instead of the
older layout.

One more thing was on the panel during the clock round and is worth knowing before any arm that clicks is trusted: a
Safari privacy sheet, 设备并收集数据 with 不允许 / 允许, was up over the page (`out/shots/crop/clock-warm.png`). A
modal like that swallows clicks, and a scripted press cannot dismiss one: the injection argument is `ln=1`
(package/PianoTouch/TouchInject.h, counted at PianoTouch.cpp:85) and `configs/daily-boot-args.json` forbids it in a
daily profile precisely because a scripted frame driving the pointer stops every touch leg from measuring the glass -
`daily-checks.ps1:160` voids its own axis verdict and `acceptance-summary.ps1:271` fails the record - so the installed
line drops it. A modal like that needs the owner's finger, and so do the press-driven arms.

## 5. The acceptance queue was not running its legs

`logs/ul141queue.log` ends with legs A to J listed at one second apart and no verdicts. Each leg did fail inside a
second, and `logs/ul141queue-runner-err.log` says how: `& $script @args_` binds an array splat positionally, so
`-Tag ul141` landed in the callee's first parameter and the thermal feed was asked for `SshPort=ul141`. The queue is
now `logs/ul141queue2.ps1`, which hands each leg to `pwsh -File` so the switches are parsed as written, and started at
00:03 with leg B dropped for the reason in section 4. `open rows now` at the end of that log is the count to read.

## 6. Two things the daily queue added while this file was being written

The alpha question now has the tree's own instrument on it, not just a hand measurement. `daily-checks.ps1 -Ramp` graded
twelve shots of the page's own alpha ramp and every step landed where arithmetic puts it
(`logs/ul141queue2-A.log`, 00:07:50):

    background box 95, full white 255, so coverage is read on a span of 160 levels
    alpha 0.2  panel 0.20  rgb (123.0, 123.0, 136.0)  +0.00
    alpha 0.8  panel 0.80  rgb (222.0, 222.0, 225.0)  -0.00
    verdict: PASS - the panel shows the coverage the page asked for (worst 0.00, exponent 1.00)

So the 207 measured over the video in section 2 is not a coincidence of one frame: on this boot alpha 0.2/0.4/0.6/0.8
come back at 0.20/0.40/0.60/0.80 with a worst error of nothing, exponent 1.00, no gamma of the blend. Whatever the owner
is seeing on bilibili, it is not the panel losing alpha.

The other item is a warning about a table row. `daily-checks.ps1 -FlipAB` is not an independent instrument: each arm is
`control-on-panel-check.ps1 -Fullscreen -FlipLossless <1|0>` (daily-checks.ps1:545-552), so the flip A/B inherits the
real-page arm, and the real-page arm is the one section 4 disqualifies. The flipped arm this round printed
`FAIL flips=37148 cursor-copies=0` with the counters alive and 0 copies - the flip path served every '&BGA' plane-0
swap - so what that row can honestly say today is that the flipped stage is counting flips and the page under it was a
login plate. Filling it needs the staged bars (`pulse-controls-check.ps1`, `overlay-controls-check.ps1`, which share
`glass-arm.ps1`) under both values of `machdep.native_gop_flip_lossless`; neither staged tool carries the flip arm yet.
