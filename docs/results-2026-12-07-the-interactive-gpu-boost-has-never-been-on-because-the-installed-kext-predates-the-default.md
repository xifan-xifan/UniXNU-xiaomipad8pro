# 2026-12-07 night - the interactive GPU boost has never been on: the installed kext predates the default that turns it on

This corrects the emphasis in `docs/results-2026-12-07-the-rest-of-upstream-is-the-pull-queue-and-the-metal-lane-and-only-one-item-was-takeable.md`
about why the desktop and the Bilibili transitions feel slow, and it turns that feeling into a mechanism with a fix on its way.

## What the tablet says

The running system booted 07:01:34 today (`kern.boottime sec = 1796598094`) with
`Darwin Kernel Version 27.0.0 ... zhangqi:k27-native-obj/DEVELOPMENT_ARM64_BCM2837`, and its line contains no
`piano-gpu-boost` token at all (`kern.bootargs` ends `... piano-gpu=2 piano-gpu-delay=20 piano-usb=2
piano-gpu-hang-ms=10000 piano-keyboard=2 ... piano-touch=2 ...`). Two observations follow:

- `machdep.piano_gpu_boost` reads **0**, and writing it back fails: `sysctl -w machdep.piano_gpu_boost=1` answers
  `Operation not permitted`. In `package/PianoA830/board/PianoA830.cpp:1756` that is the deliberate `EPERM` for
  `value && !gBoostArg`: the boot argument, not the sysctl, decides whether boost senders exist. `gBoostArg` comes from
  `bootArg("piano-gpu-boost", 1)` at `PianoA830.cpp:3122`, whose default has been 1 since the 2026-11-24 line, and the line
  does not set the argument - so the kext that is actually installed still defaults it to **0**.
- At rest that looks normal rather than broken: over 15 s the counters did not move at all (`busy_us 631529075`,
  `submits 222129` at both samples) and `machdep.piano_gpu_state` reads `lvl=2 mhz=222 cap=13 cap_mhz=1050 why=demand
  want=2 bind=skinband skin_ok=1`. There is no work, so a 222 MHz idle vote is correct, and the ceiling is 1050 MHz with the
  skin band satisfied. The thing that is missing is what happens *when input arrives*: the DCVS's wake boost (first
  submission after idle, at least 525 MHz for 50 ms) and touch boost (at least 525 MHz until 300 ms after the last touch)
  documented in `package/PianoA830/adreno830/A830Dcvs.h:24` are gated by `gpuBoost()`, which returns
  `kIOReturnUnsupported` while `gBoostArg` is 0 - the senders stop asking for the whole boot.

So every interactive frame on this tablet has been rendered on the idle governor level, with a 1050 MHz ceiling that nothing
asks to use. That is the shape of the complaints: dragging and full-screen transitions sluggish, cursor drag flickering,
the desktop fine when nothing moves. It also means the boost path is untested hardware territory: no `boost #N:` line has ever
been printed on this unit, and `machdep.piano_gpu_busy` has never shown a burst beginning above the idle level.

## Why nothing could be built to fix it, and the fix for that

`video: keep the RSC interrupt handler out of the build when the kernel has no masked attach` (`f808e02e`). Since `a63fd8de`
compiles the kexts against the kernel's real exports, `PIANO_ARMCPU_MASKED_ATTACH` is 0 for this kernel, and then the only
reference to `handle()` sits inside the masked branch - so `-Werror,-Wunused-function` stopped the whole collection at
`package/PianoA830/board/PianoRscIrq.cpp:150` (`logs/ul157-kc.log` on the desk Mac). That is why there was no ul157 image: not a
kit fetch, not the five-symbol gate, which `a63fd8de` had already answered. The function is now guarded by the same conditional
as its only call site.

## What happens next, and how it gets judged

The ul158 collection build is running on the desk Mac with the ul155 environment (`ADRENO_FIRMWARE_KIT`, `PIANO_GPU_FW`,
`K273_TREE=out/k273/k27-tree`, `PIANO_KC_ONLY=1 K273_ROOT=k27`, `LD_CLASSIC=~/bin/ld-classic`, `JOBS=8`) into
`logs/ul158-kc.log`, from `f808e02e`. The new PianoA830 turns the boost on by its own default, so no boot-argument change is
needed; if the line should carry `piano-gpu-boost=1` anyway so governance shows it, that is a one-row change in the ESP arg
builder, and it stays optional.

Judged after the flash round (`tooling/native/esp-write-round.ps1 -ESP <img> -Expect <sha> -Tag ul158`, which is marker,
`reset fastboot` over COM5, the ESP write, the captured first boot and the marker readback, with nobody touching the tablet):

1. `sysctl -n machdep.piano_gpu_boost` reads 1 and `sysctl -w` no longer answers `EPERM`.
2. `machdep.piano_gpu_state` shows a level above 2 while `piano-fs-loop` drives an animation, with `boost #N:` lines in the
   console and `submits`/`bursts` moving between samples - the same sample pair that was frozen today.
3. The touch legs of `board-window-suite.ps1` and the fullscreen audio round still pass, so the boost is not buying smoothness
   with the faults those legs watch.
