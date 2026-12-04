# The glass setting never reached the page, and the instrument that said so was throwing away its own path

The owner's report on 2026-12-05 repeats the same two symptoms and adds one instruction: the fullscreen transition is choppy
and after a few transitions the sound disappears, which is a solved bug coming back; the white page controls stay invisible
until the pointer is on them, and the owner's own guess is the glass effect, offered as a thing to try rather than a
conclusion. Both were taken to the panel at 04:04, on the installed set, while the quiet hours held the audio legs.

## What the installed set actually carries

Read back from the board rather than from a build log (`ioreg -p IODeviceTree -n /`):
`native-gop-display-damage=0`, `piano-audio-guard-recover=3` and `piano-restart-failover=120` are in the macOS boot line, and
the collection that holds them is the one with the guard needles in it (`kc-ul113a.bin`: `charger blips held` once,
`piano-audio-guard-recover` once, `live: speaker: STOPPED:` once). So the sound fix is on the machine and the dropout is not a
dropped build. `piano-touch-inject` is **not** in this line - it is in `ul114-touchinject` - which is why every real-page leg
that has to press the page's own fullscreen button is blocked until that set is on the board.

## The glass arm did not land, and could not have

`tooling/native/overlay-controls-check.ps1 -Tag ul117glass -GlassOff` wrote `reduceTransparency` to 1 for the piano session and
read it back as 1. The panel's own answer, `tooling/native/img-diff-bbox.ps1` over the two shots:
`3200x2136 changed=6 bbox=(3144,20)-(3156,36)`. Six sampled pixels, in the corner where the menu-bar clock ticks. The two
grades are letter-for-letter the same: red 16112 px, green 16960 px, glyphs 40570 and 22534.

That pair does not acquit the glass effect, because the panel never moved; and on mechanism the setting could not move it
either: `reduceTransparency` is about WindowServer materials - menu bar, Dock, frosted sheets - while bilibili's control bar
is pixels a page paints inside WebKit. The CSS side of the same guess stays open, with its own arms: `bf=none` measured on the
element, and `-Backdrop`, which compares a plain tint and an asked-for blur against the clip behind them.

The old restore left the setting at 1 when the session had no prior value. It now deletes the key instead; the board was
cleared by hand before this file was written.

## The instrument was grading nothing

`Take-Shot` wrote its progress lines to the pipeline, so its return value was several log lines followed by the path, and
`overlay-controls-check.ps1:64` handed that array to `overlay-pixels.py` as arguments. Every verdict in the round above is a
`usage:` message, and `GlassPixelDiff` received the same array and reported `no pair of shots to compare`. Fixed at the
source (`| Out-Null` on the emissions), which also repairs the `$thinShot`/`$thinrefShot` pair in the backdrop arm. The PNGs
were always fine: graded by hand, both fixture bars are on the panel over the clip, at 16112 and 16960 sampled pixels.

## The same guess, re-pointed at the video path

The fixture's bars survive a clip handed to `<video src>`; the owner's page loses its bar over a clip the site hands the video
stack through MediaSource. That gap is measurable with nobody at the glass, so the round grew a third arm.
`out/native-tools/piano-1080p30.m4s` is the same 1080p30 clip repacked as fragments on the build host (same frames, same
`h264 High@4.0` stream, no audio track), the fixture accepts `?mse=1` and feeds it through a SourceBuffer under the same two
bars, and `-Mse` shoots both arms and prints one line naming the pixel counts each put on the panel:

    bars over a streamed clip: PASS - the plain file put red 16112 and green 16960 on the panel, MediaSource put red ...

`tooling/native/daily-checks.ps1 -Mse` runs it as leg 13d, `tooling/native/overnight-suite.ps1` asks for it, and
`tooling/native/acceptance-summary.ps1` grades the row `a bar over a streamed clip reaches the panel too`. A bar that lives
over a file and dies over a stream is the video path taking the panel, not a control asking for alpha 0 and getting it -
which is the distinction the owner is asking for, stated as a pixel count instead of an opinion about glass.

Host side: `test-glass-arm.ps1` and `test-acceptance-verdict.ps1` both pass, all three touched scripts parse. The streamed
arm has been built and not run - it needs the board (`built, to be run:`).

## Where the board is

At 04:14 the unattended door was started - boot flag to once-android, restart, HyperOS asks for its own bootloader, the ESP
write goes in from ABL - to put the injection set on the board, because without `piano-touch-inject` nothing can press
bilibili's own fullscreen button. After that Windows has seen no USB function at all: no fastboot, no adb, no ssh, and no
device arrival in twenty minutes. The console had already gone silent at 04:03 with three resident captures fighting over
COM5/COM6/COM7; the tablet's console was on COM6 by then, which is also why the 03:53 round could say `no fastboot device
after the console reset` while writing at COM5. A watch (`logs/door-watch-ul114.ps1`) writes the ESP the moment any door
opens and does nothing at all if macOS simply answers. If the board stays silent, the one action with no software door is a
long press of the power key (15-20 s) and a short press after it.
