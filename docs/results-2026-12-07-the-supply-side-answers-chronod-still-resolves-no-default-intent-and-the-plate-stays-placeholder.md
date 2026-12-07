# 2026-12-07 - the supply side answers, chronod still resolves no default intent, and the plate stays placeholder

The calendar/weather plate is the owner's open row ("日历和天气显示不出来"), and the earlier rounds argued about a missing
content host. This round asked the question with the tool that exists for it (`tooling/native/widget-host-check.ps1`), on the
installed set `ul141-gpuview`, with nobody at the tablet.

## What was measured

Read pass, 12:58:00: `hosts: calendar=0 chronod=1 notify=1 seservice=1`, `/usr/libexec/seserviced` present and
`launchd state=running`, panel shot `out\shots\ul153-widgethost-pre-desktop.png` graded `ink 2348 (5.44%)` inside the plate
rect `60,160,180,240`. Verdict line: `NO SUPPLY - CalendarWidgetExtension is not running, so the plate can only show
ChronoCore placeholder art`.

Fix pass, 12:58:11 to 12:59:54: start `seserviced` through launchd, kickstart `com.apple.chronod`, wait 90 s, re-ask.
Result identical: `hosts after the fix: calendar=0 chronod=1 notify=1 seservice=1` and the same `ink 2348 (5.44%)` - the
same pixels, so no repaint happened either. The restart lever is out.

What chronod actually does after a kickstart (21:00:05 device clock, `log show --last 2m`):

```
[com.apple.chrono:placeholder.store] Task [49] com.apple.clock::com.apple.clock.WorldClockWidget Reload success
[com.apple.chrono:placeholder] Completed precaching placeholders for <CHSWidgetDescriptor: 0x7cbb9a4640;
    kind: com.apple.mobiletimer.NonNumeralCity; supportedFamilies: (systemSmall); hasDefaultIntent: NO>
[com.apple.chrono:placeholder] Precaching complete: generated 44, canceled 0
```

`hasDefaultIntent: NO` is the sentence to keep: chronod resolved a *placeholder* descriptor for the clock widget and never
created a timeline task, so nothing in this window asks for the extension. The same window contains no
`com.apple.chrono:timeline` line and no extension launch, and `pgrep -f "CalendarWidgetExtension|extensionkitservice"` is
empty while `chronod` 41698/83997, `pkd` 1290, `lsd`, `amfid` and `runningboardd` are all alive.

On the supply side: `com.apple.siriappintentsd` is registered in `gui/501` with `runs = 0`,
`spawn type = adaptive (6)`, `state = not running`, and `launchctl kickstart` of it does not spawn it (it takes a
transaction, not a kickstart).

## What this rules out, and what it does not

The volume is not the gap. `/System/Library/PrivateFrameworks` carries the nine Chrono/Fuse/Widget frameworks,
`/System/Applications/Calendar.app/Contents/PlugIns/CalendarWidgetExtension.appex/Contents/MacOS/CalendarWidgetExtension`
exists (171,552 bytes, root:wheel), and `ExtensionKit.framework` is present. A chronod restart is not the lever, and
neither is asking launchd for `seserviced`.

What is left is the App Intent default-value path that turns `hasDefaultIntent: NO` into a usable default, which is the
same area `com.unixnu.driver.AppleKeyStoreState` was added to the collection for. The honest ordering is therefore: install
that collection, then re-run `widget-gate-check.ps1` (KB1, KB2, KB3) and this tool on the same rect, and only then talk
about the intent chain again. Nothing was written to the tablet in this round: two read passes, one `seserviced` request,
two chronod kickstarts, and panel shots.