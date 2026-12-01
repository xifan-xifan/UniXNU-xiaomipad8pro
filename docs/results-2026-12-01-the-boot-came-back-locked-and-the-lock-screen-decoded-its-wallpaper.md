# 2026-12-01 - the boot came back locked, and the lock screen decoded its wallpaper on two cores

## What the instruments said first

`tooling/native/daily-checks.ps1 -Tag ul54` at 18:32 (`logs/ul54-daily.log`) was green where the machine is usually green -
120.0 Hz on both links, boot guard `healthy; restart reason normal`, store `state=2 generation=6`, GPU `lvl=9 mhz=734`, the
Class A units both `PASS` - and it failed the one leg that looks at the panel:

    18:34:41 | shot after 45 s idle: gop-shot: scanout kept changing; retry on a still frame

That is the wording for "the picture will not hold still", so the first guess was the display path. It was not.

## What was actually on the panel

`ps -Ao pid,pcpu,comm -r` named the mover: `VTDecoderXPCService` at 192 %, with `WallpaperAerialsExtension` behind it, and
`launchctl procinfo 1442` said the responsible process was that extension. `gop-shot` then produced a frame, and the frame was
the login window: a clock, `piano`, `Enter Password` (141,528 B, the same size band as the dark-panel frame the script already
warns about). Nothing was wrong with the display path; the session was sitting behind the lock screen, and the lock screen plays
an aerial wallpaper that this machine decodes in software - two cores, forever, with nobody able to use the desktop.

The reason it locks came out of the preference the fresh store came back with:

    "autoLoginUser" => "piano"
    "autoLoginUserScreenLocked" => true

Auto-login was logging in at boot (`who` showed `piano console`), and then locking the screen on the way in. With the Data store
started over, `askForPassword` and the lock state were whatever a first boot has, and the earlier rounds - where the owner typed
the password once at the panel - hid that. `pmset -g custom` also still had `displaysleep 2` on battery and `10` on AC, so every
unattended round would walk into the same wall: no Aqua session, no Finder, `piano-display-hold` asserting in a domain that has
nothing to hold, and an instrument suite that grades a locked clock as a moving picture.

## What was changed, and the proof

On the board, over ssh, no key press and nothing typed from the host (docs/persistent-boot.md keeps the password as the owner's
to type):

    defaults write /Library/Preferences/com.apple.loginwindow autoLoginUserScreenLocked -bool false
    defaults write /Library/Preferences/com.apple.screensaver askForPassword -int 0     (idleTime was already 0)
    pmset -c displaysleep 0 ; pmset -b displaysleep 10
    pkill -x loginwindow        # auto-login logs the same session straight back in, unlocked

Read back: `autoLoginUserScreenLocked => false`, `askForPassword => 0`, `displaysleep 0` on AC, and `who` again at
`piano console Dec 1 02:40`. The next `gop-shot` was 6,905,432 B, and the PNG is the desktop: menu bar, Finder window, Dock,
the still `DefaultDesktop.heic` wallpaper. `WallpaperAerialsExtension` and `VTDecoderXPCService` are alive next to it at
0.0 % - the decode was the lock screen's, and it stops when the screen is not locked.

These three settings live on Data, so they belong to the store: a round that starts the store over loses them the way it loses
the userland, and `data-store-*` switches now have to list them (the layer reinstall in
[the store round](results-2026-12-01-the-replaced-store-resumed-with-its-marker-and-the-layer-came-back-by-hand.md) is the same
class of thing).

## Instrument change

`daily-checks.ps1` now reads the three facts and names the failure, because a locked screen is otherwise indistinguishable from a
stuck panel from the host side: it reports the auto-login lock flag, the `askForPassword` value, both `displaysleep` timings and
whether Finder is up, and it compares the idle frame's size against the desktop's (`SIZE=` from `stat`) so a ~150 kB frame is
reported as the lock screen rather than as a scanout that will not settle.
