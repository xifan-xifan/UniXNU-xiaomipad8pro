# The live capture works again, and what the two views said about the pointer trail and the blank widgets

Board 7ccdd855, installed set ul245-control, `origin/main` at 35dfaa6f before this file. Windows host, panel at the USB
link-local address, mac-lan as the build host.

## The tool that photographs a moving desktop, and the three things that had it reporting nothing

`tooling/native/screen-live-shot.ps1` runs `/usr/sbin/screencapture` inside a `gui/501` launchd agent and pulls the PNGs
back. It had been reporting 0 frames for a while, and the note in it that "screencapture cannot photograph a playing
panel" was wrong: a hand-made agent on the same board produced 9 MB frames the whole time. Three separate causes, all
silent:

1. `defaults write` gives the plist it writes a `com.apple.quarantine` extended attribute (from cfprefsd), and launchd
   refuses such an agent with `Bootstrap failed: 5: Input/output error` without saying why. `xattr -c` on the plist fixes
   it. This is the one that made every scripted agent silently never run.
2. Wrapping the capture in `/bin/sh` for a log makes `/bin/sh` the responsible process, TCC's screen-recording grant does
   not follow, and the capture answers `could not create image from display` - the same words the ssh case gives, which is
   how one got mistaken for the other.
3. A new agent label per frame registers a new background item, and macOS posts one persistent "App 后台活动:
   screencapture 可在后台运行" alert for each. Eleven captures, eleven banners stacked down the right edge of the owner's
   desktop, which is the thing the tool is supposed to be photographing. The agent is now built once under one label and
   only its output path moves.

Run: `screen-live-shot.ps1 -Board <addr> -Tag dk -Frames 6 -EveryMs 150 -OutDir .shots\dock`; it passed 6 of 6, and 3 of 3
before that on the same board.

## What the two views say

`screencapture` (WindowServer's composition) and `gop-shot` (the surface the DPU is scanning, `source=flip format=&BGA`)
taken seconds apart agree: the calendar and weather widgets are drawn, with their numbers, at the top-left, and the dock
icons are intact. So the desktop content in the scan-out surface is right; whether the glass shows it is now the open
question, and the owner's report that the widgets show nothing is the counter-evidence.

## The pointer trail is not in the scan-out surface

`tooling/native/cursor-ghost-probe.ps1` takes stills, sweeps the pointer across the wallpaper, and takes stills again once
it has stopped. A 10 s sweep at 30/s posted 300 moves and `machdep.native_gop_cursor` went
`swaps 2267->2567 moves 1804->2104` while the scan-out still before and after the sweep diffed **0 pixels** out of
6835200. The glyph therefore never reaches the surface the panel scans, so the glyphs left behind in the owner's photo are
being made below that surface - in the DPU's cursor stage - and the scan-out memory stays clean, which is also why a
`screencapture` at the same moment looks clean.

`-Plane` on the same tool repeats the resting state with `machdep.native-gop-display-cursor-plane=0` and back, which is
the differential between the plane's own composition and the copy path's.

## What did not reproduce without a hand on the glass

A synthetic hover along the dock row (808 posted moves at y 1018, never a button press, `piano-pointer hover`, new in
`tooling/native/piano-pointer.c`) left three stills of the dock band byte-identical, and a fourth different only because
the pointer was resting there. Stills three seconds apart miss a magnification animation, so this says the corruption is
not persistent in the composited output; it does not clear the report.

`/Users/Shared/gop-shot` dated Dec 3 answers "Protocol error" when `machdep.native_gop_display_shot_motion=1`; with
motion 0 it works. The staged copy is older than the shot header the installed kext speaks.

## Left on the board

`/Users/piano/Library/LaunchAgents/com.unixnu.sclive.plist` (the one capture agent, kept by `-LeaveAgent`, deleted
otherwise) and `com.unixnu.ftprobe.plist`. The sctest/sdiag/scq agents and the burst stills under /tmp are gone. The
usernoted store was moved to `group.com.apple.usernoted/db2-asleep-1215` trying to clear the banner stack; it did not
clear, and the banners are still posted. `machdep.native_gop_display_shot_motion` is back at 0 and
`machdep.native-gop-display-cursor-plane` back at 1.
