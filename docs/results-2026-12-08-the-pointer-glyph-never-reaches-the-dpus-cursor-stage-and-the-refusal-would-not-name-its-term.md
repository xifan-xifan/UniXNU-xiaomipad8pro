# 2026-12-08 - the pointer glyph never reaches the DPU's cursor stage, and the refusal would not name its term

On the tablet, unattended. `out/persistent/ul177-quietmiss.img` (sha256 `63e7fb9f...`, kernelcache `5a621ee1...`) was written at
12:20 through `tooling/native/esp-write-round.ps1` and booted at 12:21:47 with `live args: MATCH`. Every number below came from
that boot.

## What the counters answered

- `machdep.piano_dpu_direct_scanout`: `hits=0 fallbacks=454 cursor=434`, and all 434 of those refusals are
  `quiet-glyph-off-stage=434` - never `no-overlay`, never `overlay-damage`, never `position`. The cursor overlay is in the job but
  the glyph is not on the DPU's cursor stage, so no pointer-only update can ever be quiet and every pointer move is a whole-panel
  copy (mean 20.6 ms against an 8.3 ms budget at 120 Hz). That is the lag and the drag-flicker in one line.
- The driver's own `flip mode:` line says it from the other side: `cursor_plane=on plane_swaps=0 plane_moves=0
  plane_surface_changes=0 plane_seed_changes=0 refusals=route=420,shadow=1`. The plane is enabled, never once latched, and `route`
  was the only name the refusal had.
- The registry is not the blocker: `IOMFBNumLayers = {MaxNumLayers=2}` and `IOMFBRGBSupportsCursorOnSCLregionKey = Yes` are both
  published, so the qualification note in `docs/drivers/native-gop-display.md` section 8 is satisfied - WindowServer does hand the
  pointer its own layer, and the DPU sends it away.
- The non-cursor fallbacks are `format=20`, which in this path is one condition only: `s.layout != Layout::linear`.

## Two things ruled out with this evidence

- The dual-DSI bonding phase. `bondedDirect()` compares the two links' INTF line counters and allows 12 lines; the boot snapshot
  read 1530 against 1546 (16, refused) and the idle snapshot reads 3 against 6 (3, allowed). Counters that disagree with
  themselves are not a story about the panel, so the phase term is named now rather than argued about.
- A missing cursor layer or a disabled plane: both are on, or the counters would have said `arg-off`.

## What the next read-out gives

`ba70f9cf` names each term instead of guessing at one. `PianoDpuCursorResult` gained `route-base`, `route-counter`,
`route-bonded`, `route-smmu`, `route-pipe` and `route-overlay` - the register model proves the two terms it can break without
quarantining the rig (`route-overlay`, `route-counter`) and the other four are proven on the tablet - and the direct path keeps
which layout term a rejected base failed plus that base's fourcc, plane count, `isTiled`, tile format and compression as
`layout-miss-*` and `layout-last=`. `fullscreen-audio-round.ps1` is unaffected by any of this: it verdicts PASS on this set
(`the stream came down only after the sample had played its full length`), so the owner's audio drop lives in the Safari
fullscreen gesture, which WebKit will not accept from a script
(`docs/results-2026-12-04-a-wkwebview-hands-out-no-requestfullscreen-for-a-div-so-element-fullscreen-needs-the-glass.md`) and
which needs the touch-inject diagnostic set or a real HID click.

## Wi-Fi on the same two boots

Both `ul176-cursorquiet` and `ul177-quietmiss` joined on their own: `en0` at `192.168.31.98` via `192.168.31.1`,
`https://captive.apple.com/hotspot-detect.html` answered `200` in 0.135 s, and `machdep.piano_wifi_tx_stats` reads
`submitted=1241 completed=1241 acked=1218` - the counter that read zero through level 7 at 05:4x the same morning.
