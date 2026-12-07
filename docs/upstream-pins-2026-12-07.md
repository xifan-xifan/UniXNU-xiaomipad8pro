# Every pinned source against its upstream branch, today (2026-12-07)

`upstream/main` is still ours (`0` behind, `docs/upstream-sync-2026-12-07.md`), and `lenzhang/openarmboot` is read and
adopted to the point where it is a pin plus two suites (`docs/upstream-openarmboot-2026-12-07.md`). The unread upstream
content was elsewhere: the 32 sources in `unixnu.lock`. This is a scan of all of them against their upstream branch, with
a verdict per source.

## How it was measured

`python3 scripts/fetch-pins.py --outdated` cannot run on this Windows host: plain HTTPS to `github.com:443` resets or
times out (that is also why the Adreno830 kit fetch flakes on the desk Mac). `git ls-remote` over SSH answers for every
source, so the tip of each pin came that way (`logs/pin-tips.json` on this host). Commit lists came from blobless clones
over SSH into `E:/project/upstream-drift/upstream-drift` (`git log pin..tip`). The GitHub REST `compare` endpoint is not
usable from here -- a response for `UniXNU` alone is 1.2 MB and stalls past 30 s -- while
`/repos/{repo}/commits?sha={tip}&per_page=100` is small enough to finish; unauthenticated, it allows about 60 calls an
hour, so the clone route is the one to repeat.

## The drift, and what each of it is worth

Same as the pin (no drift): `UniXNU-sm8750-common`, `piano-uefi`, `ArmDTPlatform`, `Adreno830`, `AdrenoPM4`,
`AdrenoFirmware`, `UniXNU-Pagani_SM8750`, `AvailabilityVersions`, `openarmboot`. That covers the SoC layer, the FD device
tree, and the whole GPU-firmware side -- the parts of the line we build most often.

