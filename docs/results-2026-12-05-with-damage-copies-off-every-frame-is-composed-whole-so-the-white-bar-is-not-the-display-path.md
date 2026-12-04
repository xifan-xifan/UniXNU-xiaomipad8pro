# With damage copies off the driver composes the whole panel every frame, so the invisible white bar cannot be hiding in the display path (2026-12-05, read from the tree, nothing new run)

The owner's report is unchanged across several sets: bilibili's white controls (play, volume, fullscreen, wide) are absent
until the pointer is moved onto them, and then they appear. `native-gop-display-damage=0` is in the installed line's `/chosen`
(read back with `ioreg -p IODeviceTree -n /`), so this section is about the set the tablet is actually running.

`package/NativeGopDisplay/NativeGopDisplay.cpp:1063` prints what that argument means, and the comment at 554-559 says the same:
with `damage=0` every frame is composed whole - no dirty-region copy, no partial panel - and the VBL tick runs as it did before
damage copies existed. So on this boot there is no state in the driver in which a rectangle WebKit drew can fail to be copied
to the panel while everything around it is copied. A bar that appears only when the pointer moves onto it is therefore not a
composition or damage question, and neither a `damage` nor a `vbl` A/B can be the fix for it. That is a code-side exclusion,
not a measurement, and it retires two A/B arms that would otherwise each cost a reboot.

What it leaves, and what the next round settles without any new code:

* `?mse=1` in `tooling/native/assets/video-overlay-repro.html` (the bar over a clip fed through MediaSource, the way a
  streaming site feeds one) graded against the same bar over a `src=` clip, in `daily-checks` 13d and the table row
  `a bar over a streamed clip reaches the panel too`. If the bar arrives over the file and not over the stream, the difference
  is WebKit's streaming video path, not the page's CSS.
* `pulse-controls-check.ps1 -Ramp`, the row that measures what alpha the panel actually shows for white asked at 0, .2, .4,
  .6, .8, 1. bilibili's bar is 0.6-white, so if the panel returns something near nothing at 0.6 while solid white arrives,
  the answer is a coverage/blend question with a number on it.
* `?thin=1` with `?bars=0`, which reads whether `backdrop-filter` kept the edge energy behind it at all
  (`tooling/native/backdrop-pixels.py`). The glass *setting* was already tested and did not move the panel
  (`docs/results-2026-12-05-the-glass-setting-never-reached-the-page-and-the-instrument-that-said-so-was-throwing-away-its-own-path.md`);
  this is the CSS side of the same suspicion, and it is a different question.
