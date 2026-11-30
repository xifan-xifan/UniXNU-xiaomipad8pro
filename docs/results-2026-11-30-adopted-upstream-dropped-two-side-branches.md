# The two adopt-upstream merges dropped two side-branch implementations and left their tests red

Found while clearing the last two red host gates (`test-root-manifest`, `test-esp-geometry`).

## Evidence

`git log --first-parent -S <symbol>` names the commit that took upstream's file over ours:

| side branch added | symbol | dropped by |
| --- | --- | --- |
| `2c5907e9` | `build_esp.esp_geometry`, `--esp-first-lba`, `--rootfs-last`, `--data-extent` | `3a753d8c` |
| `4b220360` | `common.CANDIDATE_ESP_*`, `maint.check_esp_placement`, `common.data_store_lba` | `3a753d8c` |
| `42bc3902` | `maint.bound_store(..., fresh_ok=True)` | `3a753d8c` |
| `ccfcf468` | `make-root-manifest.py --object` (layout key `entries`, version 2) | `ad2f5702` |

Both merges resolved the tool files to upstream and kept the tests, which upstream did not have, so each test now calls an
API that is not in the tree. HANDOFF 2026-11-30 13:15 read `test-esp-geometry` as "the function never existed" because
plain `git log -S` prunes the dropped side branch; `--first-parent` shows the merge instead.

## What replaces them

ESP placement comes from `PIANO_UNIT_PROFILE` (`tooling/persist/unit_profile.py`): a per-unit JSON made from that unit's own
GPT heads rebinds the ESP's first LBA and the root and Data window ends, so the store binding derives from the unit's own
`DATA_LAST`. This unit's profile is `out/unit-profile/piano-7ccdd855-shim.json`, and the rule "always pass it" is in HANDOFF.
The refusals `test-esp-geometry.py` claimed are covered by `tooling/persist/test-unit-profile.py:89-94`: an ESP of another
size, an ESP at another entry index, an ESP overlapping `linux_data`, overlapping rootfs and data, and a root image reaching
the Data reserve. That test passes. `tooling/persist/test-esp-geometry.py` is therefore removed rather than re-implemented,
and the 2026-11-24 build record in `WRITE-PLAN.md` now describes the profile.

The version 2 root manifest comes from `tooling/native/root-manifest-v2.py`, which takes the version 1 `layout.json` and
appends the `WINDOW.vroot` objects. The shipping root image is still version 1: `tooling/k273/make-root-image.sh` calls
`make-root-manifest.py` only. The VerifiedRoot line (docs/results-2026-11-26-k273-verified-root-owner-cache.md and
docs/results-2026-11-27-shim-systemos-root-assembled.md) is what uses version 2.

## Two real defects in `root-manifest-v2.py`, which was never in git

The file was untracked (`?? tooling/native/root-manifest-v2.py`) and referenced by nothing, so it had never run. It took its
arguments one slot off: with `main(sys.argv[1:])` it read `out, spec = argv[1], argv[2]` and started its option loop at
`argv[3]`, so the documented `--table TABLE=WINDOW` always hit `unknown argument`. Now `argv[0]` and `argv[1]` with the loop
at index 2. The window-name check also ran after the sort key, so a table named for a window that is not in the manifest died
with `ValueError: list.index(x): x not in list` instead of its own message; the check now runs first.

`tooling/native/test-root-manifest.py` is rewritten against the three tools the repository actually ships, and the version 2
builder is tracked with it. On mac-lan: `root manifest: all checks passed`, rc=0 - window layout and header digest under
version 1, 32 bytes per 4096-byte block from `make-vroot-tables.py`, objects after windows and 1 MiB aligned under version 2,
the version 1 compatibility manifest a rollback writes back, and five refusals.

## Still open, unrelated to this

`test-piano-policy-agent` ran past 300 s in `tooling/ci/host-tests.sh` and was killed (the CI budget is 1,500 s), and
`test-switch-pair`, `test-window-capture` and `test-persist` still read the author machine's hardcoded
`~/Downloads/XiaomiPad8Pro-Ubuntu/CRITICAL-BACKUP`; a `PIANO_CRITICAL_BACKUP` override is the next host-side item.
