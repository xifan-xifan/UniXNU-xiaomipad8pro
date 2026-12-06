# Group alpha is what disappears: element opacity, masks and blend isolation reach the panel as nothing (2026-12-06)

The owner's two open complaints on the running desktop are the same-shaped but separate: bilibili's white player buttons
are invisible until the pointer is on them, and the calendar's translucent plate shows no content. A ladder page that draws
one white probe per drawing primitive settles the first one, and the log settles the second one as a content-host question.

## 1. The ink ladder, and what the panel answered the first time it ran

`tooling/native/assets/ink-ladder.html` fills the web viewport with black and lays 15 probes in a 5x3 grid; two solid markers
(red at the viewport's top-left, blue at the far corner) let `tooling/native/ink-ladder.py` find the grid inside the panel shot,
so no coordinate coming from the page is trusted. `tooling/native/ink-ladder-check.ps1 -Tag ladder02` drove it end to end:
push page, open in Safari, `gop-shot`, grade.

| probe | on the panel |
| --- | --- |
| 1 plain white | max 255 |
| 2 `opacity: .6` on a leaf | **max 0, ink 0** |
| 3 `opacity: .6` on a parent | **max 0, ink 0** |
| 4 own layer (`translateZ(0)`) | max 255 |
| 5 own layer + `opacity: .6` | max 153 (= 255 x .6, correct) |
| 6 `will-change: opacity` + `.6` | max 153 |
| 7 text, 8 svg circle, 9 svg symbol+`use` | max 255 |
| 10 `-webkit-mask-image` | **max 0, ink 0** |
| 11 `backdrop-filter: blur(8px)` | max 255 (glass itself is fine) |
| 12 `filter: blur(0)`, 13 radial fade | max 255 / 255 |
| 14 `rgba(255,255,255,.6)` as the colour | max 153 |
| 15 `mix-blend-mode: screen` inside an `.6` parent | **max 0, ink 0** |

The failures are exactly the primitives that need an intermediate buffer before the mark can be composited - element `opacity`
on a layer that is not composited on its own, `mask-image`, and blend isolation - and they fail to *nothing*, not to a wrong
alpha. Everything that carries alpha in the pixels themselves (rgba colour, radial fade) and everything the compositor composites
with its own opacity (5 and 6, at the correct 153) arrives intact. So the alpha value is not being lost by a second multiplication:
the whole group is dropped.

That is the shape the bilibili report has. A control bar whose icons sit at opacity below 1 renders as nothing, and the page's
`:hover` rule, which raises them to 1, makes them appear the moment the pointer arrives - which is exactly what the owner sees,
and the reason Reduce Transparency moved 102 sampled pixels and nothing more (`docs/results-2026-12-06-the-flip-arm-had-never-run-and-the-calendar-plate-is-a-placeholder-not-a-blur.md`).

What this file does *not* claim: it is our page, graded on the panel, not bilibili's page. The measurement of the real page's own
bar is `tooling/native/control-on-panel-check.ps1`, whose first real run is still owed.

## 2. The calendar plate still has no content host, and now there is a chain for why

Fresh on the running board (uptime 17 min, boot with `ul139-swapwait.img`): no `WidgetRenderer` process, no
`group.com.apple.chronod/WidgetArchives`, no `~/Library/Caches/com.apple.chronod` at all, and no WidgetRenderer launch attempt
anywhere in the last 60 minutes of the unified log. `chronod` itself is alive and logs, at boot,
`[com.apple.FuseBoard:Common] unable to load FuseBoard -- this process will not be able to receive scenes`, repeated
`failed to open connection to AppleKeyStore: 256` / `MobileKeyBag Unexpected AppleKeyStore error: -536870212`,
`Unable to find com.apple.weather.widget extension directly`, and it does locate `com.apple.iCal.CalendarWidgetExtension`
(`/System/Applications/Calendar.app/Contents/PlugIns/CalendarWidgetExtension.appex` is present). Widget extensions for other
apps do launch (HomeEnergyWidgetsExtension, JournalWidgets), so extension launching in general works.

Also found while poking at the renderer: `/System/Library/PrivateFrameworks/WidgetRenderer.framework/WidgetRenderer` is a broken
symlink - `Versions/A` holds only `Resources` and `_CodeSignature` - so `launchctl asuser 501` on that path answers
`posix_spawn(): 2: No such file or directory`. Other frameworks look the same on disk (BackBoardServices has no binary either,
because the binary lives in the dyld shared cache), so the broken symlink is not by itself proof that the renderer is missing;
it is proof that this path cannot be exec'd, and the two candidate real paths are that framework path and
`/System/Library/CoreServices/WidgetRenderer_Activities.app`. Unresolved, and named here so the next round does not re-derive it.

## 3. A harness bug of the same family as the folded-line leg: PowerShell split scp's option argument

`widget-host-check.ps1` called `scp ... -o UserKnownHostsFile=($env:TEMP + '\piano-known-hosts') ...`. In PowerShell argument
mode that is three separate arguments - `-o`, `UserKnownHostsFile=`, `D:\Temp\piano-known-hosts` - so scp receives an empty
option value plus a stray file name and the pull fails, which is why that tool can only ever report `no panel shot`. Fixed by
passing one pre-computed `-oUserKnownHostsFile=$KH`. `tooling/native/tests/test-leg-paths.ps1` now scans every tool under
`tooling/native` for that argument shape, alongside the folded-line signature it already pins.

## 4. The same question one level down, and what is still owed there

To separate a WebKit tile-renderer fault from a group and render-target fault under CoreGraphics on this GPU bridge, a PDF was
hand-built (tooling/native/assets/make-ink-group-pdf.py, writing ink-group.pdf): a black plate with a plain white rect, the
same rect at fill alpha .6, a form xobject declaring a /S /Transparency group drawn at ca .6, and the same form without the
group at ca .6. Preview renders PDF through CoreGraphics and its own window does reach the panel, so the probe can be read off
a gop-shot.

Two things stopped it being read this round, recorded rather than papered over:

- A tool built on the Mac and launched over ssh (launchctl asuser 501, with and without sudo -u piano, ad-hoc signature, bare
  binary and inside an .app with CFBundleExecutable, with a run loop, and with setActivationPolicy:Regular) runs to completion
  and reports a Metal device, but no window of it ever appears on the panel. ink-group-probe.m is checked in with that history
  in its header so nobody spends an evening rediscovering it. open -a Preview from the same ssh session does appear, so the
  difference is in how the app is registered with the GUI session and not in the panel path.
- Preview restores its own zoom and scroll, so the far corner mark leaves the frame and the grader cannot size the probe box.
  ink-ladder.py now finds the corner marks as squarish blobs sitting on black instead of by a global bounding box, which it
  needed anyway because a sunset wallpaper is full of r>230, g<40, b<40 pixels whose bbox spans the frame. A probe whose visible
  box is not pinned still cannot be graded, so the next attempt pins the view before it touches the detector.

ink-ladder.py also gained --spec, --cols and --rows, so any probe with two corner marks reuses the one grader.