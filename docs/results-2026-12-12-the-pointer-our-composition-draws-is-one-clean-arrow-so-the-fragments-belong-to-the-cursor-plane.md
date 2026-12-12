# 2026-12-12 - the pointer our composition draws is one clean arrow, so the fragments on the glass belong to the cursor plane

Board `7ccdd855`, installed set `ul247-nobase` (`eb18c8f6...`), boot 16:44:12, USB address `169.254.233.74`, `origin/main` at
`e9a8b858` before this file. The owner reports that icons come out wrong while the pointer slides over the dock, and a phone photo of
the panel shows the pointer as several arrow fragments in one box.

## 1 The striped 联系人 tile is the same on a real Mac, so that half of the complaint is closed

`.shots/live/icons/Contacts.png` is `NSWorkspace iconForFile:` for `Contacts.app` on the board; `piano-icondump.m` was built and run
the same way on the owner's MacBook (`.shots/ref/contacts-mac-128.png`). At 128x128, **1 of 16384 pixels differs by more than 40
levels**, and the columns sampled at the right edge are identical to within one level (`x=104 (71,124,67)` on both, `x=112 (71,101,47)`
and `(71,101,46)`). The blue/orange/green band along the right edge is the shipped macOS 27 artwork, not our cache, the Dock,
WindowServer or the panel.

## 2 The glyph our own composition draws is one clean arrow

`machdep.native-gop-display-cursor-plane=0` at runtime moves the pointer to the CPU composition, whose result *is* in the memory the
panel scans (`source=boot`, `copies=2 cursor_forced=2`). A `gop-shot` with the pointer parked at panel (800, 1000) contains, out of
6,835,200 pixels, **267 lit pixels in a 21x36 box** - the arrow, 10.5x18 points on a 2x panel - and the same 21x36 box again with the
pointer at (1400, 1400). Rendered 8x it is one complete arrow: outline, interior, tail, nothing else. So `overlayOf`, the
origin-and-extents words and the glyph rectangle are all right as far as the copy path is concerned, and a second glyph or a sheared
copy could not have come from them.

## 3 The fragments are a sheared copy of that arrow, drawn by the plane

Zooming the owner's photo (`.shots/glyph/photo-cursor-region.png`, cropped from the 4032x3024 original around the lit cluster at
x 2280..2640, y 1440..1800) shows the arrow's leading edge repeated as four parallel diagonal bands, with the arrow's tail breaking
out at the lower right. That is what fetching one image at the wrong row pitch looks like: every row slides sideways by a fixed amount
until the picture repeats diagonally. `gop-shot` and `screencapture` cannot see it, because the DMA4 stage is in neither capture path,
and the plane was programmed without one refusal this boot (`refused=0 none`, 206 flushes, 199 moves), so the registers hold what
`mapCursor` asked for and `cursorPipe` read back.

## 4 What made that unmeasurable, and what is now readable

The one line that would have said what the plane was given - `overlayOf`'s `cursor: surface WxH, glyph ..., words ...` - fired during
the boot's first seconds and is not in the log store: a `log show --info --debug` over the whole boot returns 148 NativeGopDisplay
lines, none of them that one, and no `layer 1:` line either. `machdep.native_gop_cursor` printed counters but no geometry.

So the last glyph handed to the plane is now kept and printed: `glyph=x,y WxH pitch=P at X,Y falls=a,b,c,d` ahead of the counters in
`machdep.native_gop_cursor`, with `falls` counting per reason the origin-and-extents words were refused
(`GopCompose.h`'s `GlyphFall`: absent, outside, hotSpot). The fallback in every one of those cases is the whole surface, which is the
other way a quad ends up carrying more than the glyph. `tooling/native/piano-icondump.m` runs unchanged on any Mac, which is what
settled section 1; the plane-off read of section 2 is three `sysctl -w` calls and two `gop-shot` invocations, reverted before leaving
the board (plane back at 1).
