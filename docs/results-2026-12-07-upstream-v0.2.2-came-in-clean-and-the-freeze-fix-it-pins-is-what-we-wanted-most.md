# 2026-12-07 evening - upstream v0.2.2 came in clean, and the freeze fix it pins is the thing we wanted most

Merge: `2f92a40c` (our tree after the no-board restore) + `upstream/main` = `f51637c9`, the tag `v0.2.2`.
44 commits, 81 files, 5333 insertions, no conflicts. Ours survived on both sides of the six files the two trees
share (`tooling/k27/build-native-image.sh`, `tooling/k273/build-k273-esp.py`,
`tooling/native/pianousb-shell/test_pianousb_shell.py`, `tooling/native/tests/test_desk_login.py`,
`tooling/persist/common.py`, `tooling/persist/maint-session.py`): the boot-flag switcher menu in the ESP builder sits
beside upstream's new RAM-SKU read (`build-k273-esp.py:399`), and our Windows-side `maint-session.py` stays a
session that runs without `fcntl`.

## What v0.2.2 is, and what it changes here

- **The daily profile now pins `piano-cpuidle-pd=0`** (`tooling/k273/cat-b-wave2-args.py`, `docs/power.md`): the
  power-down idle return path intermittently left CPU 4 taking no interrupts at or before 2 s of uptime on both
  pads, with two guard-confirmed freezes in the 12-06 tally (`REA-early-boot-freeze`). That is the same class of
  park our unit has done, and it reaches our next ESP through the arg policy rather than by hand.
- **Row 66, the wallpaper aerials** (`package/PianoVideo/vt/PianoVideoVTHost.cpp`): the extension drops its last
  `VTDecompressionSession` reference without invalidating it while frames are tracked, Apple's paravirtualized
  decoder then runs the client callback under the storage lock it re-enters on invalidate, and the guest aborts.
  Upstream first refused hardware decode to that client and then kept it by completing every frame before the
  `dfrm` reply (`Session::syncCompletion`, matched on `p_comm` == `WallpaperAerials`). Directly relevant to our
  translucency and wallpaper complaints.
- **`tooling/native/desk-login.sh` takes `--device` and `--ssh`** and no longer depends on `/tmp/tmo.sh` or
  `/tmp/tssh`, with `tooling/native/tests/test_desk_login_transport.py` and the installer's HID-login gate
  (`tooling/w49-ultimate-installer/tests/test_hid_login_20261207.py`) behind it. This is the unattended-login
  half of the objective: the script wakes the panel, types the password from `private/login.secret` on stdin only,
  and proves the login from the console owner, `IOConsoleUsers` and the Finder PID instead of asking a person.
- **RAM and storage SKUs** (`tooling/adt/ram_profiles.py`, `tooling/persist/test_sku_storage.py`,
  `unit_profile.py`, `detect-unit.py`): capacity classes become bands, an unknown serial is refused by name and the
  fixed pad1 layout needs `--legacy-pad1`, and a unit's RAM row drives `piano-gpu-mem-cap-mib`. Our unit is the
  16 GB reference geometry, so no behaviour changes here; what we take is that the ESP builder now reads the ADT's
  whole geometry instead of the RAM window alone.
- DisplayPort work (`PianoDp`, `PianoDpu` DP scanout, the cursor plane never sharing an SSPP) and the CI
  self-test split into three 90-minute shards came along; nothing here runs a DP output, so those legs stay unrun.

## Validation of the merge, on the desk Mac at `665d0b13`/`fceaa6c8`

`python3 scripts/ci/self-tests.py --only ...` over the 164 tests that live in the directories the merge touched:

- Two failures were real and are fixed in `fceaa6c8`: our own restart patches `0135`, `0136`, `0138` and `0141`
  carried no `diff --git` file headers (so `git apply` would refuse them, and `tooling/k27/test-bootargs-adt-boundaries.py`
  says so), and `0141` also had four stray CR bytes; `WRITE-PLAN.md` pointed at the ESP write plan without its
  `docs/` prefix, which `scripts/ci/test-doc-links.py` reports. Both suites are green after the fix.
- Five tests (`test_control_box.py`, `test_overlay_glyphs.py`, `test_pulse_controls.py`, `test_topband_diff.py`,
  `test-backdrop-pixels.py`) failed on `ModuleNotFoundError: No module named PIL`; Pillow is installed on the
  build Mac now and all five pass.
- The rest fail identically at the pre-merge commit `2f92a40c`, checked in a second worktree:
  `vt_contract_host.cpp`, `test-piano-guard.sh`, `test-piano-halt.sh`, `test-restart-arm-lock-order.py`,
  `test-still-wallpaper.py`, `tooling/persist/test-abl-state.py`, `test-partition-safety.py`, `test-store-switch.py`
  (`maint.need_bound_store`), `test-unit-profile.py` (`unit_profile.parse_head`), `tooling/native/test-nocache-read.py`
  (`maint_session.O_RDONLY_RAW`). They are the same upstream-drift class as the two sync losses of 2026-12-07
  morning, and they are open work, not merge damage.

## Why the collection build still stops at five symbols

`check-kext-imports` for PianoA830 (its gate inside `tooling/k27/build-native-piano-a830.sh:65`) reports
`_piano_halt_claim`, `_piano_halt_reset_site`, `_piano_halt_set_gpu_shutdown`, `_piano_halt_stage` (declared in
`package/include/PianoHaltTrace.h`, exported by XNU through `patches/k27/0097-k27-persistent-halt-trace.patch`) and
`_armcpu_spi_attach_masked` (added to the pinned `ArmCpu.cpp` by `patches/armcpu/0007-masked-spi-attach.patch`, and
`stage_platform` in `tooling/ci/k27-kernel.sh` compiles ArmCpu at its pin without that patch). The shipped kernel
`out/k27/kc-k27-native.bin` has none of them, so the installed image never carried those calls: they arrived with
the public-tree sync, whose kernel series is ahead of anything this unit can link against.

Three routes to a kernel that exports them, and where each stands:

1. Apply the renumbered patch to the 27.3 clone we build in. Refused: `git apply --check` on `patches/k27/0097`
   fails at `bsd/dev/arm64/sysctl.c:254`, `bsd/kern/kern_shutdown.c:184` and `osfmk/arm64/machine_routines.c:976`.
   The reason is visible in the clone's own sources - its `sysctl.c` still describes the console door as "k27 0086"
   where this repository numbers that patch 0138 - so the clone is a snapshot from before the restart-series
   renumbering, and the renumbered series is not applicable to it.
2. Build standalone from the Apple OSS mirror with `tooling/ci/k27-kernel.sh` (the route docs/ci.md documents).
   It stops in the xnu stage at `osfmk/console/serial_console.c:534`, the context problem recorded this morning.
3. Ask the tag to be the reference tree. It is not: upstream's own `docs/build-identities.md` says the reference
   kernel collection linked from a private tree that differs from the tag by 427 compiled source files.

So the kext side is what can move today. The next image keeps the kernel it has and adapts the two call sites to
what that kernel actually exports, with the deviation recorded next to the artifact rather than hidden in a build
flag: `piano_halt_*` become no-ops that keep the restart path moving (exactly what the installed image does, since
it never linked them), and `PianoRscIrq` gets its masked attach the way the reference does it when the kernel has
no masked entry point - attach, then clear `ISENABLER` through the GIC distributor the driver already maps, and keep
verifying the readback. The exit condition is a kernel we can build that exports both families, at which point the
adaptations come back out and the halt trail becomes real.