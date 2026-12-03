# 2026-12-04 01:16 measured on the installed set: flip mode takes 2 of every 3 vsyncs, copy mode is half again slower

The cadence row of `logs/ul95fixacc2-acceptance.md` is the one FAIL left after the chain went green: the probe's
window animates and the glass gets 79.79 Hz while WindowServer sits at 1.3 % CPU. To find out whether the flip path
or the compositor owns that number, `tooling/native/cadence-ladder.ps1` runs the same probe under each live
`machdep` setting and counts what the DPU accepted over the same window (`clean: shown`) next to what the client's
own display-link target timestamps say. Nothing is reflashed; the last stage restores the installed values.

| stage | at the glass | client display-link | backing surfaces | WindowServer CPU |
|---|---|---|---|---|
| S1 as installed (flip) | 4635 in 65.9 s = 70.31 Hz | 72.85 Hz (4371 submitted, 4371 GPU-complete, 0 errors) | 3 | 0.6 % -> 65.2 % |
| S2 `native_gop_flip_lossless=0` (copy) | counter blind: a copy is not a presentation | 34.95 Hz (2096 submitted) | 6 | 4.0 % -> 27.0 % |
| S3 restored (flip) | 4871 in 66 s = 73.86 Hz | 76.8 Hz (4608 submitted) | 3 | 3.8 % -> 55.6 % |

Two things fall out. The copy path is not a fallback for smoothness - under the same probe it runs at half the flip
path's rate, so the flicker work cannot trade frames for safety by switching to copies. And the number is a *ratio*:
the 60 s capture in `logs/ft-ul95fixacc2.json` holds 4789 callbacks where the panel offered 7200 vsyncs, and the
gaps repeat on a five-callback, 50 ms pattern

    8.3  8.3  14.1  19.2  (repeat)          mean 12.53 ms = 79.8 Hz

so the pipeline is not "consistently one frame late", it is taking two of every three vsyncs and occasionally
skipping two. A swap path that programs its flush and then blocks in `DpuFlip`'s `waitLatch()` before the job can
complete (`package/PianoDpu/DpuFlip.cpp:382-389`, `DpuFlip.h:357`, `native-gop-display-defer=2`) produces exactly
that shape: a flush that misses the imminent vsync waits a full period, and the queue behind it inherits the loss.
The same late completion is what `docs/display-flip-release-period.md` blames for the pointer-drag flicker, and the
3-versus-6 backing-surface difference says WindowServer also has fewer surfaces to work with while it is flipping,
which is where a 2-of-3 ratio would also show up.

Untouched by this pass, and still needed before a code change is worth a flash: the flicker itself has to be caught
while it is on the panel (the owner is asleep; the two reports about it stopped were both taken while the panel was
showing something else), and the idle desktop - nothing animating - still scans at 120 Hz, so this is a throughput
limit under animation, not a broken panel mode. The probe's stderr also carried one line worth remembering for the
GPU work: `TU: error: NativeAdreno: BO clear early (under the retire lock), from the default`, once per run at
startup, in all three stages, with `gpu_errors = 0` in the probe's own counts.