| Source | pin..tip | new | verdict |
| --- | --- | --- | --- |
| `AppleKeyStoreState` | `58e5461e..309cf585` | 4 | **taken today** (below) |
| `ShengNovatekTouch` | `69fdd622..4d6133c3` | 3 | take the two rules, not the file: `a88c26d` lets the reference follow the panel only while nothing touches it, after 8 quiet frames, and a lone hot node no longer freezes it; `988239b` adds `NVT_MIN_ONSET_AREA 2` so a single-node spike cannot start a tap. Our own rule (`TouchMatrix.h:321`) freezes the reference whenever any node sits at half the threshold, which is the same failure the author hit on hardware (drift accumulates behind a warm channel; a reference that follows a hand reads back as contacts when it lifts). This is the candidate explanation for the board touching fine and then going dead. |
| `Ath12kWifi` | `48e23bf1..61c3fac1` | 16 | take. WPA1/TKIP/WPA3-SAE in the native supplicant, NIST P-256/P-384/P-521 for SAE, passphrase passed through unchanged, PMK-only join, and scans that carry channels and age across sleep. Without SAE this board cannot join a WPA3 network, which is a daily-use gate, not a nicety. |
| `ShengUfs` | `b11de87c..8f7ea0f2` | 15 | take in part: `8f7ea0f2` verifies full multi-UPL contiguity for the WiFi DMA window (96 MiB default) -- the storage-side half of the WiFi item; `c1ec2b5` (write data stays in cache) and the verified-root table page cache are storage latency. RPMB/W-LUN hooks are only interesting if we ever touch RPMB. |
| `GopFramebuffer` | `d711e8c9..2bb3503f` | 19 | read before touching our display path: `acquire gSnapshotLock around gDirectDisplay lookup and stop() teardown` and `synchronize direct snapshot with slot pinning and deferred swap retire` are the same class of race as the flicker we see while dragging, and the 120 Hz latch-up escape plus 64-frame period estimator is upstream's answer to a panel that stops latching. Our display kexts come from a different base (`NativeGopDisplay` is from macOS-DroidVM, not this kit), so this is a cross-check of our own rules, not a merge. |
| `QcaBluetooth` | `b2fbab61..a4740937` | 15 | take the LE event-mask alignment (`align macOS Type 0 LE event mask with standard BLE 4.1-5.1 capabilities`) and `send control bytes queued behind a stopped UART clock`; the rest is their diagnostics. |
| `ArmSmmu4K` | `3ba92451..83969cd8` | 4 | watch: on-demand page tables and one walk per 2 MiB leaf pass are exactly the two things our paged builder (`package/kits/ArmSmmu4K/ArmSmmu4KPaged.c`) extends, so the next time we touch the GPU SMMU path, re-read these four. |
| `RamBlock` | `60a54ce8..00a6e5dd` | 4 | read: publishes a persistent APFS root and reports the device as solid state. |
| `XnuPrelink` | `8f4f3866..34c80648` | 3 | read: places native `__TEXT` by its sections, which is the constraint our `__PRELINK_TEXT` overflow workarounds fight. |
| `QcomDwc3` | `e4efe95c..f5edd26d` | 6 | read: runtime integration notes and charger data-role requests; our `PianoDwc3` is its own, but the data-role behaviour is worth checking against ours. |
| `ArmCpu` | `16040839..7620b651` | 17 | queue: boot SPI IPI setup serialized and timer PPI priority raised (`7620b651`, the newest upstream commit here) is the jitter fix closest to the stutter list, and `platform sleep and GIC resume support` is the sleep path we do not run. |
| `uefi-sheng` | `66421cb7..e0dcc114` | 12 | queue: `reset to the installed boot image when guard setup fails` and `guard sheng SEC and hand off the Gunyah watchdog to XNU` are pre-OS guard behaviour -- the gap ranked first in `docs/upstream-openarmboot-2026-12-07.md`. Their BootShim stays pinned; these live in ShengPkg, which we do not build. |
| `DarwinBoot` | `8544957e..59fcf5d4` | 9 | queue: dynamic high-bank windows, relocated HOBs, and a payload disk outside the window. Our FD carries the pinned loader plus `firmware/patches/darwinboot/0001`; a window change there re-opens RAM qualification, so this is a deliberate, dated decision rather than a routine bump. |
| `AdrenoMetal` | `c68f9a1d..bfb49d4e` | 243 | reference only. It is the m2v/compositor autotune series for the sheng boards' Metal path; our GPU line is `PianoA830`. Useful as an index of what the GPU authors believed worth fixing (submit/release stack depth, fence watcher QoS, compositor worker scheduling). |
| `UniXNU-sheng` | `00ba9098..1dea4c65` | 861 | reference only -- the board layer of another device (CPU boost/ACV voting, TouchProbe, GpuPowerProbe, BootDiagExport). Read the power and thermal threads of it when we touch `PianoThermal`. |
| `UniXNU` (core) | `d830d23b..f383c9fa` | 705 | the CLI, bootimg and profiles; upstream R16 (sheng-r16-*) moves its driver pins as a set, so any future bump should take the set rather than one source. |
| `piano-unixnu` | `377ad539..d4f160c8` | 24 | community piano device repo, still not the same build system, and its newest commits (A830 from `UniXNU-Piano-Drivers`, NT36532 start without a fixed delay, eight CPUs on macOS, macOS 27.3 stage 1) describe a parallel route to the same target. Cross-check, do not merge. |
| `Device-Binaries` | `a1501e0c..f878f991` | 9 | not applicable: macan, onyx, annibale, ginkgo, gts8p, lime. |
| `Mu-Silicium` | `e51cd877..f00902f7` | unmeasured | drifted; the clone flaked twice from this host. Re-measure before the next EDK II rebuild. |
| `Project-SunUEFI` | `4ef87402..0752658a` | 100+ | stays a separate research branch (the Linux-on-piano line). |
| `xnu`, `libdispatch`, `libplatform` | - | - | pins follow the macOS release the image is built from, not the upstream branch head. |

## Taken today: the per-user keybag answer

