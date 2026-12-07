# What upstream OpenArmBoot offers piano, and what we took (2026-12-07)

The goal names two upstream repositories: the device tree [lenzhang/UniXNU-xiaomipad8pro](https://github.com/lenzhang/UniXNU-xiaomipad8pro)
and [lenzhang/openarmboot](https://github.com/lenzhang/openarmboot) for multi-OS boot. This file records what the second one
contains, how it compares with what piano already runs, and what we adopted today. Nothing from OpenArmBoot is vendored:
the pin is fetched on demand and read by tests and offline checkers.

## 1 The upstream state, measured today

| Upstream | Ref today | Against our tree |
| --- | --- | --- |
| `UniXNU-xiaomipad8pro` `main` | `1bcbbfaa` (tag `v0.2.1`) | nothing new: merged as `5ce0cad2`; PR 10 and PR 12 are already in `main`, PR 11 landed as `7f72296f` (kext descriptor) and `4c167ffd` (package licence) |
| `openarmboot` `main` | `64a5060650a0854e3c329641a9ecf997571bdab1` (`VERSION` 1.0.0-rc1, pushed 2026-12-04) | new to us, and now pinned in `unixnu.lock`; the other branch `adapt/typixdeck-cm5` is a Banana-Pi-CM5 port with nothing piano can use |
| `CrossDarwin/UniXNU_macOS` | `test_27`, last pushed 2026-12-01 | an older lineage (768/923 commits from a fork point before our pin): picked apart by point, not merged wholesale |

Licences: OpenArmBoot code, schema and reference implementations are BSD-2-Clause-Patent and its `spec/`+`docs/` are CC-BY-4.0
(`NOTICE.md`), which is the same split this repository already carries for the UniXNU components.

## 2 Layer by layer: what we already had, what we did not

| OpenArmBoot layer | piano today | verdict |
| --- | --- | --- |
| Spec 02 Profile A: SDAM `0x7100` (PPID `0x071`), flag byte `0x49`, guard byte `0x4A`, v1 frozen family plus v2 magic, requests 1..10, write-then-read-back, refuse foreign bytes | `firmware/selector/bootflag.h`, `selector.c:324-340`, and the sealed reader `out/selector/selector-ul145.bin` on `boot_a` | same wire contract, independently written; now **proved** by `make -C firmware/selector parity` (section 3) |
| The 48-byte decision record, magic `PIPSWSEL` | `selector.c:287` `record()`, `firmware/bootmenu/uefi_picker_record.h:22` | same magic, same purpose |
| Spec 02 5.2/5.3: the pre-OS guard FSM on `0x4A` (`0x00 -> 0x51 -> 0x56 -> 0x58`), rollback target, `HALT_FASTBOOT` versus `HALT_SHUTDOWN`, low-battery rule | the guard is armed and cleared inside macOS (k27 0063, [boot-guard.md](boot-guard.md)) and the ESP carries **no rollback entry** | **the real gap**: we count and we restart into ABL, but nothing pre-OS picks a last-known-good payload, so a bad build waits for a person |
| Spec 03 picker, EDK II `OpenArmBootPkg` with a generic graphical picker | `firmware/bootmenu/apple_picker.c` with the Apple-style tiles, sprites and touch handling, plus the `Options -> Tools` suite in `piano_tools_logic.c` | ahead for this board: ours reads the real panel and draws the real glyphs; upstream's is generic |
| Spec 01 declarative manifest at `/EFI/OpenArmBoot/armboot.toml`, legacy `/EFI/UniXNU/unixnu.toml` recognised read-only | we write `/EFI/UniXNU/unixnu.toml` with `version`, `[boot]`, `[kits]`, `[[entry]]` (`type = "xnu"` with `path`/`initrd`/`args`, `type = "action"` with `action`) from `build-k273-esp.py` | close, with two hard divergences (section 4) and a set of v1.0 keys we do not write |
| Spec 04 `armbootctl` CLI: `status`/`list`/`next`/`default`/`clear-next`/`reset`/`health-confirm`/`guard-status`/`validate`, `--json`, `--dry-run`, exit codes 0..5 | the boot flag is written by the `piano-power-settings` daemon (root-only `machdep.piano_bootflag`, gated on `piano-bootflag-write=1`), driven from `PianoMonitor.app` Restart into, the System Settings pane, the FD menu and `tooling/persist/maint-session.py` on the PC | our surface is richer in places (it knows the kext's refusals) but has no spec-shaped CLI: no `--json`, no shared exit codes, so upstream's own TUI and the macOS Startup Disk panel cannot drive us |
| `apps/macos-startup-disk` (SwiftUI) and `tools/startup_disk_tui.py` | `PianoMonitor.app` plus the in-FD menu | an alternative for the in-device leg of the switch acceptance, not a replacement for anything |
| `tools/armboot_validate.py` + `schema/armboot.v1.schema.json`, `tools/bootctl_sim.py`, `tests/e2e/test_e2e_lifecycle.py` | our own host suites | usable as extra host gates; they need no tablet (section 5) |

## 3 Adopted today

1. **The pin.** `[pin."openarmboot"]` in `unixnu.lock` at `64a50606`; materialise with
   `python3 scripts/fetch-pins.py --only openarmboot` (it lands under `$UNIXNU_RESEARCH/openarmboot`).
2. **Parity test.** `firmware/selector/test/test-openarmboot-parity.c` compiles our header and the published one in the same
   translation unit and compares them byte for byte: ownership, decode and all ten writer requests over the whole 0..255 space,
   the stored form of every (ONCE, DEFAULT) pair, and the selector decision for 64 input combinations against the 33 sampled
   bytes. Run `make -C firmware/selector parity` on a build host; it is deliberately outside `make test`, because the pin is a
   fetched checkout and the selector must build offline.
3. **A spec checker for our own manifest.** `tooling/openarmboot/spec-check.py RECORD.json` reads the manifest out of an ESP
   build record (or a `.toml`) and prints PASS/GAP/FAIL per rule, then runs upstream's validator when the pin is present:

   ```
   python3 tooling/openarmboot/spec-check.py out/persistent/ul141-gpuview.json
   summary: 2 FAIL, 9 GAP, 10 PASS  (ul141-gpuview.json: unixnu_toml)
   upstream validator: exit 1: [INVALID] ... entries=9, default=macos, backend=uefi-nvram
     x ERROR: $.entry[4].action: value 'android-default' not in allowed enum [...]
     x ERROR: $.entry[5].action: value 'macos-default' not in allowed enum [...]
   ```

   Our own checker and upstream's schema agree on exactly those two errors, which is the useful result: it is the whole list of
   places where a spec-conforming reader would refuse piano's ESP.
4. **A dead link fixed**: [boot-flag.md](boot-flag.md) pointed at `firmware/selector/bootguard_sdam.h`, a file no revision of
   this repository ever had; the guard cell's macOS side is `package/include/PianoBootGuardSdam.h`.

## 4 The two divergences, stated plainly

- `android-default` and `macos-default` are entry actions in our manifest. Spec 02 3.2 treats a persistent default as a *writer
  request* (`default-android = 4`, `default-macos = 5`) and limits manifest actions to
  `android, tools, shutdown, reset, fastboot`. Either the actions move behind a request-shaped spelling that a conforming reader
  can map, or our loader stays the only reader and we say so. This is a change to what the loader parses, so it waits for a
  window where a boot-line failure is cheap.
- The v1.0 keys we do not write: `[device]`, `[control]` (backend `sdam-v2` with PPID `0x071` and offsets `0x49`/`0x4A`),
  `[boot] guard_timeout_sec` / `guard_max_fails` / `low_battery_mv` / `picker_mode`, and per-entry
  `role` / `persistent` / `guard` / `health_milestone` / `rollback_id`. They are the difference between a manifest our loader
  happens to read and a manifest a third-party panel can act on.

## 5 Adoption queue, ranked by what it does for unattended boots

1. **A rollback entry and the pre-OS guard FSM** (Spec 02 5.3 plus its safety invariants: write `0x58` so the next manual
   power-on is not locked out, verify the rollback payload exists and is non-empty before choosing it, and shut down rather than
   park in fastboot below `low_battery_mv`). This is the item that turns a bad build into a self-healing boot with nobody at the
   tablet, which is the whole point of the unattended plan. It needs a sealed last-known-good payload on the ESP, a step in the
   selector that reads `0x4A`, and a guard scope that matches Spec 02 5.1 (RAM and maintenance entries never guarded).
2. **A spec-shaped CLI** for the switcher, so exit code 3 means a policy refusal, 4 a closed write gate, 5 a read-back mismatch,
   and `--json`/`--dry-run` behave as Spec 04 2.3 and Spec 06 4.1 describe. Then `tools/startup_disk_tui.py`, and later the
   SwiftUI Startup Disk panel, can drive piano's switcher unmodified, which gives the in-device leg of the switch acceptance a
   published contract instead of a private one.
3. **Emit the standard path** `/EFI/OpenArmBoot/armboot.toml` next to the legacy one, with `[control]` filled in, once (1) and (2)
   make the extra keys mean something.
4. **Upstream's lifecycle simulation** (`tools/bootctl_sim.py`, `tests/e2e/test_e2e_lifecycle.py`) as an extra host gate for the
   switch sequence, since it needs no tablet.

## 6 Reproducibility notes found on the way

- The 27.3 root input triple (`out/inputs/k273/root/root.json`, its `scratch-data.img` and `kernel.macho.trustcache`) is no longer
  on `mac-lan`: `upstream-tip/out/inputs` was cleared to free space, and only `out/inputs/k273/26C5035r` plus
  `out/inputs/k273/kc/kc273-mac17j.bin` survived (in `~/Codex/dp2-main`). `make-root-image.sh` can remake them, but it wants
  `make-systemos.sh` output and the decrypted `141-22233-021.dmg`, so a clean host currently cannot rebuild the 27.3 line's
  collection without refetching. `tooling/repro/check-host.sh` reports this as a GAP and should keep doing so.
- `out/inputs/piano-boot.dtb` was missing on the build host as well. It is a pinned 147,436-byte file
  (`50636effb5f54306ec0ab9a3061cd163d7f003d8797e04585a33205918856840`, `tooling/repro/pins.json` `boot_dtb`) and the Windows copy
  matched, so it was copied back rather than remade; `tooling/repro/boot-dtb.py` can regenerate it from the pinned Ubuntu
  maintenance image.
- A control rebuild of the installed collection (same kernel `kernel-k273-0089-s0001-native.macho`, same kext list, before the
  `AppleKeyStoreState` descriptor was added) is running on `mac-lan:~/Codex/upstream-tip` as `logs/ul150-kc-control.log`; its
  result, byte-compared with the installed `17cae9e20a1db5c7c51f697e2d1deb31915bbf446626c33c8017f22b93bff126`, goes in
  [ARTIFACTS.md](../artifacts/ARTIFACTS.md).
