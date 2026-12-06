# The calendar plate has no content host: chronod and every widget extension are alive, WidgetRenderer is not (2026-12-06)

## What was measured, over ssh, on the running desktop (ul138-restartlock, 15:56)

- `pgrep -fl chronod` -> `/System/Library/PrivateFrameworks/ChronoCore.framework/Support/chronod` pid 1195, and `launchctl print gui/501`
  carries its services (`com.apple.chrono.widgetcenterconnection`, `com.apple.chronoservices`, `com.apple.widget-observation`).
- `pgrep -fl Widget` -> about twenty widget *extensions* (WeatherWidget, StocksWidget, CalculatorWidget, Notes.WidgetExtension, ...), so the
  timelines themselves are being produced by their owning apps.
- `pgrep -x WidgetRenderer` -> nothing. The rasterizer that turns an entry's views into the image the desktop shows has no process, and the
  plate therefore falls back to ChronoCore's placeholder: the dashed grid with a minus circle that the owner photographed on the calendar.
- `/System/Library/CoreServices` holds one renderer bundle only: `WidgetRenderer_Activities.app` (`com.apple.chrono.WidgetRenderer-Activities`).
  A `find` over `/System/Library` for `WidgetRenderer*` returns that app plus `WidgetRenderer.framework` - there is no Default-domain renderer
  bundle on this installed system, and no LaunchAgent names one.
- The desktop's other layers are fine in the same frame: the Dock, the menu bar text and Finder's labels all reach the panel, which is why
  "everything translucent is missing" was the wrong shape for this bug.
- Measured with `tooling/native/widget-ink.py` on the 14:14 desktop shot, the calendar plate at 60,160,180,240 carries ink 2367 (5.48 %),
  which is the placeholder's own dash grid.

## What this does and does not explain

This is the widget half of the owner's report. `docs/results-2026-11-29-the-looping-picture-was-the-desktop-widgets-cross-fading-forever.md`
already recorded `pgrep -x WidgetRenderer` at 0 and the two-snapshot cross-fade that the desktop does when it has no live content; that note
stopped the loop by restarting the widget host and never closed the missing renderer. It is still open, and it does not explain bilibili's
white control buttons, which live in WebKit's own layer tree: those stay with the panel-flush pair
(`docs/results-2026-12-06-the-staged-bars-reach-the-panel-but-the-translucency-arm-still-yields-no-second-frame.md`).

`tooling/native/widget-host-check.ps1` now asks both questions in one line (is there a content host, and how much ink is on the plate) so a
round records the state instead of re-deriving it. Its verdict for the host-alive-but-blank case is deliberately separate from the
no-host case, because only one of them is a panel problem.
