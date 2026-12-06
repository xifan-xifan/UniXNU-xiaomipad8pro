# 2026-12-07 — what the v0.2.0-dp2 pins actually reproduce on a clean host

Host-side only: no tablet command, no device I/O. Two of the three dp2 build paths stop at pinned bases that the shipped
patch series does not fit; the third (the 27.3 kernel relink) stops one step earlier. Each claim below is the command that
produced it, so the next pass does not have to rediscover it.

## Reproduced first

- `scripts/fetch-pins.py` materialised every public pin on the Mac (`~/Codex/dp2-main/unixnu-research`): 28 pins present, the
  run exits 0, and the earlier failures were GitHub throttling (`Operation too slow`, `Failed to connect … port 443`), not access.
- `tooling/repro/fetch-ipsw.py` ended with `PASS: every pinned Apple input is present and equal to its pin`: the 27.3 OS window
  `141-22233-021.dmg` (14 493 417 472 B, sha256 `40d8282e…`) and the KC base `kc273-mac17j.bin` (124 518 400 B, `d1003b51…`).
- `tooling/ci/k27-kernel.sh … kernel` finished against the existing tree and hashed `kernel-k27-native.macho`
  (`1eb8966dfcd2fcce…`), and rebuilt `kernel-k27-0066-native.macho` in that tree at 02:24.

## The pianoPkg half of the FD (fixed, `9fc0c325`)

See [the same-day porting note](results-2026-12-07-the-pianopkg-series-meets-the-pinned-piano-uefi.md). After that commit
`tooling/firmware/setup-mu.sh` gets past `firmware/patches/*.patch`; the failure moved to the UniXNU half below.

## The UniXNU half of the FD: the pinned revision predates the shipped series

On a clean worktree at `UniXNU = d830d23b`, applying `firmware/patches/unixnu/*.patch` in order:

```
0001 … 0004   APPLIED            (0004 is ours and it applies)
0010  FAIL  package/UniXNUPkg/Library/UniXNULib/Internal.h:533
0011  FAIL  package/UniXNUPkg/Library/UniXNULib/Config.c:1422   (cascade)
0012  FAIL  package/UniXNUPkg/Library/UniXNULib/PianoBootGuard.c: No such file or directory (cascade)
```

`0010` names its pre-image: `index 5224243..9ee1f9d` for `Internal.h`. A full clone of `UniXNU/UniXNU` (1839 commits, all refs,
`D:\Temp\unx-full`) has no object `5224243`, and `git log -m --all --raw` over that path never produced it; `main` tip
`f383c9f` rejects even `0001` (its `Internal.h` hunk is at line 54 there), and `feat/macos` `2bbb39d` rejects `0010` at
`Internal.h:54` as well. The dp2 UniXNU patches are therefore authored against a revision that is not in the public
repository's history, and `firmware/patches/unixnu/0010-0012` cannot be applied from public pins. The question for upstream is
exactly this: which `UniXNU` commit does the dp2 reference build (`w49-r5u9d`) apply `0010-0012` onto.

## The 27.3 kernel relink: the k27 baseline is the missing input, not the Apple source

`K27_TREE_TOP=0066 tooling/k273/prepare-k27-tree.sh 0066` clones `$PIANO_K27_TREE` into `out/k273/k27-tree` and then stops at
`0067-k27-cs-native4k-…: does not apply … no kernel without it`. The reason is not an offset: `~/Codex/k27-tree/out/k27/xnu`
already carries a pre-dp2 form of that work (`cs_native4k_prepare` in `bsd/kern/ubc_subr.c` at line 5876, no
`bsd/kern/cs_native4k_policy.h`), while dp2's `0067` re-cuts the same work around a new header. Reversing the two earlier
public forms of `0067` (`c12cd856`, `bd9b0379`) does not clean the tree either, so the tree is a third variant, and the honest
fix is a baseline rebuilt from the tree's own series.

