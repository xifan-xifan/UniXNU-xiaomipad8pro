# 2026-12-06 - the staged bars reach the panel; the translucency arm still yields no second frame

Run while the board was idle between the ESP write and the acceptance chain, on ul129-dailytimer, so this is the
translucency question re-opened on the timer-free daily line and measured with nobody at the glass:

```
tooling/native/overlay-controls-check.ps1 -Tag ul129glass -GlassOff -Fullscreen -Board 192.168.31.98
01:14:08 | shot 3200x2136 ... verdict: PASS - both bars are on the panel over the clip (red 16112, green 16960,
             ratio 1.05), glyphs included (42155 and 23970)
01:14:08 | glass: write 1 (-dict-add ...); pref reads 1
01:17:17 | glass arm did not land: the second arm never produced a frame, so the pair was never taken
01:17:17 | glass: cleared again, the session had no prior value
```

What that does and does not say. The staged page's two bars - one plain, one asking for `backdrop-filter` - both reach the
panel over a playing clip, glyphs and all, in the configuration the board runs every day. So "the layer never reaches the
panel" is not what the staged repro shows, and the owner's guess about the glass effect is not tested by it either: the arm
that would have made it a pair produced no frame at all after `reduceTransparency` was written, which is the same failure
`glass-arm.ps1` was written to refuse to hide (two identical frames would have meant the arm never landed; here it is one
frame and a void). The likely reason is the order of the leg rather than the setting: the clip is playing again by the time
the arm is applied, and `gop-shot` refuses a moving frame, so the shoot waits until its own patience ends. Next attempt
should hold the page paused for the whole arm, which is the only change the leg needs.

And the honest limit, said plainly because the row will otherwise read greener than it is: the staged page is not bilibili.
The owner's report is about a real page's own controls (play, volume, fullscreen, wide) staying invisible until the pointer
moves over them, and a fixture whose bars pass does not answer that. The real-page pair needs the site loaded in Safari,
which is an owner-present leg.
