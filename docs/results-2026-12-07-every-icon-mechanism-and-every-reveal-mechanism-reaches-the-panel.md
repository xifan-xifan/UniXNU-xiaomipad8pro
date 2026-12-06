# Every icon mechanism and every reveal mechanism reaches the panel

Measured 2026-12-07 on the installed set with `tooling/native/ink-ladder-check.ps1`, board
`ssh -p 2222 root@192.168.31.98`, panel shots from `gop-shot` (`source=flip format=&BGA layout=8-bit`).

The owner's report is that bilibili's white controls (volume, settings, fullscreen, wide) stay invisible until the
pointer lands on them. Two families of explanation were open: the icons are drawn by a mechanism that never reaches the
panel, or the reveal (hover changes the style, the style never paints) is the broken half. Both were measured here, on
a black page filling the viewport, with the two corner markers the grader uses to place its cells.

Icons (`assets/icon-ladder.html`, 4 by 3, `InkFloor 300`), `logs/ul144icon-ink-ladder.log`: all 12 cells ok -
opaque block 16384, `div`+svg36 1336, `span`+svg36 1336, svg circle 3616, css-sized svg 1674 (both in a `span` and a
`div`), raster in a `span` 16384, text 2108, inline svg 1336, `display:inline` svg 1336, `position:relative` svg 1336,
and the bilibili-shaped play glyph at `rgba(255,255,255,.8)` with `fill:currentColor` 586 (max 204).

Reveal (`assets/reveal-ladder.html`, 4 by 2), `logs/ul144reveal2-ink-ladder.log`: all 8 cells ok. Every cell starts
hidden and is revealed once by the page itself on a 1.5 s timer, with no pointer anywhere near it - inline opacity,
`transition: opacity`, the same with a delay, `visibility`, a strip that slides up with `translateY` plus opacity, a
class swap that changes a stylesheet rule, `will-change: opacity`, and a Web Animations call
(`element.animate(..., fill: forwards)`), which on this stack is composited rather than repainted on the main thread.
The shot is taken at 9 s, long after every transition settled.

One honest correction: the first reveal run reported `5 bar-slide MISSING` with `max=0`. That was the fixture, not the
panel - the strip was pinned to the bottom edge of its cell, outside the grader ring - and it reads ok once the strip is
centred. The failing reading is kept as `logs/ul144reveal-ink-ladder.log` rather than deleted.

## What follows

Neither family explains the report. A timer-driven reveal reaches the panel through every mechanism the player uses, so
"the style changed and nothing painted" is out, and "that svg mechanism cannot be composited" is out. What the ladder
does not have, and the real page does, is a **live video layer under the bar**: every cell here sits on black. The next
attempt should be the open row this leaves, a control over a streamed clip (and the same inside element fullscreen,
where the owner saw it), rather than another control over a black background.

`assets/reveal-ladder.html` is new; the tool and its grader are unchanged.