The baseline rebuild needs the k27 tree's `patches/xnu-12377` (40 patches) on clean Apple source. That was staged:
`apple-oss-distributions/xnu` tag `xnu-12377.121.6` = `ac9718fb1af618d5ce8678d0dc6e8a58f252216f` (the same commit
`REPRODUCIBILITY.md` verified), archived to 92 MB and copied to the Mac (`/tmp/xnu-12377.tar`, tree at `~/Codex/k27-tree-dp2`,
with `kdk-notb` and `out/x12377` reused from the old tree instead of re-fetching Apple's KDK). It does not take the series:
`0001-their-21-patches.patch` (`[PATCH 01/40]`) fails on that source at `bsd/sys/make_symbol_aliasing.sh:34` and
`config/MASTER:328`, with and without `am -3`. So the k27 tree's own baseline is a different Apple revision than the tag its CI
table names, and that is the input still missing for a dp2 kernel: the tree's `patches/xnu-12377` base, not the 27.3 image set.

## Assets found or re-made on this host

- `~/Codex/dp2-main/unixnu-research/k27-tree` is the pinned entry tree (`tree 544f9468b660`) with `patches/xnu-12377` 0001-0054.
- Local Apple snapshots that predate the disk cleanup are on the Windows box: `D:\Temp\DroidVM-replay-524d27bf\base\xnu-ac9718f…`,
  `D:\Temp\k27-reconstruct-20261119-d\xnu-ac9718f…`.
- dp2-main now runs on branch `dp2-line` (the fork's `main`); the Mac's long-lived local `main` holds nothing the fork lacks
  (`git log fork/main..main` is two touch commits that exist on `dp2-line` as `9caa0866` and `15143ece`).
- `tooling/kernel/xnu.json`, which `tooling/kernel/k27-source.py` reads, is absent from the repository, and `unixnu.lock` has no
  `[pin."xnu"]`; the `K27_BUILD_ROOT` path in `tooling/kernel/build-kernel.py` therefore cannot run for anyone but the author.
  Exporting `PIANO_K27_TREE` avoids that path entirely, which is what `~/.config/piano/env` alone does not do (it assigns without
  exporting, and the dispatch in `tooling/k273/prepare-k27-tree.sh` reads the exported value).

## Measured at 03:0x — how far the dp2 kernel series gets on the tree we already have

Three probes, each on a copy-on-write clone of `~/Codex/k27-tree` so the source tree stayed untouched
(`/Users/zhangqi/Codex/k27-probe{,2,3}`, logs `/tmp/series-probe{,2,3}.log`). Each step tries
`git apply --reverse --check` first, so a patch our tree already carries is reported `ALREADY` rather than double-applied.

| Probe | Series | Result |
|---|---|---|
| above the tree top | `patches/k273` + `patches/k27` 0067-0129 | 43 in, 10 fail: 0081, 0083, 0085, 0086 restart-word, 0086 sleep-rpmh, 0087 panic-reset, 0087 sleep-rpmh, 0088 sleep-sched, 0097 persistent-halt-trace, 0098 previous-console-tail |
| below the tree top | `patches/k27` up to 0066 | 6 already present, 3 applied, 6 fail: 0053, 0055, 0060, 0061, 0062, 0063 |
| repair attempt | whole series, reverse-applying the historic revision our tree actually holds before re-applying the current one | `PORTED 0`, `UNPORTED 27`: no historic revision of those files reverse-applies, and after the first failure the rest cascade |

What this settles: the tree is a third variant on sixteen patches (six below the top, ten above), and no older committed form of
them reverse-applies, so patch-by-patch reconciliation is not the way. The kernel line needs the clean base, and that base is
itself a pinned input the repository does not ship: `tooling/repro/k27-baseline-patches.json` (the manifest
`inputs.baseline_pin()` reads for the ordered 0001-0049 series and its `upstream_commit`) is absent, alongside
`tooling/kernel/xnu.json` and `[pin."xnu"]`. With those three, `tooling/kernel/build-kernel.py` can materialise the source,
`patch_plan()` can order the series, and the dp2 kernel stops depending on any author-side checkout.

Still open on the clean base, running as `/tmp/base_reject.sh` (log `/tmp/base-reject.log`): how many hunks of the pinned entry
tree's `patches/xnu-12377` 0001-0054 the verified Apple `xnu-12377.121.6` source actually needs, patch by patch. Its first
failure is `0001-their-21-patches` at `bsd/sys/make_symbol_aliasing.sh:34` and `config/MASTER:328`.