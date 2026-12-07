## 2026-12-08 00:1x the join gap: the kernel publishes 32 networks, CoreWLAN sees none

- On the installed `ul163-upstream` the desktop, the auto-login and `sshd -p 2222` are all up; the only daily piece
  missing is the network. The radio is not the problem: `PianoWifiScanRefreshV1 scan 411xx completed after 2032 ms:
  32 network(s), 0 expired, published`, and the Apple80211 summary reads `1199 scan(s) ... 38379 result(s) served,
  1199 list end(s), 32 network(s)`.
- The installed `piano-wifi-join` (the `.m` variant) reaches `native provisioning=verified` and then loops
  `scan attempt=38 ... candidates=0`: CoreWLAN's `scanForNetworksWithSSID:` returns nothing, so airportd has no
  candidate and never sends SET20, `machdep.piano_wifi_join` stays "not set", and `piano-wifi-supplicant` waits for a
  LINK that is never made. `networksetup -setairportnetwork` returns 0 and does nothing.
- The profile and the gates are right: `/private/var/db/piano-wifi/profile` holds `ssid=Xiaomi_36A1` and
  `security=wpa2-psk` under root-only 700/600; `/var/run/piano-airportd-kick` carries this boot's receipt;
  `machdep.piano_wifi_native_boot=1`; boot args carry `piano-wifi=8 piano-wifi-iova=1`. en0 still has the shared
  constant `02:50:49:41:4e:01`, so our ADT still needs `tooling/adt/set-wifi-address.py --from-wlan-mac`.
- Next, as upstream did on the ul10 unit (docs/results-2026-11-28-ul10-wifi-join.md): hand the profile to the kernel
  directly with `tooling/native/piano-wifi-join/piano-wifi-join.c`, installed as `piano-wifi-join-native`
  (sha `457b7250...`, built on `mac-lan:~/Codex/upstream-tip`), so the driver picks the network out of its own level-6
  list and the supplicant answers the four-way. If that joins, the CoreWLAN record path becomes its own work item.
- `tooling/native/win-push-file.py` (new): the Windows end of `usb-console.py`'s file push - base64 in verified chunks
  over the user pipe, sha-256 before rename. built, to be run: the push of the tool above is what it is being written for.
- Two pipe traps found the hard way: the user pipe stops answering for the rest of the boot once a foreground
  tool on it has run too long (logs/com-reset.py sends Ctrl-C and closes an open quote, which heals a stuck quote but
  not a dead reader), and the resident COM5 capture took COM6/COM7 at 00:12 until capture-com.ps1 started splitting
  its own -ExcludePorts argument (see below).

### The same evening, later: the pipes, and what the console says about the lag

- The resident capture is now the only thing that may hold COM5: `capture-com.ps1` took `-ExcludePorts COM6,COM7` but
  `-File` delivers that as the single string `COM6,COM7`, so `-contains` missed and the resident capture opened the user
  pipe and the HID port at 00:12. The parameter is normalised right after `param()`, and a `-Resident -Supervised`
  start must arrive after the previous owner is gone, otherwise it refuses itself and exits 1.
- `piano-console.ps1 -Port COM5 -Line help` answers with the kernel monitor's own list: `log`, `live on|off`,
  `echo on|off`, `usb`, `usb cold`, `spmi`, `ioreg` and more below the cut - which is how the console is steered while
  COM6 is silent. `live off` before a `help` keeps the reply readable.
- COM6 (the user pipe, PianoDwc3 port 1) stops answering after `piano-wifi-join` runs in its foreground: the port opens
  and closes cleanly (`port 1 opened (DTR/RTS 3)`) and the kernel keeps logging, but the guest shell never reads again.
  Ctrl-C does not bring it back. Recovery needs a reboot, and the reboot itself is one of the acceptance items
  (auto-login after a normal reboot), so it is the first thing to do at the next attended-free round.
- Read while the console was open: `PianoA830: R3b WORK ... submitted=0 completed=0` with `row0 GPU SLP` most of the
  time, yet `gpu va/map` lists WindowServer (10.7 GiB mapped), Dock, Finder, WallpaperAeria and VTDecoderXPCSe. Clients
  are connected and mapped and the governor sits at `lvl=1 mhz=160 why=demand`: no CP jobs are being submitted, which is
  the shape of the lag, not a clock ceiling. That is where the GPU work goes next.



## 2026-12-07 22:5x the ESP write path runs on this unit: three reference-machine assumptions removed

- Image to write: `out/persistent/ul163-upstream.img` (`cb89e90d...`), whose `kernel.macho` is `94d10fec...` - the merged
  tree's collection (31 natives, `NativeUfs` startup-disk ESP bridge, the two touch firmwares), store carried at LBA
  117735999 / seed `b2583ea5`. Board is in ABL fastboot since the 22:22 round stopped at preflight; the live ESP region
  still reads `ul141-gpuview.img` (`26069e64...`), which is backed up.
- `maint-session` refused it three times for three unit reasons, all now fixed in `tooling/persist/maint-session.py`:
  `inspect_esp` demanded BPB hidden = this unit's ESP start, so every image built from the author's chain (hidden
  71527424 against our 124289792) failed - including the live ESP as its own rollback source; it now takes the BPB the
  build record says it was stamped with and logs the difference. `verify_stock_backups` compared this unit's HyperOS
  boot, vendor_boot and init_boot against the reference unit's pinned digests; `android-set/stock-unit.json` (not
  committed: unit bytes) now carries ours, assembled from `stock-dump-20261116`'s verified slot-B partitions per
  `test-backup-partitions.py`'s convention, and the files are still hashed and compared. And `read_nocache`/
  `sha_nocache` opened without `O_BINARY`, so on Windows the digest was of CRLF-grown bytes: the "corrupt backup" was
  the reader, not the backup.
- Run the round against the **default** session dir: a fresh `--session` has no `boot_a` identity and the pair check
  then refuses the 13310 MiB window. Dry run on the default session is green end to end (`boot-a-combined-ul18-sealed.img`
  bound 13312 MiB, ESP = ul141, store seed `b2583ea5` valid, GPT clean).
- Owed after this boot: the touch three legs (Y has come back inverted on the last two sets), boost above level 2, the
  invisible white controls and the desktop calendar/weather, the drag flicker, `scripts/ci/self-tests.py`, the NAM ssbo
  GL kit with its Metal bundle and trust cache.

## 2026-12-07 21:3x the 46-commit upstream batch is merged, and the two fixes it needed are ours

- `upstream/main` `f51637c9..a3754fb2` (46 commits, 90 paths) merged as `cf56a518`, one textual conflict (the governed
  defaults pins). Read group by group in `docs/results-2026-12-07-evening-the-46-commit-upstream-batch-read-group-by-group.md`:
  the two-session native VT decoder work is upstream's answer to the overlap row in their own release notes and lands on
  our bilibili symptom; the GL worker and shader-cache work is real but sits in the kit's newer Metal bundle, which our
  installed bundle (`acbc2022?`, no `glcoreir` strings at all) cannot host - queued as its own item with its trust cache.
