# The touch Y regression, and what a 1280 MiB pool did and did not fix

Two things settled on the night of 2026-11-30 into 2026-12-01, both from the owner's own eyes rather than from a guess.

## Touch Y: a boot argument that had been changed for no reason

The owner reported on ul41, ul42, ul43 and ul44 that a tap lands at the mirrored height
(上下是反的) while left and right stayed correct, and recalled that an earlier install set had it right.

The boot argument history in `out/persistent/*.json`, against what the driver prints at boot:

| install sets | `piano-touch-flip` | console line |
|---|---|---|
| ul25-ps ... ul30-audio9, ul35-touch ... ul40-vbl0 | 2 | `flip X 0, Y 1` |
| ul31-touch0 ... ul34c-nowb, ul41-touch0 ... ul44-pool1280 | 0 | `flip X 0, Y 0` |

`piano-dpu-flip=4` and `native-gop-display-flip-lossless=1` are identical in ul40-vbl0 and ul41-touch0, so
nothing on the scanout side changed when the touch flip went 2 -> 0: the picture was not asking for it.
Value 2 is bit 1, which is the Y flip alone, so X keeps the mapping the owner says is correct.

ul45-touchflip.img = ul44-pool1280.img with `piano-touch-flip=2` and nothing else
(SHA-256 `eb5d80bb8fea291795f87c96c44112f44f2d57c6715048ecba0b2fcada433afb`). Its first boot prints
`flip X 0, Y 1` (`logs/usb-console/ul45-first-com.log`), and the owner's verdict is 触摸是同一位置.

The measured-axis probe (`tooling/native/touch-axis-probe.ps1 -Judge`) still did not run: it drives Safari
through System Events, and an Apple event sent over ssh hangs this box, so the Safari page never opened.
The evidence used here is the argument archaeology plus the owner's observation, and `logs/ul43-acceptance.md`
keeps its "touch axes match the picture" row as unevidenced until a measurement lands.

## GPU: a bigger pool helps, and the filter path is still the problem

`machdep.piano_gpu_paged` on the ul45 desktop, two minutes after boot with Safari up: `pool=839/1280M`,
441 MiB spare, above the 256 MiB (`NativeAdrenoPoolRenderShare=4`) that a second client needs to stay inside
the pool. On ul43 (pool 1024 MiB) the same desktop sat at 738 -> 686 MiB used and the idle frames looped.

The owner's two observations after the change:

- Bilibili's small-window to full-screen transition still stutters a little;
- the player's control-bar buttons (volume, settings, full screen, wide screen) render invisible, and only
  appear white once the pointer is over them.

Those buttons are CoreAnimation filter/opacity layers, which is the same `CA::OGL::FilterNode::apply` ->
`SDFElementGroupNode::retain_surface` -> `tu_AllocateMemory` path that sampled hot on the idle desktop
(see docs/results-2026-11-30-the-idle-desktop-starves-the-gpu-fallback-path-and-loops-three-frames.md).
A layer that draws nothing and a frame loop that costs 30 ms per out-of-pool allocation are the same path
behaving badly, so the pool size was a relief, not the cause. The next step is the filter path itself.

## ABL: every macOS boot spends one A-slot retry

`slot-retry-count:a` read 6 during the ul43 switch legs and 4 at the start of the ul45 write; the Android
boot marks the slot successful and macOS never does, so each native boot decrements it and ABL stops booting
the slot at zero (this is what HANDOFF calls the sw1 `boot_completed` miss). Nothing was unbootable tonight
(`slot-unbootable:a = no`), but the budget is three boots and the remaining acceptance legs need more than
that, so `slot-success-crc` (tooling/persist/maint-session.py, writes only boot_a's GPT attribute bit 54 and
the two CRCs) has to run before the ul45 legs start.