`AppleKeyStoreState a6f1434` (PR #2, `fix/per-user-keybag-not-found`) is now in `package/AppleKeyStoreState`: a device-state
query (17, 35) for a per-user macOS session handle -- a negative uid handle below -3, e.g. -501 -- answers
`kIOReturnNotFound` (0xe00002f0), which libaks reports as MobileKeyBag -8 (NotFound), instead of being handed the device
bag's DER. LocalAuthentication takes NotFound as verify-this-user-through-OpenDirectory; that is the path the
authorization prompt that accepts no password and the widget host that never leaves its placeholder are on
(`docs/results-2026-12-07-the-widget-gate-is-the-ios-keybag-first-unlock-and-this-board-has-never-had-one.md`). The same
pull request renames `sheng-aks` to `aks`; that rename is not taken, piano keeps `piano-aks=1` (default,
`tooling/k27/args-governed-defaults.txt:227`).

Host test: `python3 package/AppleKeyStoreState/tests/test_closed_boundary.py` on the desk Mac, with the two new
assertions (device handle -3 answers, -501 answers NotFound) -- `PASS: no service by default; state mode answers state and
assertions, wraps and unwraps keys, and gives every other selector the no-connection code`. On the board it has to be
measured, not assumed: the widget plate and the authorization prompt are the two plates it should move.

## A loss an earlier sync left behind, and the audit that found it

The same afternoon's reading turned up a defect of our own. `15143ece` (2026-11-30, `input: say what a bad touch frame is made
of and offer one more read`) added `TornEvidence`/`tornAgainst` to `Nt36532.h`, the second-read opt-in
(`piano-touch-reread`) and the bad-frame counters to `PianoTouch.cpp`, and the checks for all of it to
`tests/touch_host.cpp`. The v0.2.0-dp2 take (`dda76f3a`, "taking upstream package and tooling trees") reverted the first two
files and kept the third, so since then `touch_host.cpp` has not compiled -- and that file is the gate
`tooling/k27/build-native-piano-touch.sh` runs, so the PianoTouch kext build has been one step away from red without anyone
seeing it, because the collection build dies earlier (today it dies on the Adreno830 kit fetch). It is restored here,
resolved against the current frame loop (the packet-fields signature changed under it, and the frame-sequence code replaced
the counter fields).

To find the rest of that class of loss: for each of our own non-merge commits, take the code lines it added under
`package/`, `tooling/`, `firmware/`, `scripts/`, `configs/` and `dts/`, require the line to be present at the merge's
first parent (so later deliberate removals do not count) and absent at `HEAD`. Over the 443 commits since 2026-12-03 that
leaves 12 lines in 8 files, and every one is a `k27 NNNN` comment renumbered by the restart-series renumbering -- the
public-tree sync kept our code. The PianoTouch loss predates that window, which is exactly why the search has to run over
all of our own commits and not the last few days.

## Queue, in the order that buys the most

1. WiFi: `Ath12kWifi` SAE/TKIP plus `ShengUfs` multi-UPL contiguity as one change, since the DMA window exists for the WiFi
   driver and neither half is useful alone.
2. Touch: taken the same day. `TouchMatrix.h` now stops the reference only for a rise with a coupled neighbour (a lone hot
   electrode can no longer freeze it), and `TrackConfig::minOnsetNodes = 2` keeps a single-node spike from starting a
   contact. `tests/touch_host.cpp` gained both cases (a lone electrode the reference catches up with, a strong one-node
   point that never becomes a contact) and passes on the desk Mac; the board leg -- the panel that worked and then stopped
   reporting -- is still open, and `touch-flip`/`touch-axis`/`touch-axis-lr` in `board-window-suite.ps1` are the legs that
   catch a regression here.
3. Display: re-read the `GopFramebuffer` snapshot-lock/teardown pair against our drag-time flicker.
4. Guard: the `uefi-sheng` guard behaviour and watchdog handoff, together with the pre-OS rollback entry that the
   OpenArmBoot queue already ranks first.
5. Re-measure `Mu-Silicium` and `UniXNU` core, and treat upstream's R16 set as a unit if we ever move the pins.
