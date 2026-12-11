# 2026-12-12 07:48 correction: arguments past byte 1023 of the ADT tail DO reach the kexts (07:37 note was wrong)

`docs/results-2026-12-12-the-flip-and-the-snapshot-args-sit-past-the-1023-byte-clip-so-they-never-reached-a-kext.md` concluded
from `kern.bootargs` being 1016 bytes and missing `piano-touch-flip` that the argument was inert and the driver ran auto. That
is wrong on both counts, and the same file's line about `piano-dpu-snapshot=1` and `piano-dpu-flip-ring=1` is wrong with it.

## What is actually true

k27 0066 **merges**: DarwinBoot's line carries `piano-boot-args=NAME` and the kernel appends the ADT's
`/chosen/piano-boot-args-NAME` to it. `tooling/k27/piano-bootargs/piano_bootargs_policy.h:17` sizes that merged buffer at
`PIANO_BOOT_ARGS_SIZE 4096` (line, a space, the tail, NUL), and `:129` says `kern.bootargs` deliberately keeps its
`BOOT_LINE_LENGTH` answer because userland reads it into fixed buffers. `tooling/adt/boot_args.py`'s own header says the same:
"every PE_parse_boot_argn() sees both". So a byte offset in the tail is not a visibility limit, and `kern.bootargs` is not
evidence of what a kext parses.

The authoritative reading is the driver's own line, taken from the console ring at 07:40 on the installed set:

```
PianoTouch: start: piano-touch=2 ... flip 0 (none), poll 1 ms, ...
PianoTouch: orientation: flip X 0, Y 0 (piano-touch-flip; panel BOE by gpio100), position linear over the matrix
restart-failover: armed for the machdep.piano_restart_started restart ...
flip ring: piano-dpu-flip-ring=1: machdep.piano_dpu_flip_ring registered (8192 records of 32 bytes, ...)
```

So `piano-touch-flip=0` is in force and the panel is **pinned with no flip** (X 0, Y 0); `piano-restart-failover=120` is armed;
and the presented-frame ring the display work wanted is **already registered on this install** - nothing had to be built or
written for it.

## What follows from that

The touch reversals the owner reported are not an unpinned `auto` guessing at the panel: the installed set pins flip=0. If Y
is reversed on the glass, the change is `piano-touch-flip=2` in the same ADT property, and the merge means it will take effect
- no reordering of the tail and no clip to fight. `tooling/native/touch-presence-check.ps1` now reports
`flip=0 (ADT tail at 1062 of 1101) effective=0` and grades `-ExpectFlip` against the in-force value (verified: exit 0 at
`-ExpectFlip 0`, exit 3 at `-ExpectFlip 2`); it dropped the clip logic it had for twenty minutes.

## The first real numbers off the ring, and what they do not yet show

`tooling/native/gop-flip-ring` (2f0821cc) read the installed ring: 2853 records, `latch_us` p50 5131 / p99 8281 / max 14404 us,
`work_us` p50 200 / p99 2493, `frame_after - frame_before` mean 0.07 (the latch lands in the same hardware frame). With the
clip **paused** (`?pause=9000`, what `fullscreen-leg.ps1` passes so gop-shot can grab a frame) the six toggles showed a median
100 ms between presents - but an idle desktop with no harness at all latches a new surface at the same ~11/s (2299 records in
2120 s), so that 100 ms is the background present rate, not a transition stall. Measuring the transition needs the clip
playing; the follow-up run without `pause=` never started the harness (`grep: /tmp/fs.log: No such file or directory`) and is
the first thing to redo, with the harness launched through `launchctl asuser 501 launchctl submit` and its own log file
separate from launchctl's `-o` (two writers at two offsets is why the earlier `fs.log` lost its tail).
