# 2026-12-12 - the panel shows exactly what WindowServer composed, so the dock icon error is not ours

Board `7ccdd855`, image `ul247-nobase.img` (`eb18c8f61b20bb59...`), boot `1797062302` at 15:58:22, USB address `169.254.38.117`.

## 1 The black frame is gone

`ul247-nobase` carries `a1bbd191`: a cursor-only job on a flipped panel that carries no layer 0 composes nothing and asks for no
`bootBack`. A scan-out still taken with `/usr/local/bin/gop-shot` on the running desktop now answers

    source=flip format=&BGA layout=8-bit allzero=0

where the same capture on `ul245-control` answered `source=boot` with 3200x2136 of black and one cursor, as recorded in
`docs/results-2026-12-12-the-boot-framebuffer-of-a-running-desktop-is-black-with-one-cursor-in-it.md`. The rest of the boot is
unchanged: `live args: MATCH`, DPU snapshot `mode: live 120 Hz`, `menu bar, dock, windows and the two widget tiles all render`.

## 2 The dock's wrong icon is in macOS's own composition

The owner reports that icons render wrongly while the pointer slides over the dock, and a phone photo of the panel shows the
联系人 (Contacts, `com.apple.AddressBook`) tile carrying a vertical blue/orange/green stripe along its right edge. Two captures of
the same instant, from the two ends of the display path, settle where that stripe is born:

| capture | what it reads | Contacts tile | whole dock band `600,1900..3200,2136` |
| --- | --- | --- | --- |
| `gop-shot` | the surface the DPU scans out | striped | - |
| `screencapture` in a `gui/501` agent | WindowServer's own composition | striped | **0 pixels differ from the scan-out** |

The panel is faithful. Nothing in `NativeGopDisplay`, `PianoDpu` or the Metal presenter adds the stripe; WindowServer put it in
the surface. The stripe also survives a `killall Dock` (the 16:07 still is after one), so it is not a stale Dock frame.

This is where the dock-icon complaint belongs, next to the group-alpha family in
`docs/results-2026-12-06-group-alpha-is-what-disappears-element-opacity-masks-and-blend-isolation-reach-the-panel-as-nothing.md`.

## 3 What the captures cannot see, so that a clean diff stops meaning clean

Two instruments that have been read as witnesses are not witnesses:

- `gop-shot` cannot photograph motion. Four `--motion` reads across a 2 s pointer sweep answered `source=torn` and all four came
  back byte-identical to the still taken before the sweep, while `machdep.native_gop_cursor` counted 41 flips in the same window.
  A still of a still desktop is the only thing it reliably returns.
- The DPU cursor plane is invisible to both paths. With `plane=on` a `screencapture` contains no cursor glyph anywhere, and with
  `machdep.native-gop-display-cursor-plane=0` the scan-out is *still* identical (`copies=0` all along), so the glyph exists only
  in what the glass shows. `diff=0` in memory says nothing about a pointer trail on the panel.

`tooling/native/panel-shot-series.py` is the pairwise differ this needed: it prints changed pixels, bounding box and the fraction
of the panel in the box for every pair in a set of stills.

## 4 The hover harness does not exercise the dock, and its coordinates are points

`piano-pointer hover` warps and posts `kCGEventMouseMoved`; after a sweep it reads `cursor 1500.0 1031.0` back from
`CGEventGetLocation`, so WindowServer's cursor really was on the dock. Dock magnification is on (`magnification=1`,
`magnification-size=110`). Fourteen live frames across three such sweeps differ **only** in the menu-bar clock rectangle
`(2889,16)-(3192,41)`: the dock never repaints. Injected moves have not been driving the dock's per-icon path, so every earlier
"hovered the dock and nothing went wrong" run is void rather than exculpatory.

The coordinates are display points, and this panel is 3200x2136 pixels at 1600x1068 points. A hover asked for at `y=2065` clamps
to `1068` - the bottom edge - and a hover from `x=200` to `x=3000` parks at `x=1600`. The dock band is `y 995..1065` points, the
icon row centre `1031`.

## 5 Next

A real hand on the trackpad over the dock, captured through the `gui/501` agent, is the only witness left for the hover complaint.
For the striped tile, the ground truth to compare against is the icon IconServices hands the Dock, not the Dock's frame.
