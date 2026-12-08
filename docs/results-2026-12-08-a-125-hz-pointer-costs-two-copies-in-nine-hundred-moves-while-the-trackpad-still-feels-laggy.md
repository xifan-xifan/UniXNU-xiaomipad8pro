# 2026-12-08 - a 125 Hz pointer costs two copies in nine hundred moves, so tonight's lag is not the display path

Owner report on the installed `ul188-contract120` set (booted 22:18:01, `logs/ul188-flash.log`): with the keyboard cover's
touchpad the pointer feels bad ("用触摸板，鼠标指针很卡"). Everything below was read from that same boot, unattended; the
touchpad itself was not touched during the measurement, which is the one hole left at the end.

## The panel and the contract are what the daily check claims

From the boot's own console (`logs/usb-console/ul188-first-com.log`):

```
1934  PianoDpu: refresh: intf1 frames 2288 -> 2408 in 1000015 us: 119.998 Hz (INTF pixel clock 159664 kHz); line 905 -> 904
2079  NativeGopDisplay: M3: display attributes published (120 and 60 Hz, 8-bit SDR sRGB, software pacing over 120 Hz scanout)
2088  NativeGopDisplay: hardware started (VBL timer 120 Hz, power states registered, hot plug 1)
```

and live from the registry at 23:1x:

```
$ ioreg -l | grep -A 2 IOMFBDisplayRefresh
"IOMFBDisplayRefresh" = {"displayRefreshStepMachTime"=0,"displayRefreshStep"=0,
  "displayMaxRefreshInterval"=35791394,"displayMinRefreshInterval"=35791394, ...}
```

35791394 is 2^32/120: the dictionary publishes one interval as both minimum and maximum, which is exactly what
`native-gop-display-120=1` is for (docs/drivers/native-gop-display.md:75). That closes the credential the handoff was still
owed, and it explains why the line `refresh contract: 120 Hz` never showed up in the capture: the console's
`Kernel boot args:` line is cut in the capture at 304 of its 1804 bytes (`logs/usb-console/ul188-first-com.log` line 14), so
the argument itself is not readable there either. The published dictionary, not the log line, is the credential.

## What a fast pointer actually costs on this boot

`tooling/native/cursor-plane-round.ps1` at 22:52 moved the pointer 192 reports and got `plane_moves=168` with `+1` copy. A
longer sweep at 23:05-23:07 (seven bursts of 130-200 relative reports at 5-8 ms apart, 125 Hz, `win-hid-input.py` on COM7,
930 reports in total) moved these counters:

| counter | before | after | delta |
| --- | --- | --- | --- |
| `cursor` (jobs that refused direct scanout because a cursor was on the panel) | 475 | 1455 | +980 |
| `quiet-glyph-off-stage` | 476 | 478 | +2 |
| `quiet-overlay-damage` | 194 | 977 | +783 |
| whole-panel copies (`N copied` of the flip line) | 475 | 477 | +2 |

So a fast relative pointer arrives at the DPU cursor stage and costs two copies in nine hundred moves. `quiet-overlay-damage`
is the *direct scanout* refusing to treat a pointer move as a base-plane handoff (GopDirectScanout.h:208 `cursorQuietMiss`,
called at NativeGopDisplay.cpp:4681): a pointer move is by definition overlay damage, and the composed path then handles it on
the cursor stage instead. That is the design, and at 125 Hz it is nearly free.

Idle, for the same boot: WindowServer burned 2.96 s of CPU in a 20 s window (14.8 % of one core), 344 swaps in that window
(17.2 presents/s on a still desktop), `hits=0 fallbacks=77594->77938` with `format=76051` and `layout-last=&BGA` - the base
surface WindowServer hands over is still tiled, so direct scanout never takes a base. That costs a composed flip per frame, not
a copy, and it is the open item in docs/results-2026-12-08-the-copy-is-gone-*.md.

## Where the lag therefore is not

- Not the refresh rate: 119.998 Hz at the panel, a fixed 1/120 s contract published, VBL on a 120 Hz timer.
- Not WindowServer saturation at idle: 14.8 % of a core.
- Not the cursor stage refusing the glyph: `quiet-glyph-off-stage` grew by two across 930 pointer reports.

What has not been measured is the cover's own report rate under a finger. The plain path has no throttle -
`fGate` is the lid/cover gate (PianoKeyboard.cpp:736, 1683), not a rate limiter - so macOS sees one relative report per I2C
frame, and the descriptor declares 400 dpi against the pad's 865 counts per inch (Wn8030Piano.h:730-768,
`piano-keyboard-dpi`), which means macOS runs its own mouse acceleration over the top. The measurement that decides it is the
driver's own `touch N:` trace: those lines are logged once per 25 reports after the first 120, so a ten-second drag gives
reports per second straight from `log show`. No `touch N:` line exists in the 25 minutes before this writing, so nobody had
dragged by the touchpad while these numbers were taken.

## Tooling found on the way

`capture-com.ps1` started through `powershell -File ... -ExcludePorts COM6 COM7` binds only `COM6`: the second token never
reaches the array, so the resident capture opens COM7 and `win-hid-input.py` gets `PermissionError(13)` on the input ACM
function. The script's own comment (line 9) says the list has to arrive comma-joined, and `cold-boot-round.ps1:69` already
passes it that way; `esp-write-round.ps1:155` and `:190` did not, and are fixed here.