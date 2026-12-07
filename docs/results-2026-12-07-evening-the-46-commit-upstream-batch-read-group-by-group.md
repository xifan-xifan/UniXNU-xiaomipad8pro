# 2026-12-07 evening: the 46-commit upstream batch, read group by group

`upstream/main` moved `f51637c9..a3754fb2` (46 commits, 90 paths, +4585/-631) at 20:15 today. Merged as `cf56a518`;
only one path conflicted textually (`tooling/k27/args-governed-defaults.txt`, repinned to the merged sources), and the
merge needed two follow-up fixes of our own (`d2d682e0`, `63d0aaeb`). Nothing here was merged before: `f51637c9` was
the merge base, so every one of these lines is new to this tree.

## 1. Two native VT decoder sessions - upstream's answer to the row they admitted in `v0.2.2`

`c1b535ac` route two sessions by UUID, `08af603e` admit two with a loud overflow refusal, `d09c35cb` host them
independently, `e2ca0e53` size dual 4K from the iris requirements, `5542ac34` clamp each native aperture to its
backing, `4c5915eb` refuse a decoder reopen after a core quarantine, `45024371` record the firmware session-count
evidence, `d55b1859` keep a routed HFI error with the session that caused it.

Their own release notes say hardware decode falls back to software when two streams overlap and that they are fixing it;
our bilibili repro (a few fullscreen/windowed switches, then sound off while frames move) sits on that row. The host
side of the fix is green on mac-lan: `native two-session host PASS: independent decode/close, stale dropped, routed
error isolated` and `native owner PASS: quarantine reopen refused; narrow resident apertures remap`. Board evidence is
still ours to collect, with the audio ledger added today (`late stop N (of 3 in a row)` rather than the lockout line).

## 2. The GL worker and the shader cache, in the `nam-ssbo-range` kit

`1d8e60c2` build the GLSL-to-AIR worker from the AIR input metadata when the renderer's description differs (the dp2
worker refused such a job), `d55b1859` cache compiler replies in sandbox-permitted Metal paths, `bcd02e1a` cover the
sandbox fallback and atomic writes, `6243f5d7` record the adapter input digest, `74a0e085` let repack deploy the kit's
replacement worker (its trust row moved from `present` to `add`), `d5a348c8` note that the asset row is now the
`fix-glcompiler-inputs` rebuild, `1df881e7`/`8ce5e4b2` add its host check.

What this cannot do here: our installed Metal bundle is `/private/var/ngpu/addons/NativeAdrenoMetal.bundle` (Dec 3,
CDHash `acbc2022?`), and a byte scan of it finds no `glcoreir`/`gl-compiler` string at all - the GL CoreIR lane and the
worker are not in what we ship, so dropping the worker beside our bundle changes nothing. The takeable item is the
newer kit bundle itself (worker plus shader-cache front end), which needs a trust cache built for that rebuild, the
same coupling recorded in the `v0.2.2` asset rows. Kept as its own work item, not folded into a kext round.

## 3. Sleep and idle

`3eaf648c` mask stray peripheral SPIs during s2idle (k27 0062), `9e2408a8` the matching piano-pm host policy,
`b4612d51` avoid XNU's mask macro inside the IRQ callback, `2ab29a21` serialize concurrent `spiIpiConfigure()` RMW in
ArmCpu (`patches/armcpu/0008`, added on both sides), `1c58c30d` export `piano_halt_trace.h` from the makefile and
regenerate the conflicting hunks, `612733be`/`19db68fd` drop the frozen `piano-rtc-offset` from the sleep-args base tail
(ledger 19) and pin it, `c8581b74` add 0062 to the fake patch set. `tooling/k27/test-piano-pm.sh` runs clean on the
merged tree (229 + 171 + 675 checks OK, five policy headers byte-for-byte), `test-policy-checks.py` 3/3 after `63d0aaeb`.

## 4. Bluetooth across a wake

`62e485d6` replay the host's controller configuration when the controller climbs back (their FIXLIST 56), with
`BtHostConfig.h` and `tests/bt_host_config_host.cpp` behind it. Untested here: it needs the wake leg, and the new suite
is not wired into a package runner - it runs through `scripts/ci/self-tests.py`.

## 5. Installer and host tooling, the parts that touch our unattended chain

`9d6d5a70` resolve the ESP writer paths from the checkout and `1559ac06` merge private userland receipt paths locally
(`installer_paths.py`), `0276bf4a` add `scripts/ci/check-tooling-local-paths.py` and reject unresolved local paths in
executable tooling - the class of bug that cost us the `widget-host-check` screenshot pull - `1b4e9c95` hold the panel
on through the pre-gate, `9da2580b`/`46e0db4a` allow a verified login-window fallback read off presented frames when AX
is untrusted, `45318fc1`/`ce6becdd` sign the monitor app ad hoc with an identifier-stable designated requirement,
`b406df77` pass the four arguments `UAVirtualKeyboardSetEnabled` reads on 27.3, and the pad-install/pianousb-shell host
tests get isolated fixtures. `check-tooling-local-paths.py` is clean on our tooling as merged.

## 6. What the merge cost, and one hazard worth writing down

- `d2d682e0`: the sync had taken upstream's `package/PianoVideo` wholesale and dropped our `hevcLevelOverride` holder,
  leaving `vt_contract_host.cpp` calling a symbol no header declares. The case now pins upstream's own lever (wide cap
  153, 183 with the 6.1 opt-in) and the `declinedEnvelope` refusal. `run-bringup-host.sh`: all passed, 32 suites.
- `63d0aaeb`: upstream's regenerated 0097 rebuilt the kernel's halt header from a copy without our
  `PIANO_HALT_TRACE_KERNEL=0` fallback, so the byte-for-byte checker failed; the hunk is retaken from the host header
  (36 added lines to 52, and the hunk count has to read `@@ -0,0 +1,52 @@` - `+52` alone applies one line and is not an error).
- `cf56a518`: the governed-defaults rows for `PianoVideo.cpp:2182` and `PianoBluetooth.cpp:137`.
- Hazard: this Windows checkout stores repository symlinks as text files (`tooling/k27/piano-halt/piano_halt_trace.h`
  reads as `../../../package/include/PianoHaltTrace.h`). Anything that reads a policy header byte-for-byte has to run on
  the Mac, and a Windows-side edit through such a path would write through the wrong file.
