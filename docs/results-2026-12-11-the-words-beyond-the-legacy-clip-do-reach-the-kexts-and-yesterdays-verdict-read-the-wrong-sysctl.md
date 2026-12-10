# The words beyond the legacy clip do reach the kexts: the morning's verdict read `kern.bootargs` instead of the merged line

Measured on `ul227-fencewhy` (`210b9d4275cbc29e`) on 2026-12-11 at 07:40, ten minutes after the restore.

## What the morning claimed

`docs/results-2026-12-11-the-boot-argument-tail-past-byte-1024-reaches-no-driver-and-forty-two-recorded-words-have-been-livi...`
and `HANDOFF.md` line 952 say 42-43 of the installed image's ADT-tail words reach no driver, because
`kern.bootargs` stops at 1016 bytes, and they void `docs/results-2026-12-11-the-stopped-tick-...` on the ground that
`ul228-vblrun`'s `native-gop-display-vbl=1` and `ul229-defer0`'s `native-gop-display-defer=0` were in that suffix.

That reasoning reads the wrong view. k27 0066 exists precisely to make the tail readable, and its own header says how:

- `PE_boot_args_extend()` copies the loader line and `/chosen/piano-boot-args-<entry>` into a 4096-byte buffer
  (`piano_boot_args`), and `PE_boot_args()` returns that buffer once it exists - so `PE_parse_boot_argn` and
  `PE_parse_boot_arg_str`, which is what every `piano-*` kext wrapper calls, scan the merged text.
- `kern.bootargs` is `PE_boot_args_clip()`: the merged text cut to `BOOT_LINE_LENGTH` (1024) after its last whole word,
  kept that way because userland reads it into fixed buffers. The stackshot keeps DarwinBoot's line
  (`PE_boot_args_bootloader`). Neither is what a kext reads.
- k27 0076 adds `kern.piano_bootargs` for the unclipped text.

## What the board says

| view | bytes | contains `piano-dpu-snapshot=1`? |
|---|---:|---|
| `kern.bootargs` (the legacy clip) | 1016 | no |
| `kern.piano_bootargs` (the merged line) | 1895 | yes |

Of the record's 55 ADT-tail words, 42 sit past the clip and **all 42 are in the merged line**; `ABSENT: 0`. Among them:
`piano-dpu=2 piano-dpu-flip=4 piano-dpu-snapshot=1 piano-dpu-clean-skip=1 piano-dpu-cadence=10
piano-touch-flip=2 piano-audio=9 native-gop-display-hz=120 native-gop-display-120=1 native-gop-display-flip-lossless=1`.

Two of those words also prove the point from the driver side on this same boot, without trusting the sysctl at all:

- `piano-dpu-snapshot=1` defaults to off and registers `machdep.piano_dpu_snapshot` only when
  `PE_parse_boot_argn` returns it (`package/PianoDpu/DpuSnapshot.cpp:285`). The restore round read that sysctl and got a
  full snapshot (`logs/ul230restore-flash.log`, `phase 5: diagnostics`).
- `native-gop-display-120=1` defaults to 0 (`package/NativeGopDisplay/NativeGopDisplay.cpp:1552`), and the snapshot for the
  same boot reports `mode: live 120 Hz (every timing word matches the plan on both links)`.

## What follows

- The morning's two boot-argument A/Bs were not image-against-itself: `native-gop-display-vbl` is read at
  `NativeGopDisplay.cpp:1700` through `PE_parse_boot_argn`, so `ul228-vblrun` did change the driver's behaviour.
  `docs/results-2026-12-11-the-stopped-tick-...` is therefore not void for that reason. Its numbers still came from one
  pair of boots graded while the round believed the word was inert, so treat them as a single observation and re-run the
  pair before quoting them again.
- The clip is real for the readers that use the legacy view - the `kern.bootargs` sysctl, the stackshot record, arm64
  `static_if_init` before the device tree exists, and DarwinBoot's own `CommandLine[1024]`. The placement table in
  `docs/boot-args-length.md` stays as written; only its "measured false" sentence was wrong.
- The gate now grades the tail against both views: `tooling/native/esp-write-round.ps1` appends
  `merged: <kern.piano_bootargs>` to `logs/<tag>-live-args.txt`, and `tooling/k273/live-args-match.py` prints
  `beyond the legacy clip: N ... present in the merged line, so the kexts read them` for the words that used to be
  reported as lost, and keeps a hard `ABSENT` only for words in neither view (exit 3 unchanged for a word the record added).

Reproduce: `sysctl -n kern.bootargs | wc -c` (1016), `sysctl -n kern.piano_bootargs | wc -c` (1895), then
`python3 tooling/k273/live-args-match.py out/persistent/ul227-fencewhy.json logs/<tag>-live-args.txt`.
