# The installed set does register `machdep.native_gop_fence_deadline`, so the choppiness has a runtime arm and I had it backwards

An earlier note in `TASK.md` today concluded that the 120 Hz fence control could not be run as a runtime A/B on the installed
set, because the boot line carries no `native-gop-display-gpu-fence` and so fences were read as off and the OID as never
registered. That is wrong, and the reason it is wrong is worth recording, because the inference looked reasonable: the boot
line was read out of `out/adt/piano-k27-ul96identity.adt` with a grep, which returned three `native-gop-display-*` words and no
`piano-dpu` words at all - but `piano-dpu=2 piano-dpu-flip=4` is in the boot line (every captured boot prints it), so the grep
was reading a place that does not hold the whole line, and its silence proved nothing.

Three things settle it:

* `package/NativeGopDisplay/NativeGopDisplay.cpp:920` reads `native-gop-display-gpu-fence` into `unsigned gpuFence = 1`, so a
  line without the word means fences **on**;
* `gopfence::deadlineControlAvailable` (`package/NativeGopDisplay/GopFence.h:10`) asks for mode 120, published 120, flip mode
  and fences, and the unit's own boot prints both halves of that: `piano-dpu=2 piano-dpu-flip=4`, `flip mode
  (native-gop-display-flip)`, and `120 Hz GPU fence poll: machdep.native_gop_fence_deadline=0 (root writes 0/1)` - the last
  line is printed only from the registration path (`NativeGopDisplay.cpp:1162-1174`), and it appears in captured boots
  (`logs/ul42-dv4-com.log`, `logs/ul42-first-boot-com.log`, `logs/touch-reboot-cold.log`);
* `docs/drivers/native-gop-display.md:87` documents the OID as a root runtime control with the period line reporting polling
  time per setting.

## The arm that follows from it

`tooling/native/fullscreen-leg.ps1 -FenceAB` runs the same fullscreen churn twice, `machdep.native_gop_fence_deadline` 0
(legacy sleep) then 1 (system-critical sleep of up to 1 ms, no requested leeway), and prints each arm's own `animation:` line
next to the value the kernel read back. It refuses rather than measures: a boot whose OID is missing, or whose sysctl does not
read back the value written, prints `fence arm refused` and exits, and the acceptance row then reads missing instead of
evidence - the same rule that an arm which never landed is one measurement twice. Each arm puts the previous value back.
`daily-checks.ps1 -FenceAB` runs it inside the fullscreen block, under the same quiet-hours gate as the churn it repeats, and
`overnight-suite.ps1` asks for it beside `-GlassAB` and `-Backdrop`. `tooling/native/tests/test-fence-arm.ps1` pins the shared
strings, the refusals, the put-back, and the table row; `test-checklist-wired.ps1` catches a switch the suite forgets to ask
for.

Why this is worth a row at all: the measured shape of the choppiness is the pipeline taking two of every three vsyncs
(`docs/results-2026-12-04-the-flip-path-latches-two-thirds-of-the-vsyncs-and-the-copy-path-halves-again.md`), and the display
thread's wait on the GPU fence is the part of that loop a host can move without touching code. Which of the two waits is
costing the frame is what the pair answers on the first boot after this.

Host side: `test-fence-arm`, `test-flip-arm`, `test-glass-arm`, `test-acceptance-verdict`, `test-checklist-wired`,
`test-monitor-door` green and the python host suite `OK (skipped=28)`. Nothing has run on the panel: the unit is still parked
in the restart that stopped after the processes were killed.