- After the merge: `run-bringup-host.sh` 32 suites all passed (`d2d682e0` fixed the `hevcLevelOverride` call our earlier
  sync orphaned), `check-args-defaults.py` 222 defaults 0 failed, `test-piano-pm.sh` clean, `test-policy-checks.py` 3/3
  after `63d0aaeb` (0097's kernel halt header had lost our `PIANO_HALT_TRACE_KERNEL=0` fallback), `check-tooling-local-paths.py` OK.
- Running: `mac-lan:~/Codex/ul163-build.sh` at `63d0aaeb`, log `~/Codex/logs/ul163-build.log`; the KC SHA must move off
  `17cae9e2?` before an ESP round. Board is in macOS (booted 07:01, ssh -p 2222 root@192.168.31.98 works, `lvl=2 cap_mhz=1050`).
- Windows hazard recorded: repository symlinks are text in this checkout, so policy-header checks run on the Mac only.

## 2026-12-07 20:4x four latent breakages between the sync and the collection build, all of them now compiled and tested on the host

Every one of these was hidden because each build died at an earlier kext: `f47ed48c` and `9f2d7ffc` together ate single-node
touches (`a82976a4`: a lone node counts at four times the blob level), `PianoTouch.cpp` had a stats line with nine arguments more
than format specifiers and a `readFrame` call missing its length (`6cfb455f`, `5c2e1f3a`), `PianoAudio` referenced
`AudioLive::late_run` that nobody declared, the stop-completion path left `spk_state` alone so it re-ran every tick and counted
every late period, which latched the speaker off for the boot inside a single stall (`5a648c2f` - the mechanism behind the
owner's sound disappearing after a few fullscreen switches), and `piano_audio_dsp_link` was called with six arguments against a
seven-argument prototype (`6089ad59`, new `piano-audio-guard-recover=N`, 0 is today's behaviour). Both audio halves are missing
from `v0.2.2` as published, so a build from the tag stops there too. All five PianoTouch suites and the whole audio suite are green
on the Mac; ul162 is rebuilding at `6089ad59`. The standalone loop that found these in about 25 s instead of 8 min:
`K273_TREE=$PWD/out/k273/k27-tree PIANO_K27_TREE=$K273_TREE K273_ROOT=k27 PIANO_KC_ONLY=1 JOBS=8 DEVELOPER_DIR=$(xcode-select -p)
LD_CLASSIC=$HOME/bin/ld-classic PIANO_TOUCH_FW_DIR=~/Downloads/XiaomiPad8Pro-Ubuntu/xiaomipad-8pro-mainline/firmware/novatek
PIANO_TOUCH_INVERT_Y=1 PIANO_TOUCH_CALIBRATION= bash tooling/k27/build-native-<kext>.sh` - run it for one kext, check the exit
status yourself, a pipe through grep hides it.

## 2026-12-07 19:3x why the collection would not link-then-pass: the coupling rule we took from a88c26d ate single-node touches

ul162 came back red at `touch_mt_gesture_stress_host.cpp:323` with `out=0 live=0` while the matrix reported ten blobs, ten
points and `maxDelta=600` against a blob level of 100. The rig's contacts are one node wide, so the coupling test that
`9f2d7ffc` took from upstream ShengNovatekTouch a88c26d never called them a finger: the reference kept following them, the
`1/8` floor that used to hide this by leaving 1..7 counts behind was gone (the +-1 rule from `f47ed48c`), and the ten contacts
were equalised away before the tracker ever saw them - `minOnsetNodes = 2` finished the job. Reverting `TouchMatrix.h` alone
still failed, which is how we knew both halves were involved. `a82976a4` keeps both protections where they belong: a lone node
counts as a finger at four times the blob level, the level the tracker already confirms at once, and the coupled rule keeps the
weaker band where a drifted electrode actually lives; the spike row in `tests/touch_host.cpp` moved below that level so the two
suites state one rule. All five PianoTouch host suites are green on the Mac (ASan/UBSan) and ul162 is rebuilding at
`a82976a4`; **the finger legs on the board have not been run on either of these rules**, so the touch-flip, touch-axis and
touch-axis-lr legs stay mandatory on the next round.

## 2026-12-07 19:2x the upstream read, ref by ref: nothing left to merge, and the one kernel take still open

`upstream/main` `f51637c9` and `hlf1997/main` `56684681` are both ancestors of our HEAD, and `openarmboot` tip `64a50606` is
exactly the pinned commit, so there is no upstream source left to bring in. PR 14 (the piano SPI IPI storm), PR 12, PR 11,
issue 6 both halves, issue 7 and issue 9 are each already carried - the rows that decide it are in
`docs/results-2026-12-07-the-upstream-issues-prs-and-assets-one-by-one-and-the-one-take-left.md`, together with the three
release-asset CDHash digests and the note that `v0.2.2` itself leaves the overlapping-stream hardware decode falling back to
software decode. One take is open: issue 8 (shared-cache AUTH remapped per exec on a fixed-user-PAC-key native build). It is a
kernel patch, so it waits for the kernel lane, and the gate is two cheap facts: does our native kernel keep fixed user PAC
keys, and what does one of our boots count for unnests.

## 2026-12-07 18:1x why ul155-158 produced no image, the words that had no owner, and the lanes read commit by commit

- The KC has not been rebuilt since ul141 because `build-native-piano-dwc3.sh` died in its extra-vtable mini link and the
  wrapper reported `build exit=0`: the real error was `com.unixnu.driver.PianoDwc3: unresolved symbol _piano_spmi_words`.
  The descriptor already names PianoA830 as a library, the kext list already links PianoA830 first and the import check already
  carries `--library-prefix _piano_spmi_words`; only the definition was missing. PianoSpmi.h says the board kernel owns it (k27
  0097, past this tree), docs/spmi-lock.md says PianoA830 owns it, and nothing defined it. `93bb181d` gives PianoA830 the words
  beside the SCM/rail/MM-vote words it already owns; `07dfc7b3` repins the eight `args-governed-defaults` rows the block moved
  (`check-args-defaults.py`: 222 checked, 0 failed, run with PYTHONUTF8=1 on Windows). ul161 rebuilds the collection on the
  kernel we can link today (k273 0089).
- The standalone root (`K27_BUILD_ROOT`) is not usable here: `K27_SOURCE_REPO=$HOME/Codex/xnu-src` is 21 MB, not a clone, so
  staging dies at `patches/k27/0058` on pinned XNU. The relink route (clone the 4.7 GB tree, apply past 0066) dies at
  `patches/k27/0067` on `bsd/kern/ubc_subr.c:106`. Both stay open; the halt trail and the masked-attach armcpu row therefore
  stay out of the collection, exactly as the fallbacks in `a63fd8de` already assumed.
- Upstream read went commit by commit for all 32 pins (`docs/results-2026-12-07-the-pinned-lanes-commit-by-commit-...`):
  ArmCpu's 17 commits are already `patches/armcpu/0003-0008`, the solid-state identity is `58669342`, SAE is ours, the LE event
  mask is `67980b14`. Taken: ShengNovatekTouch `988239b0` as `f47ed48c` (the reference waits eight clear frames and never stalls
  under its own 1/8 rate), host suite green including the two new checks.
- Next: watch ul161 to a linked collection, then `build-k273-esp.py --base out/persistent/ul141-gpuview.json` (the Mac has no
  `installed.json`, pass `--base` explicitly) with the ul161 KC, scp to `out\persistent\`, `esp-write-round.ps1`, then the rows
  still open from ul141: `machdep.piano_gpu_boost` above level 2 with `boost #N:` and rising submits, the touch-flip/axis suite,
  and the switch chain (`firmware/selector` parity, `tooling/openarmboot/spec-check.py`).
## 2026-12-07 evening upstream v0.2.2, the five imports, and the ul157 collection that has to carry both

- Merged `upstream/main` = tag `v0.2.2` (`f51637c9`, 44 commits, 81 files) as `665d0b13`; no conflicts, and the six
  files both trees touched kept both sides (the `--switcher` menu beside upstream's RAM-SKU read in
  `tooling/k273/build-k273-esp.py`, our `fcntl`-free `maint-session.py`). What we actually wanted from it: the daily
  profile pinned `piano-cpuidle-pd=0` (`REA-early-boot-freeze`), the row-66 wallpaper-aerials fix in
  `package/PianoVideo/vt/PianoVideoVTHost.cpp`, and `desk-login.sh --device/--ssh` for the login window. The freeze pin
  changes nothing here yet: `out/persistent/ul141-gpuview.json` carries no `piano-cpuidle*` token at all, so our unit
  already runs the compiled default 0 - our parks are not that path. Full account:
  `docs/results-2026-12-07-upstream-v0.2.2-came-in-clean-and-the-freeze-fix-it-pins-is-what-we-wanted-most.md`.
- Validation of the merge on the desk Mac: 164 self-tests from the touched directories. Two were ours and are fixed in
  `fceaa6c8` (restart patches 0135/0136/0138/0141 had no `diff --git` headers, 0141 had four stray CRs; `WRITE-PLAN.md`
  link). Five needed Pillow, now installed on the Mac. The rest - `vt_contract_host`, `test-piano-guard.sh`,
  `test-piano-halt.sh`, `test-restart-arm-lock-order.py`, `test-still-wallpaper.py`, `test-abl-state.py`,
  `test-partition-safety.py`, `test-store-switch.py` (`maint.need_bound_store`), `test-unit-profile.py`
  (`unit_profile.parse_head`), `test-nocache-read.py` (`maint_session.O_RDONLY_RAW`) - fail identically at the pre-merge
  commit in a second worktree, so they are our fork's existing drift, not merge damage, and they are open work.
- Kernel parity is the real gap and it is written down rather than papered over: the kext sources import the halt trail
  (k27 0097) and the ArmCpu masked attach, and no 27.3 kernel this host can link against exports them. The 27.3 clone
  refuses the renumbered patch (it is a pre-renumbering snapshot: its `sysctl.c` still calls the console door "k27 0086"),
  and the standalone build from the Apple mirror stops at `k27/0058` not applying to pinned XNU - reproduced again today,
  `logs/ul157-xnu-stage.log`. Upstream's own `docs/build-identities.md` says the reference kernel came from a private
  tree 427 source files away from the tag, so this is not a pin we can refresh.
- `a63fd8de` makes the kext side honest about it: `build-native-kext.py` reads `K27_KERNEL`'s exported symbols and defines
  `PIANO_HALT_TRACE_KERNEL=0` / `PIANO_ARMCPU_MASKED_ATTACH=0` for whatever it lacks; the halt refusals are what the
  installed image already does, and `PianoRscIrq` now performs the masked attach's own sequence (attach, mask before the
  TCS is armed, read group/enabled/priority from the distributor) and still requires `kPriority << 8 | 1`.
- Running now: `mac-lan:~/Codex/upstream-tip` `logs/ul157-kc.log` - `PIANO_KC_ONLY=1 K273_ROOT=k27` with kernel
  `kernel-k273-0089-s0001-native.macho`; args governance passed (221 rows, 0 failed) and the A830 host suite is the long
  leg. Next when it is green: the ESP from `out/persistent/ul141-gpuview.json` with `--switcher`
  (seed `b2583ea51773`, store `linux_data@117735999`), scp back, `tooling/native/esp-write-round.ps1 -Tag ul157`, then
  `board-window-suite.ps1` with the three touch legs, the widget plate and `acceptance-summary.ps1`. The board answers
  neither ssh nor fastboot right now; the resident capture (`capture-com.ps1 -Resident`) is up, so its next words land
  in `ufs227-com.log`.
## 2026-12-07 15:1x the bigger sync loss: the no-board GPU cap, and what upstream still has that we do not

- `e6b67916` (the public-tree sync, 11:00 today) did not only drop the touch diagnostic: it reverted `4c190908` (2026-12-05,
  the no-board GPU cap) in all four source files and kept only `tests/test_r3b_noboard.cpp`. Since then
  `run-a830-host-tests.py` could not build that test, so `build-native-piano-a830.sh`'s gate was red and every collection
  build died there (`logs/ul154-kc.log`). Restored and resolved against the gpu-thermal-latch and docked-band code, with
  `machdep.piano_gpu_state`'s hold reason 2 now silent while the guard runs on the tsensors, and the `R3b LV` line carrying
  `noboard=` beside the newer profile/mode columns. `tooling/k27/args-governed-defaults.txt` re-pointed (8 rows, +13..+15
  lines): `221 governed defaults checked, 0 failed`. Nothing measured on the board yet.
- `--switcher` was gone from `tooling/k273/build-k273-esp.py` (dropped by `dda76f3a`): the constant, the `config_text`
  parameter, the option, the record field and the menu read-back. All restored, plus four new cases in
  `tooling/persist/test-k273-only.py` (with and without `--switcher`): `PASS: 0 failure(s)`, 205 checks. Pushed as `d9f7417e`.
- Every ranked upstream item re-checked against this tree rather than against the pin (section 3 of
  `docs/results-2026-12-07-the-public-tree-sync-had-also-dropped-the-no-board-gpu-cap-and-upstreams-queue-is-mostly-ours.md`):
  the UFS write-invalidate fix and the ArmCpu timer-PPI raise are already ours (`RootCommands.h:367`,
  `patches/armcpu/0004`); the GopFramebuffer snapshot rules and the QcaBluetooth LE changes are for other bases; SAE is an
  architectural port (their supplicant restructure against our own `PianoWifi` + `piano-wifi-supplicant`); the only cheap new
  thing is `ArmCpu 7620b651`'s boot SPI-IPI serialization, queued as our patch 0008 for the collection after this one. Pins
  stay locked.
- Build line: the A830 host suite is running with the restore (`logs/ul155b-a830.log`), and a chain
  (`~/Codex/ul155-chain.sh`) starts the 27.3 collection (`PIANO_KC_ONLY=1 K273_ROOT=k27`, `ADRENO_FIRMWARE_KIT`,
  `PIANO_GPU_FW`) as soon as it is green. Next: the ESP from `out/persistent/ul141-gpuview.json` (seed `b2583ea5`,
  store `linux_data@117735999`), then `tooling/native/esp-write-round.ps1`. The switching legs stay on
  `tooling/native/switch-round.ps1` (PC-side `boot_a` swap; the installed `boot_a` is `df6d5a18`, so pass
  `PIANO_MACOS_BOOT_A_SHA256`): `fastboot boot` of a selector image stays forbidden (the 2026-12-07 write-plan gate failure).
## 2026-12-07 15:0x the touch rules the upstream author fixed on hardware, and a diagnostic our own sync had dropped

- Touch, on the desk Mac only: `TouchMatrix.h` freezes the reference now only for a rise with a coupled neighbour, so one
  drifting electrode cannot hold the reference still for the rest of the session; `TrackConfig::minOnsetNodes = 2` stops a
  single-node spike from starting a contact. Both from upstream `ShengNovatekTouch a88c26d`/`988239b`, expressed in our own
  tracker rather than by taking their file (UPSTREAM says our tracker is ours). `tests/touch_host.cpp` covers both new
  rules and passes, as do `touch_mt_host`, `touch_native_host`, `stylus_hid_host` (2281) and `touch_irq_status_test`.
  Nothing measured on the board: the complaint this is aimed at (touching fine at boot, then reporting nothing, or
  reporting taps nobody made) needs the board's own `touch-flip`/`touch-axis` legs and a long-usage watch.
- Found while doing it: `touch_host.cpp` has not compiled since the dp2 take `dda76f3a`, which reverted `Nt36532.h` and
  `PianoTouch.cpp` but kept the test. The torn-frame breakdown (`TornEvidence`, `piano-touch-reread`, the bad-frame
  counters) is restored and resolved against the current frame loop. That file is the gate of
  `tooling/k27/build-native-piano-touch.sh`, so the PianoTouch kext build was one step from red and nobody saw it because
  the collection build dies earlier, today on the Adreno830 pinned-kit fetch.
- The wider question -- did a take-upstream merge eat any of our other fixes -- is answered for 2026-12-03 onward: 12 lines
  in 8 files, all of them `k27 NNNN` comments renumbered by the restart-series renumbering. Method and the PianoTouch story
  are in `docs/upstream-pins-2026-12-07.md`, which also holds the scan of all 32 pinned sources against upstream.
- Still open on the build line: `ul153` died on the Adreno830 host-suite kit fetch (the pinned `AdrenoFirmware` checkout on
  the desk Mac is at its pin now, so the fetch is the flaky part, not the state); the Adreno830 firmware `test_sha256` pair
  needs the stock firmware directory the way `run-host-tests.py --pins` expects it.
## 2026-12-07 14:0x every pinned source measured against its upstream branch, and the per-user keybag answer taken

- All 32 `unixnu.lock` sources compared with their upstream branch: 9 identical, 21 drifted, `Mu-Silicium` unmeasured (its
  clone flakes from this host). Per-source verdict and the ranked queue: `docs/upstream-pins-2026-12-07.md`. Raw tips,
  commit lists and the blobless clone trees are on this host (`logs/pin-tips.json`, `logs/pin-local-log.json`,
  `E:/project/upstream-drift/upstream-drift`) so the next scan starts from fetches rather than clones.
- Taken: upstream `AppleKeyStoreState a6f1434` into `package/AppleKeyStoreState` -- a device-state query for a per-user
  macOS session handle (below -3, e.g. -501) answers `kIOReturnNotFound` instead of the device bag's DER, which is what
  MobileKeyBag needs to report -8 and let LocalAuthentication go through OpenDirectory. That is the road the
  password-accepting-nothing prompt and the placeholder widget plate are on. `test_closed_boundary.py` PASS on the desk
  Mac with the two new assertions; nothing measured on the board yet, so the two plates stay open.
- Not taken, ranked next in the same doc: WiFi (SAE/TKIP supplicant + the UFS multi-UPL DMA window as one change), the
  touch reference-gating and 2-node-onset rules (`TouchMatrix.h:321` freezes on any node at half the threshold, the same
  failure the upstream author fixed after hardware), the `GopFramebuffer` snapshot-lock/teardown pair against our
  drag-time flicker, and the `uefi-sheng` pre-OS guard pair with the OpenArmBoot rollback entry.
- `scripts/fetch-pins.py --outdated` cannot run on Windows (HTTPS to github.com:443 resets); SSH `ls-remote` plus
  `--filter=blob:none` clones do. `upstream/main` is still `e6b67916` and `main` stays 0 behind it.
## 2026-12-07 13:1x the tablet's zone was US/Pacific, now Asia/Shanghai, and the widget row re-measured without luck

- Clock was never wrong (UTC matched the PC to the second); `/etc/localtime` pointed at `US/Pacific`. Fixed on the
  installed unit with `systemsetup -settimezone Asia/Shanghai` (reads `Mon Dec 7 13:04:06 CST 2026` now). Fresh sets
  still inherit the seed zone: the place to fix it is the post-boot phase of `tooling/native/selector-install-round.ps1`,
  not `piano-first-login.sh` (login items only). Evidence:
  `docs/results-2026-12-07-the-installed-clock-was-right-and-the-timezone-was-us-pacific.md`.
- Widget plate re-asked on the live board: `widget-host-check.ps1` says `calendar=0` before and after `-Fix` (same
  `ink 2348 (5.44%)`), and chronod after a kickstart does only placeholders with `hasDefaultIntent: NO`. Recorded in
  `docs/results-2026-12-07-the-supply-side-answers-chronod-still-resolves-no-default-intent-and-the-plate-stays-placeholder.md`.
- Collection build: the Adreno830 kit fetch from GitHub failed a second time and left an empty
  `out/native-kexts/PianoA830/host-tests/kits/AdrenoFirmware`; the board/macOS/upstream suites passed and
  `git ls-remote` answers fine, so it is bulk-transfer flakiness on the Mac. Debris cleared, build restarted
  (`logs/ul153-kc-legacy2.log`). If the kit fetch flakes again, seed the three kits from
  `~/Codex/upstream-tip/unixnu-research` the way the XNU mirror was seeded.
## 2026-12-07 13:0x where the touch gate actually lives, so nobody rebuilds it

- The touch axis regression is already a gate, in two places: `board-window-suite.ps1` runs legs `touch-flip`
  (`touch-flip-check.ps1`), `touch-axis` (`-Axis ud`) and `touch-axis-lr` (`-Axis lr`) at lines 185-187, and
  `acceptance-summary.ps1` turns `logs/touch-axis-<tag>-live.json` into the row with the driver's own decode
  (lines 291-321, including the `the glass decodes Y reversed, as this unit is mounted` line and a `missing` row that
  tells you to run the probe). `daily-checks.ps1` line 132 reads the same json set. Nothing new is needed for the
  `add touch to the checklist` request; a flip regression fails the suite leg and lands as a row.
- KC on the legacy route is running now: `exec bash tooling/k27/build-native-image.sh` after the `0089` kernel line
  was chosen (`logs/ul153-kc-legacy.log`), with the Adreno830 host suite green this time (`region0_allow_check: ok
  (7 allowed runs, 1288 MiB; 13 never spans)`, kit firmware staged).
## 2026-12-07 12:5x the standalone build breaks at `0058`: the exported series is internally inconsistent

- Inputs all verified: vma2 base from `fetch-k27` (pin match), 49 baseline patches at `abcbc18f` (`k27-inputs.py
  baseline` rc=0, fetched on the Windows host because `raw.githubusercontent.com` resets connections from the Mac),
  XNU `ac9718fb` from a local shallow mirror. `0001`-`0057` apply with `git am`; `0058` fails at
  `osfmk/console/serial_console.c:534` because its context still carries the pre-governance wording of `0055`.
  Both patches are byte-identical to upstream, so the defect is upstream's. Detail and repro in
  `docs/upstream-sync-2026-12-07.md`.
- Device line therefore stays on the legacy relink tree: `K273_TREE=`pwd`/out/k273/k27-tree PIANO_KC_ONLY=1
  K273_ROOT=k27 tooling/k273/build-k273-image.sh` (log `logs/ul153-kc-legacy.log`), expected `kc_natives` 29 to 30
  with `com.unixnu.driver.AppleKeyStoreState`. Standalone becomes a separate branch whose first task is refreshing
  `0058`'s context while keeping the `DBGR` header and `PSTORE_HDR_BYTES`.
## 2026-12-07 12:4x the standalone kernel build is running on the desk Mac, through a mirror

- Apple OSS `xnu` at `ac9718fb` cannot be fetched on either host over HTTPS (GitHub bulk transfer stalls at tens of
  KiB/s; the Mac stalls under 1 KiB/s, and the Mac has no GitHub SSH key). Windows fetched it shallow in 12 min,
  `E:\project\xnu-mirror-r1`, tarred the `.git` to `mac-lan:~/Codex/xnu-src`, and a by-SHA `--depth=1` fetch from
  that copy returns the pinned commit. `K27_SOURCE_REPO` is upstream's supported hook for exactly this.
- Running now: `mac-lan:~/Codex/ul152-standalone.sh` with `K27_BUILD_ROOT=~/Codex/upstream-tip/out/kernel-build`,
  `K27_KC` from `fetch-k27`, `K273_KC` from `out/inputs/k273/kc/kc273-mac17j.bin`, `LD_CLASSIC`
  `48cd5258`… and `K27_KDK_HEADERS` digest `78f485c0`…. Log: `logs/ul152-standalone.log`.
- Our 27.2 KDK image has the thin modern layout (`KDK_SDK.pkg/Payload` with 31 headers, no `.kdk` bundle), so
  `tooling/ci/stage-kdk-headers.sh` finds nothing; `~/Codex/kdk-stage2.sh` stages the same filters from that payload.
  The kernel stage is the check that the subset is what the build wants.
## 2026-12-07 12:2x the upstream read is complete, and the three suites we were not running now run

- Re-audited upstream: `upstream/main` is still `e6b67916`, `main` is 0 behind, every added line of the 529-path sync is
  present at `main`, and the 30 paths that still differ are deliberate. Detail in `docs/upstream-sync-2026-12-07.md`.
- First local runs on `mac-lan:~/Codex/upstream-tip` (now `755e5152`, merged to `main` `5915bd13`, stale
  `NativeGopDisplay.cpp` working copy replaced by the committed fix): `make -C firmware/bootmenu test` passes 8 suites
  including the AArch64 register check, and `tooling/kernel/test-k27-kernel.py` passes 5 tests.
- `k27-inputs.py fetch-k27` produced the pinned vma2 base at `out/inputs/k27/kc27.bin` (fileset digest matches
  `tooling/repro/pins.json`); the 27.3 base stays `out/inputs/k273/kc/kc273-mac17j.bin`.
- Standalone kernel build started under `out/kernel-build` (`logs/ul152-standalone.log`), which retires the last
  private-source input. Found on the way: `stage-kdk-headers.sh` does not match our KDK payload layout, so the subset is
  staged by `~/Codex/kdk-stage2.sh` with the same file filters and a locally computed `--hash-tree` digest.
- Next: rerun the A830 host suite with the standalone env (`test_r3b_noboard` passes on its own, the kit fetch flaked),
  then the kext stage with `K273_KERNEL` and `K27_RECIPE_DIR` from this build instead of `K273_TREE`.
## 2026-12-07 11:5x the 529-path upstream sync lands, three export gaps close, and the 27.3 GOP instance hits kalloc's ceiling



- Read `e6b67916` and merged it: `main` `dbe2cff5` (pushed), build tree `mac-lan:~/Codex/upstream-tip` `eb461182`, whose
  content is now byte-identical to `main`. Full read, what we took, what it costs: `docs/upstream-sync-2026-12-07.md`.
- Closed by the sync, not by us: `NativeUfs/StoreWindow.h` (the Data write gate header no revision had, which is why
  neither `main` nor `upstream/main` could build a collection), `build-native-apple-keystore-state.sh` (the keystore kext
  that the widget gate needs), and `NativeGopDisplay/CopyRows.h` with the seventh `gopshot::BusyReason` our driver already
  uses. `unixnu.lock` drops the private `pin "k27"` for public `xnu`/`libdispatch`/`libplatform`/`AvailabilityVersions`,
  `tooling/repro/pins.json` pins both Apple KC bases (the 27.0.1 vma2 member fetched from Apple's IPSW matched
  `kc27.bin` byte for byte upstream), and the baseline origin commit `abcbc18f` is present here in `~/Codex/k27-tree`.
  The legacy relink contract changed: `K273_TREE=$PWD/out/k273/k27-tree` must be named now.
- Cost, fixed here: with the sync's 3798-lines-larger driver and the 27.3 `IOMobileFramebufferLegacy` at 9120 bytes,
  `sizeof(NativeGopDisplay)` measured 16392 and `OSDefineMetaClassAndStructors` refused it (16 KiB kalloc ceiling; the
  k27 line's 7640-byte base is why this never showed). The layer-kind census is now allocated in `ensureBuffers`
  (instance 15760, measured with `NATIVE_GOP_IOMFB_ABI=2`); the gop host suite passes on the Mac.
- Cost, open: `patches/k27/0078-0089` is twelve duplicated prefixes (upstream's volfs/volgrp/sleep/boot-guard series and
  our `piano-restart-*` family, which is what the installed kernel runs). No kernel rebuild until they are one ordered
  series - our numbering runs to 0129, so upstream's renumber at the tail.
- Running: `logs/ul151b-kc-aks.log` (keystore kext + the sync's display driver, one collection). Next: confirm
  `kc_natives` 29 to 30 with `com.unixnu.driver.AppleKeyStoreState` present, ESP set from the ul141 record, the
  maint-session write round, then `widget-gate-check.ps1 -Minutes 10` and the display gates as the newer driver's baseline.

## 2026-12-07 10:5x upstream read, our codec proven equal to the published one, and the collection rebuilt byte for byte on the installed lineage

- Upstream itself is quiet: `lenzhang/UniXNU-xiaomipad8pro` main is still `1bcbbfaa` (v0.2.1, merged as `5ce0cad2`) and PRs 10-12 are
  accounted for. The unread pile was `lenzhang/openarmboot` (v1.0.0-rc1, `64a50606`), which the goal names for multi-OS boot; it is
  now pinned as `[pin."openarmboot"]` and read-only (nothing vendored). Layer by layer, what it offers and what piano already runs:
  `docs/upstream-openarmboot-2026-12-07.md`.
- Adopted: `make -C firmware/selector parity` (`03a11f21`) compiles `firmware/selector/bootflag.h` next to upstream
  `include/openarmboot/bootflag.h` and compares them over every byte, every writer request and 64 selector input combinations:
  **9881 checks, 0 failures** on `mac-lan` (10:2x). And `tooling/openarmboot/spec-check.py RECORD.json` (`e91fcc77`) reads our ESP
  manifest out of a build record, scores it against spec 01, and then runs upstream's own validator. On `ul141-gpuview.json` both
  agree on exactly two hard errors: our `android-default` / `macos-default` entry actions are not in spec 02's five-action vocabulary
  (a persistent default is a writer request, 4 and 5). Everything else it prints is a v1.0 key we do not write (`[control]`, `role`,
  `guard`, `health_milestone`, `rollback_id`, the `/EFI/OpenArmBoot/armboot.toml` path).
- The single idea worth taking next: spec 02 5.3's pre-OS guard FSM with a rollback payload. We arm and clear `0x4A` from macOS
  (k27 0063) but the ESP has no last-known-good entry, so a bad build still needs a person. Upstream states the invariants we lack:
  write `0x58` so the next manual power-on is not locked out, verify the rollback payload exists before choosing it, and shut down
  instead of parking in fastboot below 3600 mV.
- Reproducibility, measured: `PIANO_KC_ONLY=1 K273_ROOT=k27 tooling/k273/build-k273-image.sh` at `d4ffa252` reproduced the installed
  collection **byte for byte** (`17cae9e2...`, `mac-lan:logs/ul150-kc-control.log`). Two inputs were missing on the build host and are
  restored or recorded: `piano-boot.dtb` (pinned `50636eff...`) and the inputs directory itself (now a symlink into `~/Codex/dp2-main`);
  the 27.3 root triple is gone from both machines, and the control proves the collection does not need it.
- Blocker found, upstream's, not ours: `main` and `upstream/main` cannot build the collection at all - `NativeUfs.cpp:64` includes
  `StoreWindow.h`, added by upstream `ed84c31f`, and that header exists in no revision of either repository. It is the Data-store write
  gate, so we do not invent it. ul150 therefore builds on `codex/ul150-lineage` (= `d4ffa252` + `6a770218`, the keystore package,
  descriptor and kext-list row taken from `0b329967`), which is pushed. Full write-up:
  `docs/results-2026-12-07-upstream-nativeufs-includes-a-header-no-revision-has-and-ul150-builds-on-the-old-line.md`.
- Two gates touched: `0b329967` repoints the stale `piano-thermal-adc-s` row in `tooling/k27/args-governed-defaults.txt` (it stopped
  every build from main). Still red and needing a decision, not a rename: `test-repo-manifests.py::test_patches` against the six
  duplicated `patches/k27/00NN` prefixes (0083/0085/0086/0087/0088/0089).
- WIP preserved: the uncommitted `--carried-store` builder work conflicted with the merged `build-k273-esp.py`, so it is parked as
  `~/Codex/backups/carried-store-2026-12-07.patch` and `logs/carried-store-2026-12-07.patch` (153 lines, unfinished, its own test in
  `tooling/persist/test-k273-only.py`).
- Running now: the keystore collection on `codex/ul150-lineage` (`mac-lan:logs/ul150-kc-aks.log`). Next once it is green: the ESP set
  from `--base out/persistent/ul141-gpuview.json --entry macos --switcher --root-part linux_rootfs --kc out/k27/kc-ul150-aks.bin
  --adt out/adt/piano-k27-ul113a.adt` (confirm `kc_natives` 29 to 30 and `com.unixnu.driver.AppleKeyStoreState` present), the
  `maint-session.py` write round, then `tooling/native/widget-gate-check.ps1 -Minutes 10` for `KB1 true / KB2 inGracePeriod /
  KB3 ClassA` and `BLOCKED 0`. Also still open from the previous round: the `-Fullscreen` white-control arm, the flip-drain plan 1,
  `piano-boot-quiet` never installed, the touch-axis finger rerun, and the acceptance table recompute.

## 2026-12-07 05:1x a fixture arm that was never asked: Safari drops the query on a file:// URL, and what the first arm that ran said

- The GitHub sign-in the owner saw (`http://127.0.0.1:3901/?code=...`) was Git Credential Manager's GitHub OAuth
  (Chrome history at 02:41, `client_id=0120e057bd645470c1ed`), provoked by an HTTPS `git` operation against
  `https://github.com/UniXNU/UniXNU.git` in the `D:\Temp` clones used for the FD-patch hunt. Both that repository and
  `apple-oss-distributions/xnu` answer an anonymous `ls-remote`, so nothing was needed: no credential was stored
  (`cmdkey /list` has no GitHub entry), and the callback's listener had already exited, which is why the page came up dead.
  Every remote of this repository is SSH and `gh` is not installed here; `credential.https://github.com.interactive=false`
  is now set globally so a future HTTPS fetch fails instead of opening a browser at 03:00.
- Windows is usable again for the install path: `maint-session.py`, `fetch-chunks.py` and `test-persist.py` no longer die on
  `import fcntl` (e5e86c2e). `maint-session.py --list` and `test-prepared-maint-image.py` pass here; the pad2, pool, k273-only,
  data-store and partition suites still spawn POSIX helpers and stay the `run-tests.sh` job.
- A set carrying `native-gop-display-damage=0` was built, copied, and abandoned at phase 0: that value is in the daily
  profile's forbidden list with a measured round behind it. No boot of it happened; the ledger wording that invited the repeat
  is fixed (2e057aa6, docs/results-2026-12-07-the-damage-arm-was-about-to-be-re-armed-for-a-question-already-answered.md).
- Why `overlay-controls-check.ps1 -Backdrop` graded UNKNOWN twice: `open -a Safari "file:///...?pause=9000&thin=1"` reaches
  Safari as the bare path - the query and the fragment both go - so the clip never paused (the fixture's own status line read
  `playing ... t=29`), `gop-shot` refused the moving scanout, and the grader found no thin tints because no arm had been asked.
  The leg now stages one copy of the fixture per arm with its parameters baked in (`window.PIANO_PARAMS`; a real URL parameter
  still wins), and one array-literal precedence bug fell out with it: inside `@(@('thin', 'pause=' + $PauseMs + '&thin=1'))` the
  comma binds tighter than `+`, so the element arrived as the bare `pause=`.
- The first arm that actually ran is a result, not a tooling note: `logs/ul143bk-overlay.log` 03:52 grades
  **PASS - both bars are on the panel over the clip (red 16112, green 16960, ratio 1.05), glyphs included**. A page's own
  overlay chrome and its white glyphs do reach the glass on the installed set, and the `backdrop-filter` bar is not the one
  that disappears. `osascript` is not a way to navigate Safari here: telling Safari to set a URL hangs on Apple Events
  consent, which is a hand at the keyboard.
- Next: the backdrop pair from `ul143bk2` (in flight at the time of writing), then the same staging for the other legs that
  open this fixture with a query (`element-fullscreen-round.ps1`, `control-on-panel-check.ps1`), then the widget supply
  question: `CalendarWidgetExtension` never starts and `widget-host-check.ps1 -Fix` does not start it
  (`logs/ul142fix1-widget-host.log`, 03:26).

## 2026-12-07 03:0x dp2 build: the pianoPkg series is fixed, the UniXNU series and the k27 baseline are not reproducible from public pins

- Fixed and pushed: `firmware/patches/0008` re-cut onto `piano-uefi 31545f9` and `0007` set aside as obsolete there (`9fc0c325`), so
  `setup-mu.sh` now clears the pianoPkg stage it used to die in. Evidence and the porting rule:
  [results-2026-12-07-the-pianopkg-series-meets-the-pinned-piano-uefi.md](docs/results-2026-12-07-the-pianopkg-series-meets-the-pinned-piano-uefi.md).
- Blocked, with evidence in [results-2026-12-07-what-the-dp2-pins-reproduce-on-a-clean-host.md](docs/results-2026-12-07-what-the-dp2-pins-reproduce-on-a-clean-host.md):
  (1) `firmware/patches/unixnu/0010-0012` do not apply at the pinned `UniXNU d830d23b`, and `0010`'s pre-image blob `5224243` is in no
  commit of `UniXNU/UniXNU` (1839 commits, all refs) - so the FD needs the UniXNU revision the dp2 reference build used;
  (2) the 27.3 relink needs a k27 baseline whose `patches/xnu-12377` applies; it does not take Apple tag `xnu-12377.121.6`
  (`ac9718f`) at `0001-their-21-patches` (`make_symbol_aliasing.sh:34`, `config/MASTER:328`), and our old tree is a third variant.
- Still true and reusable: pins 28/28 materialised, the 27.3 Apple inputs verified pin-for-pin, `kernel-k27-0066-native.macho` rebuilt
  in `~/Codex/k27-tree` tonight, dp2-main switched onto branch `dp2-line` = the fork's `main`, and the Mac's stale local `main`
  contributes nothing the fork lacks.
- Next: ask upstream for the two bases (UniXNU commit for `0010-0012`; the Apple revision behind `patches/xnu-12377`) and, while that is
  open, build and host-test the dp2 `package/*` drivers and kext set, which does not need either kernel rebuild; the installed FD and
  kernel keep working, so the acceptance ledger can run against a driver-level dp2 update without pretending the kernel line is done.

### Ops state at hand-off (03:1x)

- Nothing runs on the Mac any more: the retry/build helpers under `/tmp` were removed after six of them turned out to relaunch themselves
  (the heredoc terminator landed inside the file, so the launch line became the script's last statement; `prep2.sh` had reached 2798
  iterations). Write helpers from a file or with `printf` lines, and re-read the file with `tail` before launching it.
- `~/Codex/k27-tree-dp2` is a staged baseline that is deliberately left unpatched: pinned k27 entry tree, clean Apple
  `xnu-12377.121.6` (`ac9718f`) at `out/k27/xnu`, plus `out/k27/kdk-notb` and `out/x12377` reused from `~/Codex/k27-tree`.
  The Apple source is also at `/tmp/xnu-12377.tar` (92 MB, from `apple-oss-distributions/xnu` tag `xnu-12377.121.6`) and
  `D:\Temp\xnu-12377` on the Windows host, so it does not have to be fetched again.
- `/tmp/dp2-build.log` had its 2798 duplicate `prepare rc=1` lines filtered out; the surviving tail is the real sequence.
- Disk: 28 GiB free on the Mac; a from-source kernel needs the cleanup of `~/Codex/upstream-tip/out/{persistent,root-shim}` decided first,
  and that decision follows the inode check recorded in the section below.
## 2026-12-07 02:5x dp2 build host stood up; a derived-cache deletion that was really one aliased copy, and the recovery

- Mac build host for dp2 is live: `~/Codex/dp2-main` (merged main `aca3432b`), brew nasm/mtoc/acpica installed, `~/.config/piano/env` supplies
  `PIANO_K27_TREE=~/Codex/k27-tree` (the baseline series 0001-0054 the dp2 patch files apply onto) and the Novatek firmware dir; check-host reads
  0 FAIL. `scripts/fetch-pins.py` is running; the Apple inputs come from `tooling/repro/fetch-ipsw.py` (the SKILL toolkit), queued next.
- Incident, recorded honestly: freeing disk, `rm -rf ~/Codex/upstream-tip/out/inputs` removed 42 GiB that looked like the second of two copies.
  It was the only one: `~/Codex/native-main/out/inputs` was a SYMLINK onto it, so the earlier `rsync -c` identity check had compared the directory
  with itself. The rule this teaches: `ls -ld` both paths and check inode/link BEFORE deleting any "duplicate"; a size-identical pair can be one directory.
- No unique data is lost, all re-staged or re-fetchable: the canonical Apple 26C5035r inputs live in `retained/apple-26C5035r` (32 GiB, decrypted
  AEA dmgs with hash sidecars) on this machine; the seed base for the installed store (`b2583ea517732505`) survives on the Mac at
  `~/Codex/piano-esp/out/base/b2583ea517732505/` (base.json, kernel.macho.trustcache, scratch-data.img), and its trustcache/scratch-data were copied
  into `dp2-main/out/inputs` as real files that same night. `piano-boot.dtb` survives at `out/inputs/piano-boot.dtb`. The full set regenerates anyway from
  Apple via `tooling/repro/fetch-ipsw.py`, which is the supported path for any second device.
- Free space went 21 to 60 GiB with that deletion; the planned dp2 build reuses the retained copies rather than re-downloading where hashes match.
- `native-main/out/inputs` is now a dangling symlink by the same mechanism; native-main is a frozen lineage and nothing must rebuild through it untouched;
  its unique build outputs were never in the deleted directory (they live under out/persistent, out/k273, out/installed, untouched).

## 2026-12-07 01:4x main merged to upstream v0.2.0-dp2 (223b22cc, reference build w49-r5u9d); the upstream boot selector replaces the switcher research branch

- `git merge lenzhang/main` landed as `dda76f3a` (731 upstream commits). All 42 conflicted paths resolved to upstream except `.gitignore` (union);
  that makes `package/*` (kexts), `configs/userland.toml`, `tooling/persist|userland|k27|k273|bootimg|metal` the dp2 line. Windows-side tests green
  (`test-leg-paths`, `test-flipcheck-verdict`); the two python host tests that need POSIX are the upstream `run-tests.sh` job, not Windows ones.
- Everything this fork added since the last merge is kept on branch `codex/line-2026-12-07-pre-merge` (= `b899302f`), and the line-level inventory of
  what upstream does NOT carry is inventoried in `out/merge-2026-12-07/miss-*.txt`. Re-apply candidates that the acceptance legs actually grade:
  the audio late-stop run-counter (`late_run`/`piano-audio-guard-recover`, AudioLive.c), the Adreno tunnel/hold-line observability
  (`native_adreno_hold_line`, `native_adreno_tunnel_opens`), and the touch boot-arg block (`piano-touch-panel/raw/reread`). None exist upstream by symbol search.
- What dp2 fixes overlap with our open rows: touch going dead at rest (upstream keeps fast reads while the controller interrupts - same family as our axis complaint),
  GPU locked at 160 MHz when one thermal path dies (their per-path tolerance), mic silent (`piano-audio-mic-quad=0`), PD charging stuck at 0.2 A, the on-screen
  keyboard, and NAM `bac0381f` (Electron ES 3.0 GPU acceleration, shader cache across boots) - the last one is the most likely jump for the Safari/bilibili feel.
- The objective multiboot answer is upstream, not our selector: `docs/STATUS.md` marks the firmware boot selector on `boot_a` as Works (installed), quiet build,
  boots with no keyboard cover, verified 2026-12-01; `firmware/bootmenu/` is a graphical macOS/HyperOS/Ubuntu picker (docs/switch-apple-ui.md), UniXNULib maps the
  choice, and c17.3 (built, tablet verification pending) adds the in-macOS OS switch and Startup Disk. Our two tablet-menu FAIL rows should be retired by flashing
  their selector, not by our selector-r1 RAM gate - which the 12-07 note already proved cannot be taken unattended.
- Known-issue match worth remembering: upstream counts an early-boot freeze returning the tablet to fastboot in 3 of ~50 boots (12-06), which is the family our
  morning mystery (board parked overnight, back at 08:5x) belongs to. Round-6 kernel commits are not linked into the release kernel yet.
- Tooling consequence to handle before the next build: upstream `maint-session.py` is their reference-device-gated installer, ours (ECID-aware, resume guard,
  selector-r1 hooks) is on the pre-merge branch. Reconcile before building the dp2 ESP for THIS unit; until then the installed ul141 line stays as it is.
- Next, unattended, in this order: `bash tooling/repro/check-host.sh` on mac-lan; diff the dp2 ESP layout against our installed one; build the dp2 line on the Mac;
  then a planned write (authorized: the owner said flash freely, no re-asking) to the dp2 boot_a+ESP, keeping HyperOS OS3.0.309.0.WPYCNXM on the other leg,
  and re-run the acceptance queue there - including the upstream selector legs for both switch directions.

## 2026-12-07 01:2x the quiet legs run on the recovered boot: the flip row closes, the thermal feed is real, and the ledger learns to read the last run

- The board is back on the installed line on its own (bootflag 0, PianoTouch active); no writes were involved. The resident console recovered with it
  (`logs/usb-console/resident/com-1207-0113.log`); a duplicate supervisor started last night was stopped after confirming the old tree owns the ports.
- Touch flip row PASSES with the instrument fixed: the orientation line reaches only the serial console (on-board unified log carries 0 kernel matches
  on a boot the capture recorded in full), so `touch-flip-check.ps1` now reads the resident capture first (`ul141-flipcheck.log` 01:24:33 PASS, Y 1 / X 0,
  as this BOE glass is mounted). `acceptance-summary.ps1` grades that row on the last run, not on every stale FAIL in the file system.
- Thermal feed row PASSES (`ul141b2-thermalfeed.log`): rounds 190->284 over 470 s, 466 LV rows since boot+120 s, none hard-limited. It needs `-Console`
  pointed at the resident capture; the cold-round capture it picked by default predates the boot.
- Widget row re-graded on this boot: `hosts: calendar=0 chronod=1 notify=1 seservice=1` and plate ink 2348 = placeholder - NO SUPPLY stands, and the
  supply probe itself was fixed (Windows OpenSSH drops the remote quotes, so its printf printed `%s`; hosts are now counted one ssh word at a time).
- The switch rows were a naming miss, not a gap: ul141acc2 ran both PC round trips green (`1206-225444..230038-to-macos`, target checks PASS);
  read the ledger with `-Prefix "ul141,ul141acc,ul141acc2,ul141-gpuview"`. Open rows now: 31.
- Morning queue (09:00 window or the owners standing offer of audio): `fullscreen-audio-round -Tag ul141 -NowAudio` (D died only on the hour guard),
  `fullscreen-leg`, the two overlay arms with `-Audio`, the streamed-clip arm (`-Mse`), `element-fullscreen-round -FlipAB`. The press-driven arms
  (real page bar, element fullscreen presses) still need the owner finger or a diagnostic RAM line; the selector re-pack is the unattended path there.
- Owner check owed from the icon work: does bilibili still hide its white controls on this boot (30 s trial window), and does the 自动 label sit visible?

## 2026-12-07 01:1x the icon family lands to the quantum, the ladder gained the SVG-at-alpha cells, and two probe pages disqualified themselves

- New leg `icon01` PASS: `ink-ladder-check.ps1 -Page tooling\native\assets\icon-ladder.html -Spec "control,...,bili full" -Cols 4 -Rows 3 -InkFloor 300`
  grades the exact bilibili control mechanisms (span wrapper, CSS-sized `svg viewBox`, `path fill=currentColor` at .8) on a static page:
  all twelve cells reach the panel, every .8 cell measures 204 = 0.8x255 (`logs/icon01-ink-ladder.log`). The tool now takes
  `-Page/-Spec/-Cols/-Rows/-InkFloor`; defaults unchanged; `tests/test-leg-paths.ps1` green.
- The `opacity:.6` leaf and `mask-image` cells that `ink-ladder02` recorded at ink 0 paint fine on the installed line now
  (153, 255) - that fast-path family is closed by the set this board runs, and the ladder will say so on every future boot.
- Self-detection: the first two rounds missing cells were the probe grading itself - the label CSS `.cell span{position:absolute}`
  grabbed the probe wrapper spans (text inside a span also "vanished"). Asset fixed to a `.lb` label class. A desktop gop-shot
  needs Safari closed first: the restored tab replays the trial clip and gop-shot refuses moving frames by design.
- Plate re-shot (`logs/alpha-desk-0903.png`): placeholder art on the panel under working vibrancy - unchanged, supply row stays
  (PlugInKit never launches the appex). Glass effects are out as a cause for both symptoms.
- The live-page check is now the only open half of the controls row: scripted press legs cannot raise the bar on this line and the
  unlogged page swaps its controls for the login wall at 30 s, so the row waits on the owner reopening bilibili on this boot.
  Written up in `docs/results-2026-12-07-the-web-icon-family-fits-and-two-of-its-three-first-fails-were-the-page-grading-itself.md`.

## 2026-12-07 00:4x the panel is measured fresh and alpha-exact, the real-page arm is disqualified, and the queue that never ran is running

- Translucency is not the defect, now twice over. `daily-checks -Ramp` graded twelve shots of the page's own alpha ramp:
  alpha 0.2/0.4/0.6/0.8 come back at panel 0.20/0.40/0.60/0.80, worst error 0.00, exponent 1.00
  (`logs/ul141queue2-A.log` 00:07:50). Independently, bilibili's own `rgba(255,255,255,0.8)` label measured 207 on the
  panel where arithmetic says 206 (`out/shots/lum.py` over `out/shots/alpha-desk-1206-2332.png`). Freshness was read the
  same way: a 1 Hz clock page showed the wall-clock epoch that `date +%s` reported at the capture
  (`out/shots/clock-warm.png`), and an idle desktop gives one distinct hash across ten shots
  (`logs/stall/idle-desk2-1206-233858`) - so identical shots mean a still page, and only that.
- Calendar plate: `seserviced` is registered and running, chronod was restarted, and `CalendarWidgetExtension` is still
  0 while the plate's ink sits exactly at the placeholder's 2367 (`logs/w-cal-fix1-widget-host.log`). The chain stops at
  PlugInKit never launching the appex, which is earlier than the App Intent 30 s timeout blamed on 12-06. The acceptance
  row was rewritten to grade the extension and the ink rather than a `WidgetRenderer` that stock macOS does not run
  either, and reads `missing` until `widget-host-check.ps1 -Tag ul141-widget` runs.
- `control-on-panel-check.ps1` could not grade anything until now: millisecond click epochs against second shot epochs
  (44d69cd3) and, before that, an scp source split into two arguments (e2dd7c80). With both fixed the arm still cannot
  be used against bilibili: the unlogged trial ends at 30 s, `BTN 10` at the layout pass becomes `BTN 0` at every graded
  eval, and the shots show the 登录 plate. Its FAIL rows are not evidence, and `-FlipAB` in `daily-checks` is built on
  that arm (daily-checks.ps1:545-552), so the flipped/copied pair inherits the disqualification. Details in
  `docs/results-2026-12-07-the-panel-is-fresh-at-one-hertz-...md`.
- `logs/ul141queue.log` looked like a queue that listed legs and gave up: `& $script @args_` binds an array splat
  positionally, so `-Tag ul141` landed in the callee's first parameter (`SshPort=ul141`) and legs A-J died in a second.
  `logs/ul141queue2.ps1` hands each leg to `pwsh -File`; started 00:03, A exit=0 (shutdown tail FAIL, class A policy
  PASS, ramp PASS, flip flipped FAIL / copied UNKNOWN), C running when this was written, J ends the queue.
- Write preconditions re-checked against the worktree rather than memory: `boot-a-combined-ul18-sealed.img` 624535ff...,
  `ul128-switcher.img` d68df6a7..., rollback `boot-piano-macos-persistent-v6-sealed.img` df6d5a18... and
  `retained/backups/persistent-boot-20261128-092655-v3k3hmv5/boot_a.img` 7c444a2d... - all four hash-match
  `docs/write-plan-2026-12-05-ul128-switcher-and-selector-boot-a.md`. `tooling/native/selector-r1-probe.ps1` is finished
  (2e3d78ab): it names whether the RAM boot parked in a piano-uefi fastboot, stayed in ABL or left nothing, and reboots
  onto the installed `boot_a` on every failure path. built, to be run.
- Next, in this order, once leg J frees the board: selector R1 over COM5 with no writes; if it passes, the `boot_a`
  write through `maint-session.py ... --selector-r1 BOOT_SHA ESP_SHA` per write-plan section 2.3 with the ESP hash taken
  from `maint-session ... map backup --dry-run` off the medium; then `device-switch-round.ps1` both directions twice and
  a fresh `ul129acc` cold set. One hand-waiting item is on the glass: a Safari privacy sheet (设备并收集数据, 不允许/允许) is up over the page and a
  scripted press cannot dismiss it. The injection argument is `ln=1` (package/PianoTouch/TouchInject.h), not anything
  named piano-touch-inject, and `configs/daily-boot-args.json` forbids it in a daily profile on purpose - with a scripted
  frame driving the pointer no touch leg measures the glass, `daily-checks.ps1:160` voids its own axis verdict and
  `acceptance-summary.ps1:271` fails the record - so the installed line drops it. Scripted-press legs (the real-page bar
  arm, the element-fullscreen press, the touch flip) therefore need the owner's finger or a diagnostic RAM line, and their
  `missing` rows say that rather than pointing at a defect.

## 2026-12-06 23:2x three cold boots and two PC-side switch rounds pass on ul141; the tablet-decided switch fails for a reason that is already documented

- ul141-gpuview acceptance so far: `cold1/2/3` PASS (marker MD5 read back, boot time advanced), and both PC-side round trips PASS in all
  four legs (`logs/switch-rounds/1206-2254*`..`1206-2305*`, HyperOS still `OS3.0.309.0.WPYCNXM`, `slot a: successful=yes retry=6`).
- `device-switch-ul141acc2dv1-android` FAILed at 23:14 (`HyperOS did not come up, the flag did not reach the selector`): the flag was
  written and read back as `0xa1: default macOS, next boot once: Android`, and the board came back into macOS eight minutes later. This is
  the condition recorded in `docs/results-2026-12-05-the-installed-boot_a-carries-no-selector-so-the-one-shot-flag-has-no-reader-and-the-switch-goes-through-the-pc-side-boot_a-swap.md`:
  the installed `boot_a` (`df6d5a18...`) is the v6 persistent loader with BootShim + FD only, so the one-shot SDAM flag has no reader on the
  device side. Making the tablet decide for itself means packing the selector into `boot_a`'s kernel field (`tooling/switch/pack-selector.py`)
  plus the FD patch its menu actions need, and flashing that - a persistent write on the previously attempted `--selector-r1` gate, not a
  leg that can be re-run.
- Three bugs in the acceptance record itself, all fixed and host-tested: PowerShell names are case-insensitive, so the tablet-menu loop's
  `$d` wiped the repo root in `$D` and the skin-feed row claimed there were no console captures while four were on disk (it reads PASS now);
  a pass with any ssh refusal crashed on `$chHits.Count + ' ssh refusals'` (int + string converts the string); and `ReadAllText` threw on a
  log the runner still holds open, which is why the record died mid-write at 23:1x.
- A queue is wired to the acceptance runner and starts the moment the board is free: `daily-checks -Tag ul141daily2 -Fullscreen -FlipAB -Ramp`,
  the real-page white-control verdict with the `@file` harness, the widget supply experiment (`seserviced` + chronod restart), the churn audio
  arm, the GPU thermal feed, the carrier ledger, the touch flip, element fullscreen with both flip arms, the backdrop arm, and one more cold
  boot so the restart-budget row quotes `kern.bootargs`.

## 2026-12-06 22:5x two translucent complaints, two different problems: the widget plate is missing supply, and the cold round stops waiting for a bite that cannot come

- Panel shot taken without a hand on the tablet (`/usr/local/bin/gop-shot` over ssh, `out/shots/glass-desk1.png`, 3200x2136). The calendar plate is not a lost repaint: it carries ChronoCore's own placeholder art (dashed grid, circle with a minus), which is what the desktop
  shows when a timeline never arrived.
- Corrected a wrong conclusion of ours with a stock Mac: macOS 27.2.1 / 26B131 on `mac-lan` has the same `CoreServices` widget inventory
  (`WidgetKit Simulator.app`, `WidgetRenderer_Activities.app`), no `CoreServices/Widgets`, and the same nine `chrono|fuse|widget`
  PrivateFrameworks including `FuseBoardServices` and no `FuseBoard`. Apple ships no Default-domain `WidgetRenderer` on macOS either, so
  "our system volume lacks the content host" was wrong: on macOS the widget's own `.appex` process is the host, and the tablet runs
  eighteen of them but never `CalendarWidgetExtension`.
- Where the chain stops: chronod waits 30 s on `LNFetchOptionsDefaultValueConnectionOperation` (`INCWidgetIntentProvider ... Failed to load
  default values`, `LNConnectionErrorDomain Code=1014`) and then parks the widget with `Lazy refresh timer fired - no pending work`. On the
  Mac that connection is answered by `/usr/libexec/seserviced`; on the tablet the binary, the LaunchAgent and the `gui/501` job are all
  there with `active count = 0, state = not running`, and `launchctl kickstart gui/501/com.apple.seserviced` brings it up and keeps it up.
  `tooling/native/widget-host-check.ps1` now reports that supply state and takes `-Fix` to start the job, restart chronod and ask again.
  Written up in `docs/results-2026-12-06-the-widget-content-host-is-the-extension-itself-and-the-calendar-is-stuck-on-app-intents-defaults.md`.
  Built, to be run: whether a live `seserviced` actually gets content onto the plate.
- The bilibili controls are not that problem (WebKit content, no App Intents in the path). The blocker for grading them was the harness
  losing its probe script through ssh + a nested `sh -c`: `-E` now also takes `@path`, new binary `21374b07e05265fa20889928a9689c4b8d2171751e37e9a017ea77f07d272215`
  recorded in `artifacts/ARTIFACTS.md`, pushed as `e2cd995f`. The real-page verdict is the first leg to run when the board is free.
- `ul141acc-cold2` in `door` mode spent its whole 1500 s waiting for a boot-guard bite that cannot come on a boot that reached healthy
  (`sysctl machdep.piano_boot_guard` answers `healthy ... holders guard; 118 pings, longest gap 10.0 s`). The leg now reads that line and
  closes in about 2 s with it as the reason (`607892cf`, verified on the tablet at 22:43). The suite is resumed with `detached` for cold2
  and cold3 (`logs/ul141acc-resume.log`): cold2 PASS 22:47 (marker `d13746c5...`, boot 1796568385 after 1796568209), cold3 running, then
  the two switch rounds, the device-side menu rounds and the dirty hard reset.

## 2026-12-06 22:1x the GPU sandbox was the door: one boot argument and the hidden seed copy, and Safari paints all 15 primitives

- Installed set is now `ul141-gpuview.img` (`26069e64...`), `ul140-failover600.img` plus `sheng-gpu-addon=1` and nothing else: the k27
  kernel shows `/private/var/ngpu/addons` as a read-only bindfs union view over `/System/Library/Extensions`, the one plugin directory
  GPUProcess.sb may map, and `/Library/GPUBundles` (searched first by IOGPU) is hidden on the store, so sandboxed helpers load the very
  same plugin bytes (`630786a49a455274...`).
- Proof on this boot and after a normal restart (202 s down): `ink-ladder-check.ps1` = `all 15 primitives reach the panel`, was
  `4 of 15`; `tooling/native/gpu-view-check.ps1` = five legs green; bilibili's white header icons show with no pointer on them.
- Found on the way: `check_store_size` refuses the installed store (117735999) because `common.DATA_LAST` predates this tablet's ESP
  being appended at LBA 124289792 (linux_data then ends at 124289791). `build-k273-esp.py --carried-store` keeps the recorded window
  (24b63d0d, test added); `c0310e23` reads the flip counters from the resident console capture.
- Still open, unchanged by this fix: desktop widgets have no content host at all (`FuseBoard.framework` and `WidgetRenderer` are not on
  this system volume, `chronod` logs `[com.apple.chrono:placeholder]`), the owed rows listed below (touch ud/lr, the shutdown stall, the
  fullscreen audio arm, flip A/B, `acceptance-summary -Prefix ul141`), and the harness `-E` leg that has to take its JS from a file.
- Written up: `docs/results-2026-12-06-the-gpu-sandbox-was-the-one-door-between-safari-and-the-adreno.md`.

## 2026-12-06 21:0x native apps reach the glass, the whole native chain paints every group, and the four web primitives are now WebKit's own problem

- The wall that closed off layer-tree work is retired: a binary exec'd over ssh never draws, but `launchctl asuser 501 open <bundle>.app` does. Instruments added: `tooling/native/ink-host{.ps1,/main.m,/build-on-mac.sh}` (16 graded cells: eight CoreGraphics primitives into the window's own surface, eight CoreAnimation groups), `tooling/native/cg-alpha-headless.m`, `tooling/native/cg-surface-alpha.m`.
- On `ul140-failover600.img`, minutes apart on one boot: `ink-host-check.ps1` says `verdict: all 16 primitives reach the panel` (153 for a .6 group, 163 for nested .8x.8, masks and blend isolation exact) while `ink-ladder-check.ps1` still says `4 of 15 ... 2 opacity .6, 3 parent .6, 10 mask-image, 15 blend screen`. Also ruled out this turn: the flip-vs-copy display choice (`machdep.native_gop_flip_lossless=0`, verdict unchanged, value restored), CoreGraphics' rasteriser on this board (byte-identical to the build Mac, both in malloc and in IOSurface memory).
- Written up: `docs/results-2026-12-06-a-native-app-reaches-the-glass-and-every-coreanimation-group-arrives.md` and `docs/results-2026-12-06-the-cpu-paints-every-group-on-this-board-into-malloc-and-into-a-surface.md`. Pushed as `365a34b7` and `75c76e33`.
- Open defect, unfixed and unproven as the cause: the sandbox denies `com.apple.WebKit.GPU` the `file-map-executable` of `/Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/...`, so Safari's GPU process never loads our Metal driver while any uid-501 process does (`piano-metal-devices` answers Adreno 830 + acceleratorPort). IOGPU's second search path is `/System/Library/Extensions` and `/System` is a read-only snapshot; the GPU xpc carries no `.sb`, so the profile is compiled in. Fixing it means a system-volume change, not a file copy.
- Desktop widgets are a content-host gap, not a paint gap: `widget-host-check.ps1` reports `NO CONTENT HOST`, chronod is alive with `widgets 3` and finds the Calendar extension, but nothing ever launches WidgetRenderer; `FuseBoard` is absent from the image (only `FuseBoardServices`) and chronod repeats `AppleKeyStore ... 256`.
- Rows still owed on this set: touch ud/lr re-measure (stale boot), the `>60 s` shutdown stall, the fullscreen-churn audio arm that fed 0 periods, the flip A/B counters that print `UNKNOWN flips=? cursor-copies=?`, `acceptance-summary.ps1 -Prefix ul140`, and `control-on-panel-check.ps1` on a real page.

## 2026-12-06 20:0x installed set ul140 passes the whole round list: cold1/2/3, sw1/sw2 both directions, dirty hard reset back in 61 s, restarts 99 and 146 s



- `logs/ul140acc-rounds.log` ends `rounds done, failures=0`: three cold boots each wrote a marker on Data before the restart and read the same MD5 back with the boot number advanced, and both switch legs went macOS -> HyperOS -> macOS through `boot_a` (sw1 marker a70ed0ee..., sw2 marker 42bd4f09...), ending with `slot a: successful=yes unbootable=no retry=6`.

- `logs/ul140acchard1-hard.log`: writer at 2000 lines, console `reset` (no sync, no unmount), board gone in 5 s, same macOS back in 61 s, writer file 2117 lines, every ul140 marker readable. Silicon-level case still needs a boot with `piano-boot-guard-ping=0`, which no published image has.

- Restart on the same set: 146 s and 99 s, `pass=2 fail=0`, no failover used (`logs/ul140nr2-normal-restart.log`).

- Running now: `daily-checks -Tag ul140daily1 -Fullscreen -FlipAB -Ramp`. Then `gpu-device-probe`, `widget-host-check`, the touch legs (injected, so unattended), the audio graph in the daytime window, and `acceptance-summary -Prefix ul140`.

- Details: `docs/results-2026-12-06-the-installed-set-ul140-passes-three-cold-boots-two-switch-rounds-a-dirty-hard-reset-and-two-restarts.md`.



## 2026-12-06 19:3x installed set is ul140-failover600 (279a3619...): a normal restart self-heals in 99-146 s, and the round that said FAIL-4 had never waited for the board to go down







- Control experiment settled the restart question: with `piano-restart-failover=600` the board still came back at 146 s and 99 s (`logs/ul140nr2-normal-restart.log`, `tally: pass=2 ... fail=0 of 2`), so 100-150 s is this board's own restart time and the two FAIL-4 readings were the fixed 100 s floor, not 0079 saving the board. 0089's swapfile wait was patching the wrong hole.



- Harness fix, hardware-verified: `normal-restart-round.ps1` now grades the edges (`Wait-Down` then `Wait-Back`, span measured from the command, PASS still needs `kern.boottime` to move), because `Wait-Back` returns `macos` the instant ssh answers and the old boot is alive right after `shutdown -r now`. That single-sample bug produced one bogus `PASS self-healed in 0s` and one bogus `FAIL-2`. A board still answering 150 s after the command is now its own grade, FAIL-6. Tests: `test-restart-edges.ps1`.



- The tablet was unbootable for a while through no fault of its own: ABL's retry budget hit 0 (`unbootable no / retry 0 / successful no`), every write round died at maint-session's door, and `slot-rearm.ps1` only reached for `--set-active=a` when unbootable read yes. It refills at retry 0 or 1 now, verified: 0 to 7, unbootable cleared, macOS back by itself. Test: `test-slot-rearm-door.ps1`.



- Owed on this set (they PASS on ul138, `logs/ul138acc-rounds.log` ends `rounds done, failures=0`, and the hard reset reads `DONE-HARDRESET` / back in 61 s): three cold boots, two Android-macOS-Android switch rounds, one hard reset. Then `gpu-device-probe`, `widget-host-check` (its scp pull only just got fixed), `daily-checks -Fullscreen -FlipAB -Ramp`, the two touch legs, `acceptance-summary`, and `control-on-panel-check` on the real bilibili page for the group-alpha symptom.







## 2026-12-06 19:1x asking the same question at CoreGraphics is blocked by two named things, not by the panel







- The PDF probe is built (tooling/native/assets/make-ink-group-pdf.py writes ink-group.pdf: plain rect, fill alpha .6, a form xobject with a /S /Transparency group at ca .6, and the same form without the group at ca .6, on a black plate with two corner marks). Preview renders PDF through CoreGraphics and its window does reach the panel, so this is the right instrument for "is the group buffer lost under CG on this bridge, or only in WebKit's tiles".



- Blocker one: a tool built on mac-lan and launched over ssh never puts a window on the panel, even though it runs to completion, reports the Adreno device, and survives every variation tried (launchctl asuser 501, sudo -u piano, bare binary, .app bundle with Info.plist, an NSApp run loop instead of a main-thread sleep, setActivationPolicy:Regular). open -a Preview on the same ssh session does show, so it is app registration, not the panel. ink-group-probe.m carries this in its header.



- Blocker two: Preview restores its own zoom and scroll, so the far corner mark leaves the frame and the probe box cannot be sized. Pin the view first next time.



- ink-ladder.py now finds corner marks as squarish blobs sitting on black (a global bbox is fooled by the sunset wallpaper) and takes --spec/--cols/--rows so any two-mark probe reuses it. The web ladder verdict is unchanged by the stricter detector: 2 opacity .6, 3 parent .6, 10 mask-image, 15 blend isolation are still nothing on the panel.



## 2026-12-06 18:3x 隐形白按钮有了判决：不是玻璃，是需要中间缓冲的那批画法整块丢失（opacity<1 / mask-image / blend isolation 到面板上就是零）







- 新仪器 `tooling/native/ink-ladder-check.ps1`：一页 15 格，每格一种画法，两枚角标（红=视口左上、蓝=右下）让 `ink-ladder.py` 自己在面板图上定位网格，不信页面给的坐标。首跑 `ladder02`：`opacity:.6` 的叶子格 max=0 ink=0、父层 `.6` 格 0、`mask-image` 格 0、blend isolation 格 0；而 `translateZ(0)`+`.6` 与 `will-change`+`.6` 都是 153（=255x.6，正确），`rgba(255,255,255,.6)` 也是 153，`backdrop-filter` 255，svg/text/gradient 全部 255。



- 结论的骨架：丢的是"要先做一层组缓冲再合成"的那些画法，而且是整块丢（0），不是 alpha 被乘两次；像素自己带 alpha 的和走合成器自带 opacity 的都完好。这正好是 B 站那条现象的形状：图标常驻 opacity<1 所以看不见，`:hover` 把它们提到 1 所以鼠标一到就出现。



- 还没做：真正的 B 站页面自己的 bar 要用 `control-on-panel-check.ps1` 量（`-FlipAB` 那条腿今天才第一次能跑）；日历那块的板级证据继续加：没有 WidgetRenderer、没有 `WidgetArchives`、没有 `~/Library/Caches/com.apple.chronod`，60 分钟日志里没有任何一次 renderer 拉起尝试，chronod 自己报 `unable to load FuseBoard` 与连不上 AppleKeyStore；`WidgetRenderer.framework/WidgetRenderer` 是断链（`Versions/A` 只有 Resources/_CodeSignature），`launchctl asuser 501` 那个路径回 `posix_spawn(): 2`。



- 又抓到一根同族的坏仪器：`widget-host-check.ps1` 的 scp 写成 `-o UserKnownHostsFile=($env:TEMP + ...)`，PowerShell 在参数模式下把它拆成 `-o`、`UserKnownHostsFile=`、`D:\Temp\piano-known-hosts` 三个参数，所以拉图必然失败、只能报 no panel shot。已改成预先算好的 `-oUserKnownHostsFile=$KH`，`tests/test-leg-paths.ps1` 现在把这种参数形状一起扫。



- 详见 `docs/results-2026-12-06-group-alpha-is-what-disappears-element-opacity-masks-and-blend-isolation-reach-the-panel-as-nothing.md`。











## 2026-12-07 evening upstream sweep (see the dated results file for detail)

- pull/14 ArmCpu SPI-IPI serialization adopted (`0879316c`): the patch pre-image matches our 0001-0007 chain exactly
  (28b1f548 -> f1f49b20), and the extended `test-armcpu-idle.py` passes on the desk Mac. Queued for the device: the relink
  kernel carries no armcpu series, so `machdep.armcpu_timer_stats` does not exist on the tablet and a storm cannot be read there.
- pull/10/11/12 are already covered by our tree; only their grant-list host test is new and it must be rewritten for our 0090.
- Translator 10,194 behind, adapter 243 behind: the Metal rebase is the biggest unclaimed upstream value, and it is the lane the
  composition/alpha and first-draw stutter live in.
- Board telemetry correction: `lvl=2 mhz=222 ... cap_mhz=1050 why=demand want=2 skin_ok=1` - demand ladder, not skin band.


## 2026-12-08 02:40 ul165-rtcline is on the tablet; the clip fix; the upstream merge (results file: docs/results-2026-12-08-boot-line-clip-rtc-cell-and-the-upstream-merge.md)

- On the tablet: `ul165-rtcline.img` (`5728a4b2436fa074`), written 02:16 in one unattended round (no key press).
  Data marker read back identical, slot a successful, `live args: MATCH`. `out/persistent/installed.json` is still
  stale (it names `ul141-gpuview.img`); the installed set is what `esp-write-round.ps1` logged, not that file.
- Clock: `piano-rtc=1` reaches the kernel now (the clip fix), but the calendar still starts 12.52 days early because
  the PMIC SDAM offset cell is stale and PianoPower - the only thing that rewrites it - is not installed on this unit.
  The remaining unknown is the RTC `count`; see the results file for the three ways to get it.
- Fixed and pushed (`4e5d048a`): the arguments read through `kern.bootargs` now take the head of the ADT tail, so a
  longer entry line no longer pushes `piano-usb-shell` out of k27 0066's 1023-byte clip. The y12u replay test that
  used to assert the refusal now asserts visibility.
- Merged upstream `db68336a` (`bc1bb7e2`, branch `codex/merge-upstream-1208` until the host jobs pass): slot-role
  display series + the dual-HEVC revert. `check-args-defaults.py`, `test-boot-args-length.py`,
  `test_gop_cursor_path.py`, `test_gop_initial_start.py`, `test-daily-args-gate.py`, `test-boot-quiet.py` pass on the
  mac; `scripts/ci/self-tests.py` is running (`logs/selftests-1208.log`). The merged tree is not on the tablet yet -
  the next ESP has to be built from it before any display claim is made.
