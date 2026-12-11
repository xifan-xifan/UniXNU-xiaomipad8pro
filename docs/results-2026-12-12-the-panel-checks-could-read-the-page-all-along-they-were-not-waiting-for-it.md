# 2026-12-12 - the panel checks could read the page all along; they were not waiting for it

Board: ul241-motion, macOS 27.3 seed, USB ssh 169.254.95.233:2222. All four tools below ran against the unit.

## What was actually broken

`piano-fs-loop -E` never ran its JavaScript. The eval task was posted with
`performSelector:withObject:afterDelay:` and on this userland that never fired, so every round that asks the page
for the rectangles of its own controls got nothing back and blamed the page. Reproduced with `-w about:blank -E 1+1`:
no `fs: eval` line at all, on ul240 at 05:12 and again at 05:15. Scheduling the same work as a one-shot
`NSTimer` - what the beat timer already does, and what demonstrably fires - answers:

    fs: 1 eval task(s) scheduled at +32 s
    fs: view backing x=400 y=320 w=2200 h=1400 top=416 scale=2.00 screen=3200x2136 at 39422
    fs: eval at 39442 -> BTN 10 BAND 38,501,644x22 BARSRC bpx-player-control-wrap VIEW 1100x700 DPR 2 CLICK 0.33,0.5

Both early returns in that path used to be silent; they now say which precondition failed (`web=nil` or
`js=0 characters`), and the count is printed, so a future round cannot be blind without saying so.

The harness log had two writers on one file. `say()` writes to `-o` in append mode *and* to stdout, and four
callers also redirected stdout onto the same path, so stdout's own offset kept rewriting over the lines the
appender had landed: a line arrived truncated mid-word and the round read a log missing its own middle. stderr
now goes to `<name>.out` beside it.

The layout pass slept a fixed 18 s. This userland spends the first ~17 s of a GUI process inside AppKit waiting
for the session - first beat at 16.9 s, an eval asked for at +2 s delivered at 17.1 s - and a real bilibili
player page answered at 39.4 s. The round now polls for the two lines it needs.

`overlay-controls-check.ps1` could not start at all under Windows PowerShell 5.1: `($Motion ? ... : ...)` is a
parse error there, and its motion flag was also being passed as the first word of the remote command, which ssh
swallowed as its own option (`unknown option -- -`, 60 attempts, then a verdict about a page it never shot).

## What the panel showed once they could read it

`overlay-controls-check.ps1 -Mse -Motion` on ul241: PASS. Over a plain file clip the red bar put 16112 solid px
and 23310 glyph px on the panel and the `backdrop-filter` green bar 16960 and 22201; over the same bytes as a
MediaSource stream the counts were 23277 and 22159. White glyphs on a translucent bar over a playing clip do
reach the panel.

`widget-host-check.ps1 -Motion`: the calendar widget is drawn - 12月 冬月初四, the weekday row, 1-31 with today
boxed - ink 4285 in the graded rect, `source=torn allzero=0`. The plate below it is still an empty shell carrying
a 处理完 label, with `WeatherWidget` (pid 1427) and `CalendarWidgetExtension` (1424) alive. `-Fix` took
`seservice` 0 to 1 and the plate had not changed three minutes later.

`control-on-panel-check.ps1 -Motion` graded the page's own bar and control as present (control moved 0.818
against peers 0.389). It should not be believed yet for the whiteness question: in the same burst the control box
reported `white 0.00` while the video frames behind it reported up to 0.48 white, so that measure is measuring
the video. 14 of the 44 frames were an exactly-zero page, which is why `gop-shot` now prints `allzero=`.

## What is still open

Whether the pixels that reach the captured scanout are the pixels the glass shows. Everything the capture
reports says the controls are drawn; the owner's eye says they are invisible until the pointer is over them.
The next discriminating step is a frame where capture and glass can be compared directly, not another
measurement of the capture.
