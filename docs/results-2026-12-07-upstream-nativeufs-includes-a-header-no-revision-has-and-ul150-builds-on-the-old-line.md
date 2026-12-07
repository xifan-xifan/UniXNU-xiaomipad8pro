# Upstream's `NativeUfs` includes a header no revision has, so ul150 builds on the lineage the installed line came from (2026-12-07)

## 1 What was asked and what the control said

The next round needs the installed 27.3 kernel collection with one extra kext (`com.unixnu.driver.AppleKeyStoreState`, the
software key store that opens the widget gate). Before adding anything, the control question was whether this host can
rebuild the collection that is on the tablet at all.

- The control ran on `mac-lan:~/Codex/upstream-tip` at its then-HEAD `d4ffa252`, the tree that built the installed line:
  `PIANO_KC_ONLY=1 K273_ROOT=k27 bash tooling/k273/build-k273-image.sh` (`logs/ul150-kc-control.log`).
- Result: **`17cae9e20a1db5c7c51f697e2d1deb31915bbf446626c33c8017f22b93bff126`, byte for byte the installed collection**
  (`out/persistent/ul141-gpuview.json: inputs.kc`, `installed.json`). Same size 115,130,368, same 29 native kexts.
- Two inputs had to be restored first, and their absence is itself a finding:
  - `out/inputs/piano-boot.dtb` was gone from the build host; the Windows copy matched the pin
    (`tooling/repro/pins.json: boot_dtb` = `50636effb5f54306ec0ab9a3061cd163d7f003d8797e04585a33205918856840`, 147,436 bytes)
    and was copied back. `tooling/repro/boot-dtb.py` can also remake it from the pinned Ubuntu maintenance image.
  - `upstream-tip/out/inputs` had been cleared to free space. What survives is `~/Codex/dp2-main/out/inputs` (the IPSW
    members `26C5035r` and `kc/kc273-mac17j.bin`), now symlinked in. The 27.3 root triple
    (`out/inputs/k273/root/{root.json,scratch-data.img,kernel.macho.trustcache}`) is **not** on either machine;
    `make-root-image.sh` could remake it but wants `make-systemos.sh` output and the decrypted `141-22233-021.dmg`.
    Running the control with `K273_ROOT=k27` (the 27.0.1 root's volume UUIDs) reproduced the installed collection anyway,
    which settles the open question: the collection does not depend on the root triple, so a missing root input does not
    block a kernel-collection rebuild.

## 2 Why `main` cannot build the collection, and why that is upstream's bug

Fast-forwarding the build tree to `main` (`0b329967`) made the very next build stop with

```
package/NativeUfs/NativeUfs.cpp:64:10: fatal error: 'StoreWindow.h' file not found
```

The include came in with upstream `ed84c31f` "NativeUfs: completion by the controller's interrupt, native-ufs-irq=1
(default off)" (2026-11-29), which reached us through the lineage merge `dda76f3a` (upstream `223b22cc`, v0.2.0-dp2).
`StoreWindow.h` exists in no revision of either repository:

- `git cat-file -e upstream/main:package/NativeUfs/StoreWindow.h` fails, and `upstream/main`'s own `NativeUfs.cpp` has the
  same `#include`;
- `git log --all -- '*StoreWindow*'` finds nothing, and the file is absent from every tree on `mac-lan` and on Windows;
- five files use the class: `package/NativeUfs/NativeUfs.cpp`, `package/NativeUfs/RootCommands.h`,
  `package/NativeUfs/tests/LargeStore.cpp`, `package/NativeUfs/tests/obsolete/StartupDiskEsp.cpp` and
  `package/NativeRamBlock/tests/writeback_barrier_model_host.cpp`, through `StoreWindow{first, blocks}.contains(rel, count)`,
  `StoreWindow::canOpen(mode)` and `StoreWindow::canWrite(mode)`.

We are not writing that header ourselves. `StoreWindow::canWrite` is the gate that decides whether the driver may write the
owner's Data store at all (the pre-Ul round measured what a wrong write costs), and the pre-merge lineage gated it inline in
`NativeUfs.cpp` instead. Recreating a storage-write policy from five call sites is not a reconstruction, it is a new driver
decision, and it is the author's to make or to publish.

## 3 The decision for ul150

Build on the lineage the installed line came from, and move exactly one thing across:

- branch `codex/ul150-lineage` = `d4ffa252` (the tree whose control build reproduced `17cae9e2…`) plus
  `6a770218 keystore: take the AppleKeyStoreState package, its descriptor and its kext-list row from main 0b329967`
  (`package/AppleKeyStoreState/`, `tooling/k27/kext/AppleKeyStoreState.json`, and the `configs/k27-native-kexts.txt` row
  verbatim from main). The branch is pushed to the fork; the ESP set, the install and the acceptance round run from it.
- Nothing else crosses the lineage boundary in this round. The kext-name sets of the two kext lists differ only by
  `AppleKeyStoreState`, so the collection gains exactly that kext and no other variable moves.
- What that costs: main's upstream `NativeUfs` interrupt work, and everything else that arrived with v0.2.x, stay out of the
  installed line until `StoreWindow.h` turns up. The upstream "rebuildable v0.2.0-dp2" claim does not cover a
  kernel-collection build from this source.

## 4 Two gate facts on the way

- `0b329967` fixed a stale row in `tooling/k27/args-governed-defaults.txt`: the governed default `piano-thermal-adc-s`
  pointed at `PianoThermalAdc.cpp:472` while the reader has moved to `:490`, outside the eight-line tolerance, so every
  collection build from main died before a single kext was compiled.
- Known red, deliberately not touched: `scripts/ci/test-repo-manifests.py::test_patches` refuses duplicated patch prefixes,
  and `patches/k27/` has six pairs (0083, 0085, 0086, 0087, 0088, 0089) because the k27 series and the piano series were
  merged into one directory. Renumbering either series would break the recorded `k27 00NN` revision chain that every
  [ARTIFACTS.md](../artifacts/ARTIFACTS.md) row and every `kernel-k273-00NN-s0001` name depends on. This needs a decision
  (which series moves, and how the history keeps pointing at the right patch), not a rename by whoever is nearest.
