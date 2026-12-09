# 2026-12-09 - the clean k273 series stops at 0130, and the tail of the series is the reason, not the pinned base

`ul205-clean-build.sh` (top 66, non-WC) and ul206 (`PIANO_K27_GPU_TIER_WC=1`, `K27_TREE_TOP=89`, the recipe the flashed kernel came
from) end the same way: `k27 kernel: k27/0130-...patch: patch does not apply to pinned XNU`. Against a local mirror
(`--xnu-repo ~/Codex/xnu-src`) the source stage is 9 seconds, so this is now a fast loop, and the tree can be kept:
`python3 -B tooling/kernel/k27-source.py --line k273 --variant native-wc --top 89 --baseline ~/Codex/k27-baseline-49 --xnu-repo
~/Codex/xnu-src --stage /tmp/x` applies 115 of 135 entries and then refuses.

Two defects, and neither is the pin (pin `xnu` ac9718fb1af6, tree SHA verified by the driver):

1. `patches/k27/0130-...patch` is malformed: the commit message's last bullet runs into the file header, so the line reads
   `---diff --git a/osfmk/arm64/machine_routines.c b/...`. `git apply` recovers; `patch(1)`, which `apply_patch()` falls back to,
   sees no header at all. One occurrence in the whole `patches/` tree (`rg -c "^---diff" patches`), repaired here.
2. 0130's four hunks against `osfmk/arm64/machine_routines.c` are anchored on a tree that is not clean base plus series. Hunk 1 wants
   `static uint32_t piano_restart_word;` between the end of `piano_spmi_wait()` and `piano_set_restart_reason()`; in the staged tree
   those are separated by 0097's `piano-last-halt` recorder and its `STARTUP(EARLY_BOOT, ...)` (1367-1371), and the word is already
   declared at 1466 inside 0069's guard block. Hunk 2 (`return (now >> 1) == reason ? 0 : -7;`) does not match either, so the reason
   writer has moved on under it too.

That is the same finding as the 19:2x note from the other side: past the flashed kernel's 0089 tag the patches were generated on the
author's prepared tree, which carries 23 patches the series does not, so `patches/k27` after 0089 is a stack over an unpublished tree
rather than a series anyone has applied end to end. No variant or `K27_TREE_TOP` picks around it - 0130 through 0141 have to be
re-anchored onto the clean series one at a time, with the tree they conflict in front of you.

`tooling/native/k27-series-apply.py` is that loop: the same order and the same `apply_patch()` as the staging driver, one entry per
step, one commit per accepted patch, the checkout kept where it stopped, and the rejected hunk printed next to the lines the tree
actually carries. `--retry` re-applies the patch you just fixed and continues, which makes the repair a sequence of 9-second steps
instead of rebuilds. Kept tree: `~/Codex/series-0089`, stopped at 0130 with the state file naming it. Not device work: no board was
touched, and nothing was flashed.