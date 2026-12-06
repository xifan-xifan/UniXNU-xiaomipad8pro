# 2026-12-07 - the acceptance record read one log family and called the rest missing

## What the record said, and what was on disk

`logs/ul144-acceptance.md` (05:32) reported **45 of 60 rows not green** for the installed set
`ul141-gpuview.img` (`26069e64dc73c0cea03fbb27ce5372fe2743ea9fd9a171b5062ac0f9be1bebec`,
`out/persistent/installed.json`, written 2026-12-06 22:02). Twenty of those rows were not hardware
failures: the legs that measured them had run under a different log prefix. The pass that installed
the set writes `ul141-*`, `ul141acc2-*`, `ul141daily2-*`, `ul141-widget3b-*`; the overnight reruns
write `ul144-*`. `acceptance-summary.ps1` supports several `-Prefix` values but globbed files with one
stem only (the shortest), and with `ul141` and `ul144` both five characters long the choice was
arbitrary, so the record silently read one family and graded the other as `missing`.

## Fix

`tooling/native/acceptance-summary.ps1`: keep a prefix only when no shorter prefix of the same record
already globs it (`$Stems`), expand every file pattern across those stems (`Expand-Stems`), and
de-duplicate the resulting file list before sorting by mtime (`Unique-Files`) so a log covered by two
stems is quoted once. The `logs/usb-console` ADC glob used `-Filter`, which takes one pattern, so it
now goes through `-Path` with the same expansion - the same hole that hid the skin-feed row at 23:1x.

## Result on the same logs

Regenerated with `-Prefix "ul141,ul141acc2,ul144" -Set ul141-gpuview` into `logs/ul141-acceptance.md`:

- not green: **45 -> 30** of 60 rows;
- `installed set identity`, `Data store binding`, `HyperOS still boots and is the same build`,
  `daily instruments`, the flashed-image carrier/daily-args rows and `single-frame hardware decode`
  now quote their measurement instead of `(none)`;
- `command channel during the pass` moved from `missing` to **FAIL**, which is the honest state: it now
  finds the channel ledger from the 05:04-05:24 rounds instead of reporting that no ledger existed.

No leg was re-run and nothing was written to the board to produce this number. It is the same evidence,
read completely.

## What is actually open on ul141-gpuview (30 rows, grouped)

1. Needs the device-side selector, i.e. a persistent `boot_a` write: `switch to HyperOS on the tablet
   menu`, `switch to macOS on the tablet menu` - documented in
   `docs/results-2026-12-05-the-installed-boot_a-carries-no-selector-so-the-one-shot-flag-has-no-reader-and-the-switch-goes-through-the-pc-side-boot_a-swap.md`.
2. Needs a leg that has not run on this set: pointer liveness, the windowed and fullscreen bar-over-clip
   arms, the real-page fullscreen survival, native decode, streamed-clip arm, the page-raised-bar arms,
   the fullscreen-churn sound trio, audio state, panel blank during animation, glass and fence A/B arms.
3. Kernel/round semantics: `the restart carries its own watchdog budget` (arm() declined because it had
   already armed earlier in that boot), `boot verdict provenance` (boottime only, no `kern.bootargs`).
4. Owner judgement or ears: `touch axes match the picture` (measured 2026-12-03, before verdicts carried
   their boot), the charger-domain carrier hold (`piano-audio-guard-recover=3` not in what is running).
5. Real userland gaps: `a desktop widget has a content host` - `CalendarWidgetExtension` never starts,
   so the plate shows ChronoCore placeholder art; `the page raises its own bar on the panel, flipped and
   copied` - the flip path serves 37148 swaps and refuses every copy.

The forbidden arm (`native-gop-display-damage=0`) stays unarmed; its row reports `not asked for`.
