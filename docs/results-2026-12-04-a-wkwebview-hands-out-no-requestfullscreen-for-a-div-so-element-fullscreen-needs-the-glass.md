# 2026-12-04 — a WKWebView hands out no `requestFullscreen` for a `div`, so a page taking the Space needs the glass

Follows `docs/results-2026-12-04-in-real-fullscreen-the-pages-own-bars-reach-the-panel-and-gpu-clocks-are-not-the-jank.md`. The owner's
two open reports (the fullscreen animation is choppy and after a few transitions the sound goes, plus white controls that stay
invisible until the pointer is over them) both live on the page's own fullscreen path, so the leg was given the instruments to
measure an animation and to ask a page what it thinks, and the pair was tested where it could be tested: on `mac-lan`, no tablet.

## 1. The harness can now measure one animation

`tooling/native/piano-fs-loop.m` gained three things, all built and run on the build Mac as
`out/fs-loop/piano-fs-loop` `c8708fd5eba146dfc3095cf1416d7fdc0d696e71e670b53726fcd3a996502e1b`:

* `-P`: after every mark (a toggle asked, or a click issued) the display link is sampled twenty times at 100 ms and the row is
  printed as `fs: profile <kind> 100ms min <n> med <m>: ...`. The median is that machine's own cadence, so the buckets are
  graded against it and not against 12 from a datasheet - the build Mac reads `med 6` at 60 Hz, the tablet will read 12.
  A bucket at 0 is a tenth of a second in which the panel showed nothing, which is what "choppy" is when it is real.
  The buckets need a counter the beat does not touch: `beat:` clears `dlFrames` with `atomic_exchange`, so measuring against it
  gave buckets of `-54` until a second, never-cleared `dlTotal` was added for the marks.
* `-F`: poll `document.fullscreenElement` (and its `webkit` spelling) every 250 ms and print `fs: page fullscreen at <ms> TAG WxH`
  when it changes. Element fullscreen tells AppKit nothing - no window notification, no Space - so the page is the only witness,
  and its answer is what pairs with the click to make an element transition measurable.
* `-T <s>` with repeatable `-E <js>`: ask the page something at a chosen moment and print what it returns, which is how a control's
  own computed `opacity`/`color`/`backdrop-filter` becomes a number instead of a guess about the glass.

`fs: transition <kind> <ms> frames <n> of <owed>` closes a mark with the ask-to-notification span next to the frames the panel
actually got, so a slow animation and a stalled one are different lines.

## 2. The click does reach the page, and the gesture is real enough for a handler

`-C 0.891,0.086` against `tooling/native/assets/video-overlay-repro.html?fsbox=1`, whose new fixed `FS` button sits at
`right:20px;bottom:20px` inside the element that would go fullscreen (so it is in the same corner before and after the
transition): `fs: click issued ... point=980,60 view=1100x700`, and the page's own `#state` changed to what its click handler
writes. The AppKit view's bottom-left origin is the reason for the fraction arithmetic, not a quirk of this page.

## 3. What WebKit will not do, measured rather than assumed

The page reported `element fullscreen refused Error: no requestFullscreen on DIV`. `requestFullscreen`,
`webkitRequestFullscreen` and `webkitEnterFullscreen` are all absent on a `div` in this WKWebView, so element fullscreen is
unreachable from a window this process owns - and the earlier note that "WebKit refuses `requestFullscreen` without a gesture"
was reading the missing method as a refused gesture. Consequences, in order of preference:

* A page's own element fullscreen has to be driven in Safari, the way the owner reaches it. The only unattended press this
  machine has is the panel's own frame injection - `machdep.piano_touch_inject`, a script like `80:<x>,<y> 60:` in panel pixels
  (`package/PianoTouch/TouchInject.h`) played by the frame thread so the tracker, the gestures and the multitouch path run as
  for a finger - and that OID only exists on a set booted with the TEST-ONLY `piano-touch-inject=1`. `tooling/native/daily-checks.ps1`
  already voids a touch verdict when it sees injection live, so this belongs to a diagnostic set and not to the daily one.
* Window fullscreen (`toggleFullScreen:`) stays fully automatable, which is what the jank and the sound legs actually churn.

## 4. What the legs do with this

`tooling/native/fullscreen-leg.ps1` passes `-P -F` (and `-C` when given `-ClickFx`/`-ClickFy`), grades the buckets, and fails a
round in which the panel blanked for a whole 100 ms during a transition; `-GlassAB` runs the identical churn with Reduce
Transparency on and off and prints both arms, which is the owner's suggested control treated as an arm rather than an opinion.
`tooling/native/acceptance-summary.ps1` has a row for each, so a choppiness or glass regression reaches the acceptance table
instead of a log file.

**Not yet verified on the tablet.** Built and run on `mac-lan` (`Darwin 27.2.1`, 60 Hz display link); the tablet has the previous
harness `61a86d4ddd7f...` until a leg redeploys this one by hash, and the board is parked pending 0082 (see HANDOFF).
