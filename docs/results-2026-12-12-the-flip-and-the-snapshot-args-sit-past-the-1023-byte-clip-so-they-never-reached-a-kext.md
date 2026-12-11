# 2026-12-12 07:37 three boot arguments in the installed ADT never reach a kext, `piano-touch-flip=0` among them

## What was measured

`tooling/native/touch-presence-check.ps1` was extended to report where an argument sits in the ADT's
`piano-boot-args-macos`, and on the installed set it reads:

```
flip=0 (at 1062 of 1101, kext clip 1023) effective=auto (the ADT value is past the clip)
```

Two independent readings behind that line, both from the live unit at 07:36-07:37:

- the ADT property's argument string is **1101 bytes**, and `piano-restart-failover=120` starts at 1035,
  `piano-touch-flip=0` at 1062, `piano-dpu-snapshot=1` at 1081 - all past 1023;
- `sysctl -n kern.bootargs` answers **1016 bytes**, its last words are `... piano-power-rp=1 piano-thermal=1`, and
  `grep -c -E 'touch-flip|dpu-snapshot|restart-failover'` over it answers **0**.

`PE_parse_boot_argn` reads that clipped copy (`PianoTouch.cpp:207` for the flip), so those three arguments are inert on this
install. The 1023-byte clip and the fact that a long line pushes late arguments out are the same mechanism that commit
4e5d048a recorded for `piano-usb-shell` on k27 0066; nothing had checked the tail since.

## What it explains

`piano-touch-flip` is what decides 上下: 0 none, 1 X, 2 Y, 3 both, and anything else (including absent) is **auto**, resolved
at start from the panel - "BOE as processor Y, CSOT Y reversed; the calibration's panel wins over gpio100, and its invert_y
over both" (`PianoTouch.cpp:63`). The unit therefore runs auto, and whoever put `piano-touch-flip=0` in the ADT to pin the
orientation pinned nothing. That is the shape of the owner's reports: correct on one build, 上下反了 after a calibration or
panel-detection change, with no knob in the installed set that could hold it still. `piano-dpu-snapshot=1` being inert also
means the snapshot instrument the display work assumed was on was never on.

## The fix, and why it is a write

Move the load-bearing arguments inside the first 1023 bytes of the tail (or shorten the tail: it carries dead weight like
`piano-wifi-native-boot=0` and `piano-gpu-gl=0`), then rebuild the ESP/boot set from the edited ADT
(`tooling/adt/boot_args.py`'s `with_set(..., "macos", tail)`, then `build-k273-esp.py --kc ... --adt ...` and the mcopy of
`kernel.macho.adt` with a sha read-back) and write it. That is a persistent write, so it goes through the write plan with
the marker read-back and the switch-leg read of `slot a`; the value to pin is the one the owner's finger accepts, and the
driver's own start line (`flip <name>`) plus this tool's `effective=` field are what record it.

## Also settled in the same pass

`machdep.piano_dpu_idle_state`'s `frames=` is **not** a presented-frame counter - it stayed 0 through six fullscreen
toggles with the clip playing (07:35, 1609 samples at ~30 ms, `native_gop_cursor` flips 1690 -> 2199), because the idle
refresh is not armed here. The per-present records are `machdep.piano_dpu_flip_ring`, which needs `piano-dpu-flip-ring=1`
in the same ADT edit; `tooling/native/gop-flip-ring/` (2f0821cc) decodes it and prints gap percentiles in refresh periods,
host-tested against a 120 Hz fixture with a 100 ms hole. And the harness only toggles when it is launched into the GUI
session (`launchctl asuser 501 launchctl submit`, as `fullscreen-leg.ps1:309` does) - started straight over ssh it reports
`entered=0 exited=0` and measures nothing.
