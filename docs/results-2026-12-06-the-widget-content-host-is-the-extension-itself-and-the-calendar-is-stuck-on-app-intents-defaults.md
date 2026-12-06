# The widget content host is the extension itself, and the calendar is stuck on App Intents default values (2026-12-06 22:4x)

Two owner reports went in together this time: bilibili's white player controls are invisible until the pointer is on them, and the
transparent calendar plate on the desktop shows no content. The panel shot at 22:32 (`out/shots/glass-desk1.png`, 3200x2136,
`/usr/local/bin/gop-shot` over ssh) shows what the calendar actually is: a glass plate carrying ChronoCore's own placeholder art - a
dashed grid and a circle with a minus - not a blank region and not a lost repaint. So the question is not whether the panel can show
widget content; it is why nothing ever supplies a timeline.

## The earlier note was wrong about the missing host, and a stock Mac settles it

`docs/results-2026-12-06-the-calendar-plate-has-no-content-host-chronod-and-every-widget-extension-are-alive-and-widgetrenderer-is-not.md`
concluded that `FuseBoard.framework` and a Default-domain `WidgetRenderer` are absent from our system volume, i.e. a content gap in the
image. That conclusion came from looking at our volume alone. The same listings on `mac-lan` (the build Mac running stock
macOS 27.2.1 / 26B131, which is the same major build train as the tablet's 27.3 / 26C5035r) give the same picture:

| check | stock Mac 27.2.1 | this tablet 27.3 |
| --- | --- | --- |
| `ls /System/Library/CoreServices \| grep -iE 'widget\|chrono\|fuse'` | `WidgetKit Simulator.app`, `WidgetRenderer_Activities.app` | same two |
| `ls /System/Library/CoreServices/Widgets` | No such file or directory | same |
| `ls /System/Library/PrivateFrameworks \| grep -iE 'chrono\|fuse\|widget'` | `CalendarWidget`, `ChronoCore`, `ChronoKit`, `ChronoServices`, `ChronoUIServices`, `ContactsWidgetUI`, `FuseBoardServices`, `WidgetObservation`, `WidgetRenderer.framework` | the same nine names |

Apple ships no `FuseBoard.framework` and no Default-domain `WidgetRenderer.app` on macOS either. On macOS the thing that rasterizes a
widget is the widget extension process itself: `pgrep -fl widget` on the Mac lists `CalendarWidgetExtension`, `WeatherWidget`,
`WorldClockWidget`, `HomeWidget` and about fifteen more running out of their `.appex` bundles, and the tablet has eighteen of the same
processes running. Nothing is missing from the volume; what is missing on the tablet is that `CalendarWidgetExtension` never starts.

## Where the chain actually stops

chronod (pid 1301 this boot) is alive and does try. Its own lines around the failed provisioning:

```
2026-12-06 06:25:49.936 E chronod[1301:1e92] [com.apple.appintents:Connection] `<LNFetchOptionsDefaultValueConnectionOperation: ...>` timed out after 30.00 seconds
2026-12-06 06:25:49.936 E chronod[1301:1e92] [com.apple.siri:Intents] -[INCWidgetIntentProvider _provideAppIntentWithOptions:completionHandler:]_block_invoke Failed to load default values for <private> widget intent: Error Domain=LNConnectionErrorDomain Code=1014
2026-12-06 06:25:49.936 E chronod[1301:1e92] [com.apple.appintents:Connection] [com.apple.findmy.FindMyWidgetItems] Operation not found: unable to cancel operation with identifier ...
```

so every widget whose timeline goes through an App Intent (Calendar's does: `INCWidgetIntentProvider`) waits 30 s for a default-value
connection that never answers, and chronod then parks the widget with `Lazy refresh timer fired - no pending work` rather than retrying
promptly. The desktop shows the placeholder indefinitely.

The Mac answers that connection from `/usr/libexec/seserviced` (running there, pid 1260; `linkd` runs on both machines). On the tablet:

```
-rwxr-xr-x  1 root  wheel  3027392 Oct 31 00:06 /usr/libexec/seserviced
/System/Library/LaunchAgents/com.apple.seserviced.plist        (present)
gui/501/com.apple.seserviced = { active count = 0  state = not running  program = /usr/libexec/seserviced }
```

The binary and the agent are both there; the job has simply never been spawned, and nothing in this boot asked for it by name in a way
launchd would honour. Asking directly works and it stays up:

```
launchctl kickstart gui/501/com.apple.seserviced   ->  pid 5489, state = running, last exit code = (never exited)
```

## What this does and does not explain

- It does not explain bilibili's controls. Those are WebKit content in Safari's own process, and the 2026-12-04 probe already read them
  as `opacity: 1`, `col=rgba(255, 255, 255, 0.8)`, `bg=rgba(0, 0, 0, 0)`, `bf=none`, `mask=none` over the video - App Intents is nowhere
  in that path. The white-control question goes back to `control-on-panel-check.ps1`, whose layout pass now has a harness that can carry
  its probe (`e2cd995f`).
- It does say the calendar is a *supply* failure with a named 30 s timeout and a named service that has never run, which is a different
  class of problem than "the system volume lacks the renderer" and is testable without touching the image.
- Not yet run: whether a `seserviced` that is up before chronod asks (kickstart, then `launchctl kickstart -k gui/501/com.apple.chronod`)
  gets `CalendarWidgetExtension` launched and real content onto the plate, and whether that survives a reboot. If it does, the follow-up
  is why the on-demand spawn never happens, not a new image.
