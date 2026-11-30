# Recovery assets on this machine, hashed 2026-11-30

Before the remaining write cycles (the second switch round and the hard reset in the middle of a write) every asset the
rollback path needs was hashed here and compared against the records in the repository. Nothing was read from the tablet.

| asset | where | SHA-256 | compared against |
| --- | --- | --- | --- |
| HyperOS 3.0.309 `boot_a` (100,663,296 B) | `out/backup-20261125/boot_a.img` | `7c444a2d6aa930cd79e2d48c569f6c891fbaff054c63fc85c3a57fb61c660ac2` | the Android boot image the switch chain writes back |
| `boot_b` / `init_boot_a` / `vendor_boot_a` / `vbmeta_a` | `out/backup-20261125/` | `ec345e82…` / `56197797…` / `7f766f1d…` / `84877c31…` | the slot-A pair, same set as the boot row |
| candidate GPT pair, the table on this tablet since 2026-11-21 | `out/maintenance-gpt/verified-trial-inputs/candidate/` | head `12710135635beee2a5de1dd910924a3d2d26e09a6f368c191b879fd6b41a499b`, tail `9acf222558a6766c4f1fcd09509a41cfd5be10d53f34a2a0f84a8cfe0a18c2f5` | `CANDIDATE_GPT_PRIMARY_SHA256` and `CANDIDATE_GPT_BACKUP_SHA256` in `tooling/persist/common.py` |
| stock HyperOS GPT pair | `out/rollback-3.0.309-gpt/stock-gpt-head.bin`, `stock-gpt-tail.bin` | head `9c096761ee7b9c12c1a5c3ef3f100bc27abccbbafb798a141aa4320eb81af25d`, tail `f8b53b4538913ccf2ac385d8bd87eb8ad689aa3f439222480a95d05c625ca4fe` | recorded here for the first time: no file in the repository carries these two digests |
| the installed ESP | mac-lan `~/Codex/piano-esp/out/persistent/ul39-120.img`, 1 GiB | `d5fa97b2e277eb71bab434074298cf9e4e2e90f29cc214851ad8a495bfdc5f99` | the `ul39-120` row in `artifacts/ARTIFACTS.md`, equal |
| the 27.3 root image (shim line) | mac-lan `~/Codex/upstream-tip/out/root-shim/root.img`, 21,100,494,848 B | `9e4ef50579b3ee5d443431d76434360ee9b0b02e8dbe443d3422e98532a78356` | the `out/root-shim` row in `artifacts/ARTIFACTS.md`, equal, and HANDOFF records the same digest read back off the whole partition, so this copy is the installed root |

So the rollback set for the writes still ahead is complete and verified here: Android's `boot_a` to write back, this
tablet's own GPT pair, the installed ESP, and the root image whose digest also matches the whole-partition readback.
This unit does not need the reference machine's `CRITICAL-BACKUP`: that directory holds the *reference* unit's
`new-primary.bin` (`90a9d3bb…`) and `gpt-head.bin` (`8c3ab20f…`), neither of which is this tablet's table; the three
tests that build a fake tablet from it are skipped with that reason until `PIANO_CRITICAL_BACKUP` points at a copy.

Space on the build Mac is the other limit: `/System/Volumes/Data` reports 181 GiB used and 24 GiB free, with about fifteen
1 GiB ESP images and one 19.6 GiB root image under `~/Codex`. The next root-image build needs room for a second one.
