# The three desktop plates are blocked in chronod before its provider is ever asked

Measured 2026-12-07 on the installed set (`out/persistent/installed.json`, `ul141-gpuview.img`), board
`ssh -p 2222 root@192.168.31.98`, chronod pid 32841 (boot 08:58) and its earlier boot at 08:23, against the stock
MacBook Pro on macOS 27.2.1 (`ssh mac-lan`, chronod pid 994) as the control.

## What the plates actually are

The desktop holds three widgets, and `chronod` names them in its service dump:

```
MobileTimelineService
    Enabled: true
    Protection Level: ClassD
        [com.apple.Photos::com.apple.Photos.PhotosReliveWidget:...:-1220794358647619799]:
            State: blocked
        [com.apple.weather::com.apple.weather.widget:com.apple.weather:1289529871828302290]:
            State: blocked
        [com.apple.iCal::com.apple.iCal.CalendarWidgetExtension:com.apple.CalendarWidget.CalendarMonthWidget]:
            State: blocked
```

Calendar Month (`systemSmall`), Weather (`systemSmall`), Photos Relive (`systemMedium`). The stock Mac carries the same
three families, so the set is stock macOS 27 desktop default, not something we placed by hand. The host registered
against chronod is `NotificationCenter` (`[widgetHosts] [NotificationCenter] Updated - activated, configuration:
containerCount: 3; widgets: 3`), which is also where the render session lives: `[widgetRendererServer] Chrono render
service connection from <BSProcessHandle ...; NotificationCen:1304; valid: YES> activated` followed by
`[widgetRendererSession] [<WidgetRenderSession-WidgetInstance... CalendarMonthWidget...>] Initialized` and
`Task priority did change: foregroundUserInteractive`. So the drawing side is set up for these three entries.

## Where it stops

`timeline.store` takes the entry, marks it blocked, and refuses the first reload:

```
[com.apple.chrono:timeline.store] [...CalendarMonthWidget] on local Add to store.  Marked as state: blocked
[com.apple.chrono:timeline.store] [...CalendarMonthWidget] Reload with configuration [initial-immediate-free-1]
[com.apple.chrono:timeline.store] Task [0] [...CalendarMonthWidget] Preparing reload
[com.apple.chrono:timeline.store] Task [0] [...CalendarMonthWidget] Rejecting attempt to queue an .initial reload
```

Over the whole 4-hour window on the board: `Marked as state: blocked` 18 (three families re-added six times each),
`Rejecting attempt to queue` 18, `Reload success` **303 in `placeholder.store` and 0 in `timeline.store`**. The
placeholder path works end to end; the timeline path has never run once this boot. `Marked as state: reload` appears
515 times for catalog entries, so the store is not globally dead - only these placed entries are refused.

The stock Mac, asked the same way over 3 hours: `timeline.store` `Reload success` 2, `Rejecting attempt to queue` 0,
`Marked as state: blocked` 0, sqlite extended error 787 0. The board logs 56 of those primary-key constraint failures
(`_BSSqlitePreparedSimpleStatement ... received extended error 787 (constraint failed)`), the Mac none. That pair is
the sharpest divergence found so far and is where the next attempt goes.

## What this retires

- Missing widget renderer or missing appex: the render session for the calendar entry is initialised inside
  `NotificationCenter`, and `CalendarWidgetExtension.appex` is on disk. On this OS the extension is the timeline
  provider and the render is in-process in the host; a `WidgetRenderer` process is not how macOS 27 does it.
- `seserviced` plus a chronod restart: `-Fix` was already run (see `logs/ul142fix1-widget-host.log`), and the
  provider is still never asked, which is consistent - the reload is refused before the provider is reached.
- Glass, blur, or the GPU path: `logs/ul144bk-overlay.log` 03:59 measured `backdrop: PASS` on this same machine, and
  the plate's placeholder art is itself a translucent layer that does reach the panel.

## Next

Restarting chronod makes the whole sequence reproduce inside seconds: `pkill -x chronod` on the board, then the 8-minute window reads `ADDS 107`, `BLOCKED 3`, `REJECT 3`, `TS_OK 0`, `PS_OK 50`, and the three placed families. No key, no reboot, no write outside the user caches.

`tooling/native/widget-gate-check.ps1` now reads these counters (with `-Mac` for the control), so the gate is a number
rather than an impression. The next attempt is the store itself: what `blocked` means as an add-time state, whether
the 56 primary-key failures are the cause or a bystander, and whether chronod refuses for all three families because
of one shared gate.

`chronod` on the board also logs `unable to load FuseBoard -- this process will not be able to receive scenes` at
boot. The Mac control window (3h, no boot in it) cannot confirm or deny that line on a stock Mac, so it is not yet
ruled in or out.
