# 2026-12-09 - the kernel on the tablet is not this repository's patch series: 23 of 72 k27 patches are absent

Nothing was flashed for this finding and no hardware claim is made here: it is a build-provenance audit, and it is the reason the
last two days of restart forensics kept producing evidence that contradicted the tree.

## The check

`tooling/native/k27-patch-presence.py <xnu tree>` reads every `patches/k27/0*.patch`, takes the files each one adds and the
identifiers that only that patch adds, and looks for them in a prepared tree. Run against the tree the ul202/ul203/ul204 kernels were
built from (`out/k273/k27-tree/out/k27/xnu`, prepared 2026-12-01 and then patched by cherry-picks) and against the other prepared
tree (`k27-tree-series`, 2026-12-07), the answer is identical:

    total 72: OK=48 PARTIAL=1 MISSING=23
    0080 MISSING piano_orderly_policy.h        an orderly reboot(2) under an armed boot guard sets the restart reason normal
    0097 MISSING halt_site.h, piano_halt_record.h   the persistent halt trace `piano-halt-trace=1` asks for
    0098 MISSING piano_pstore_tail.h
    0100 MISSING piano_oryon_topology.h        0101 MISSING piano_prime_idle.h
    0082 0086 0087 0088 (sleep-next, rpmh sleep, sleep-sched)   0120-0129 (memstat warn and the rest of that band)
    (0077 and 0089 are the GPU-tier-WC pair, not applied in this variant, so two of the 23 are expected.)

`piano_boot_guard_orderly` is absent from the whole built tree, and so is `piano_orderly_policy.h`, while 0132-0135's
`piano_restart_budget` is present: the tree holds a cherry-picked band, not the series.

## The device behaviour this explains

- The installed image carries `piano-halt-trace=1`, and no `piano-halt:` line has ever appeared on any console. With 0097 absent
  that is the expected reading, not evidence about where the restart stalls - and 0136's "reboot_kernel says it was reached" is in
  the same boat.
- A restart asked for from macOS parks whenever the boot guard is still armed (`armed; restart reason bootloader` at 143 s and
  151 s in `logs/ul204cr-normal-restart.log`) and heals itself once the guard has decided healthy. That is exactly 0063 alone:
  0080 is the patch that makes an orderly `reboot(2)` set the reason normal while the guard is armed.
- `docs/results-2026-12-04-both-witness-channels-close-at-shutdown-start-and-the-park-has-two-routes.md` remains correct about what
  launchd does; what it could not see is that the kernel side of the halt voice was never in the image.

Any conclusion drawn from the tablet between the tree's preparation and now about kernel-side restart, halt-trace, sleep-state or
CPU-topology behaviour has to be re-graded against a kernel that matches this repository.

## Housekeeping that was needed before a rebuild

The build Mac had 2.2 GiB free. Removed 126 superseded ESP images in `out/persistent` (kept `ul19*`/`ul20*` and the installed
`ul204-haltwatch.img`, whose SHA is recorded in `artifacts/ARTIFACTS.md`), the two stale prepared trees, and three re-downloadable
source tarballs: 39 GiB free afterwards. The legacy relink path is now gone with its trees, so ul205 is built through the standalone
recipe (`docs/ci.md` phase 3, `K27_BUILD_ROOT`); its inputs are `~/k273-inputs/kc273-mac17j.bin`, the KDK at `~/Codex/kdk` and a
27.0.1 reference kernel. `logs/ul205-clean-build.sh` is the Mac-side driver, and the new checker is the gate: it has to report
nothing missing except the WC pair before an ul205 image is staged.
