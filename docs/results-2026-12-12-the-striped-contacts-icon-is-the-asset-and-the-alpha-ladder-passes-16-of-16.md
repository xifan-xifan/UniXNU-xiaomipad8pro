# 2026-12-12 - the striped 联系人 icon is in the icon itself, and the alpha ladder passes 16 of 16 on `ul247-nobase`

Board `7ccdd855`, `ul247-nobase.img` (`eb18c8f6...`), boot `1797062302`, address `169.254.38.117`.

## 1 The alpha ladder passes now, so the invisible-control complaint is not a CG or CA primitive

`tooling/native/ink-host-check.ps1 -Board 169.254.38.117` opens `InkHost.app` through LaunchServices (`launchctl asuser 501 open`,
the registration that makes a window of ours actually reach the panel) and grades 16 cells. All 16 reach the panel with the ink the
primitive asks for:

    cell  2 cg fill .6   mean=153.05   cell  6 cg clip mask   ink=63140 mean=127.78
    cell  9 ca group .6  mean=153.00   cell 10 ca nested .8x8 mean=163.00
    cell 11 ca mask layer ink=86544    cell 16 ca blur0       mean=252.17
    verdict: all 16 primitives reach the panel

Fill alpha, `setAlpha`, transparency layers with and without a rect, gradient-mask clip, screen blend, images at alpha, grouped and
nested CAShapeLayer/CALayer opacity, mask layers and a zero-radius blur all behave. The group-alpha family recorded on 2026-12-06
does not reproduce as a primitive defect on this set, so whatever leaves the white controls invisible in Safari and in the widget
tiles is something these cells do not draw - `NSVisualEffectView` materials and vibrancy are the obvious uncovered ground.

The vibrancy guess was tested against the one striped thing on screen and came back inconclusive rather than negative: writing
`reduceTransparency` did not move a single dock pixel, but the Dock may not have consumed the change, so it is recorded as untested
and reverted (both the user-domain key and `/Library/Preferences/com.apple.universalaccess.plist` are gone again).

## 2 The striped tile is what IconServices hands out, above the Dock and above us

`tooling/native/piano-icondump.m` calls `NSWorkspace iconForFile:` - the call the Dock makes - from a plain CLI with no window and no
GUI session, and writes the result to PNG. Run on the unit against four dock apps:

| app | strip along the right edge | where it starts, as a fraction of the squircle |
| --- | --- | --- |
| Contacts | yes, at 32, 64, 128 and 512 px alike | 0.781, 0.797, 0.797, 0.801 |
| Mail | no | - |
| Maps | no | - |
| Reminders | no | - |

Contacts renders as a grey card occupying the left ~79% of the squircle, and the remaining 21% shows three saturated bands - blue,
orange, green - at the same fraction at every size in the family. `Contacts.app` and `Mail.app` are the only two dock apps whose
`Contents/Resources` has `Assets.car` and no `AppIcon.icns`, and only one of them comes back damaged, so "icon from CAR" is not the
cause by itself.

Three things follow. The strip scales with the tile, so it is in the asset at every representation and not a resize or a stride
mistake at draw time. `iconForFile:` returns it with no Dock running in the loop, no WindowServer and no panel, so the display
portfolio is finished with this complaint. And the phone photo the owner took, the panel scan-out, and this PNG agree, which is the
same answer three times from three different instruments.

What it is not: not the `bootBack` path, not the cursor plane, not the Metal presenter. What it may be: an asset in this IPSW's
`Contacts.app`, or the CoreAsset decode on this kernel returning a family member whose width is narrower than its row bytes. The
first is checkable against another unit's rootfs; the second would need a CAR dump compared against the same asset on macOS.

## 3 What was left as found

`magnification`, `magnification-size` and `tilesize` were written to the Dock to test whether the strip followed layout, and all
three are deleted again. `reduceTransparency` was written to the user and `/Library` domains and removed again, including the
`/Library/Preferences/com.apple.universalaccess.plist` that writing it created.
