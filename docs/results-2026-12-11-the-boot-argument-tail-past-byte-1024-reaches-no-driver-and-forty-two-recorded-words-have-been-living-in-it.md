# 2026-12-11 - the boot-argument tail past byte 1024 reaches no driver, and forty-two recorded words have been living in it

Found while grading `ul229-defer0`, whose only change from the installed set was one added word
`native-gop-display-defer=0`. The board booted it, the round reported `live args: MATCH`, and the driver still reported its
default:

```
256 swaps completed once the copy thread was done (native-gop-display-defer=2), mean 22256 us max 32514 us
```

`kern.bootargs` on that boot is 1016 bytes. The record's loader line is 793 of them and the ADT contributes 222 more;
everything the kernel did not fit is simply absent, and the absent words are a contiguous suffix of the ADT tail - the copy
stopped before `piano-thermal-adc=1`, which would have taken it to 1036. Grading the record against the live line word by
word, 43 of the 56 tail words of this image reach no driver:

```
piano-thermal-adc=1 piano-wifi=8 piano-wifi-iova=1 piano-video=6 piano-video-vt=1 piano-usb-hid=1
piano-keyboard-gestures=1 piano-wifi-clientwait=120000 piano-bootflag-write=1 piano-dpu=2 piano-dpu-flip=4
native-gop-display-flip-lossless=1 piano-power-ps=1 piano-pon-history=1 piano-wifi-l8status=600000
native-gop-display-shot=1 piano-dpu-snapshot=1 piano-thermal-adc-s=5 piano-audio=9 piano-dpu-modes=120
piano-dpu-clean-skip=1 piano-touch-khz=19200 piano-touch-reread=1 piano-gpu-user-vm=1 piano-gpu-pool=1280
piano-touch-flip=2 piano-touch-display=0 piano-backlight=3 piano-touch-mode=1 piano-touch-raw=2 piano-dpu-cadence=10
piano-gpu-hold=1 native-gop-display-hz=120 piano-audio-guard-recover=3 piano-panic-reset-ms=1500
piano-wifi-native-boot=0 piano-wifi-dma=64 piano-gpu-gl=0 native-gop-display-120=1 piano-wifi-haltwatch=1
piano-halt-trace=1 piano-restart-failover=120 native-gop-display-defer=0
```

The board still runs DPU flips, touch, audio, wifi, the snapshot sysctl and 120 Hz, because each of those words states a
value the driver already defaults to. That coincidence is what kept this invisible: nothing in a round fails when an
argument is missing, and `docs/boot-args-length.md:51` promises "up to 4095 merged bytes" through the k27 0066 tail, which
the running kernel does not deliver past its own copy's limit.

## What it costs

Any `--arg` that lands past the cap is a no-op dressed as an experiment. `ul228-vblrun` (2026-12-11 06:21) was exactly
that: its record added `native-gop-display-vbl=1` into the same tail, the word never arrived, and the "one word A/B"
compared two functionally identical images. `docs/results-2026-12-11-the-stopped-tick-really-was-the-30-hz-cap-and-freeing-it-collapses-presentation-to-three-a-second.md`
is void not because the prediction failed but because the treatment was never applied - which is also why the same image
measured 119.90 Hz at the client on one boot and 22.18 Hz on another with no argument in between.

## What changed

`tooling/k273/live-args-match.py` now grades the whole record against the live arguments instead of only its loader-line
prefix: it prints the `TRUNCATED` line naming every tail word that reached no driver, and exits 3 (a failure the round
logs) when a word in the record's own `arg_edits.add` is among them. Verified against the two records of this boot:
ul229-defer0 exits 3 with `MISSING: the board is not running words this record added: native-gop-display-defer=0`, and
ul227-fencewhy exits 0 with 42 truncated words reported.

## What follows, in order

1. A boot argument is not a usable experiment channel on this board until the merged line is short enough for the kernel's
   copy. New driver behaviour that needs an A/B therefore gets a runtime sysctl, which is what most of these drivers
   already do (`machdep.piano_dpu_idle_hz` and friends).
2. Do not treat any earlier A/B whose treatment was a tail word as evidence. The list of suspects is every `--arg` in
   `out/persistent/ul*.json` that is not among the first 1024 bytes of the live line.
3. `docs/boot-args-length.md` needs the cap recorded where it promises 4095 merged bytes.
