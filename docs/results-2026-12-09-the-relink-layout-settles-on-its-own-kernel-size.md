# The relink layout settles on its own kernel size

Measured on the build host 2026-12-09, kernel artefacts only - nothing in this file was run on the tablet.

The clean 27.3 train (`--line k273`, `K27_TREE_TOP=89`, `K27_SERIES_CAP=89`, `PIANO_K27_GPU_TIER_WC=1`) compiles and links,
then `tooling/kc/kc_layout.py --check-linked` rejects the linked kernel:

```
plan from the declared reference   __TEXT_EXEC 0x49d0000-0x549c000 ours 0xabc000 ok
linked kernel                      __TEXT_EXEC 0x49d0000-0x54a0000 ours 0xad0000
overlap __TEXT_EXEC / __KLD
```

`kc_layout.relink()` anchors `__TEXT_EXEC` as `__KLD - (size + GROWTH)`, and `size` comes from the *reference* kernel, so the
linker is told to start our text one segment-size below `__KLD` and our text then walks 0x14000 past it. The declared
reference (`~/Codex/k27work/out/kernel-k27-native.macho`, __TEXT_EXEC 0xabc000) is simply a smaller kernel than the one this
train produces, and Apple's own kernel inside `kc273-mac17j.bin` is smaller still (__TEXT_EXEC 0xa10000).

Planning with the kernel we just linked instead resolves it without touching the patch train:

```
__TEXT_EXEC         0x49bc000- 0x549c000 ours   0xad0000 ok
__KLD               0x549c000- 0x54a0000 ours     0x4000 ok
kc-layout: DATA_CONST_START=0xdc0000 DATA_START=0x589c000; kext __DATA from 0x5b04000
```

Relinking `kbuild-0147/k273-native-wc-0089-cap0089-noarmcpu` with that segment address file passes `--check-linked`
(`__TEXT_EXEC 0x49bc000-0x548c000`, one page of slack before `__KLD` at `0x549c000`), so the kernel is not actually too big -
only the first plan was too small.

`tooling/kernel/build-kernel.py` now does that second pass itself: link, check, re-plan from the linked kernel, relink,
check again and fail if it still does not fit. The second layout is a function of our own segment sizes plus Apple's fixed
anchors, so it repeats: `start = __KLD - (size + GROWTH)` with the same `size` in both passes. The reference kernel remains
required - it has to be a kernel the first pass can link under - but the *final* address set no longer depends on which
smaller kernel was declared, which is what makes a clean build independent of the prepared trees that have since been
deleted. `kernel.build-record.json` records the chain as `layout_passes`.

Not verified: whether this kernel boots. No USB device on either host, so nothing was flashed.
