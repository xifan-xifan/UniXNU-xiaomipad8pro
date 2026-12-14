## 2026-12-10 04:4x the fastboot park has a name: ABL spent the A slot retry budget, and the login window was one missing preference

- Why the tablet stopped in fastboot after `shutdown -r +1`: `logs/fv-1210.txt` reads `slot-successful:a no`,
  `slot-retry-count:a 0`, `slot-unbootable:a yes`. ABL spends one retry on every boot of a slot it has never been told is
  successful, and macOS never tells it, so the seventh boot since `ul206-net188` was refused. `tooling/native/slot-rearm.ps1`
  is the right tool and it did refill the budget (`--set-active=a`, retry 7 read back), but its maintenance door did not run:
  `maint-boot` reaches the maintenance shell at `192.168.88.2:2323`, and this Windows host's UsbNcm adapter (ifIndex 23)
  carries 10.80.216.85/30, so it has no route to that link; adding an address is refused without elevation. Bit 54 of boot_a
  is therefore still unset and the budget is a fresh seven rather than permanent. The durable fix is to mark the slot
  successful from macOS itself (the same edit `slot-success-crc` makes: bit 54 plus both GPT copies).
- The tablet after that: `fastboot reboot` returned it to fastboot once (retry 0 then), the refill plus a second reboot left it
  with UsbNcm enumerated, no CDC-ACM ports, no fastboot device and no answer on the WiFi address - the maintenance RAM image
  is the state that matches (NCM without ACM). `logs/park-watch.ps1` hands it back with `fastboot reboot` when ABL reappears.
- The login window was not the password: `/private/etc/kcpassword` equals
  `private/piano-auth-backup-20261201/kcpassword-123456.bin` (sha-256 `bd8608de…9bfa`, the file our own
  `private/mkpw-123456.py` makes) and `dscl . -authonly piano 123456` returns 0, while
  `/Library/Preferences/com.apple.loginwindow` had no `autoLoginUser` key at all. Wrote `autoLoginUser=piano`,
  `autoLoginUserScreenLocked=false`, `askForPassword=0`; `pkill -x loginwindow` does not log in (console stayed root,
  WindowServer 83833), so the question is now only whether the boot path logs in, and that boot is the one that parked.
- What the pointer question actually needs: this boot both channels are silent - the cover answered only vendor frames
  (`alive at 1020 s` reads `keys 0`, `touch 0`, `mouse 0`, `irq high in 38331 of 38340 polls`, hall closed) and the touch
  screen read 120 frames/s of type 3 with `reports=0 downs=0`. `tooling/native/pointer-path-watch.sh` (new) prints the
  per-second deltas of `machdep.touch_native`, `native_gop_cursor`, `piano_keyboard_pointer` and `native_gop_gpu_presenter`
  in one column set, so a 40 s drag says at once whether the glass, the cover, the compositor or the host relay is the slow
  one; `machdep.piano_keyboard_pointer` still counts only kind-19 reports, so a cover that answers with its own kind-02 mouse
  reports cannot be graded with it - that instrument gap is the next patch.
## 2026-12-10 05:0x autologin is not reachable on this build, so a desktop-level round starts with one typed password

- Four ways tried, all booted back to the login window: `com.apple.loginwindow autoLoginUser`, `com.apple.autologin
  AutoLoginUserName`, an `AutoLogin` System-keychain item with and without the `-A` ACL, and a fresh admin account (uid 508) with
  no `AuthenticationAuthority` at all, i.e. an empty password - that account could not even pass `dscl . -authonly`
  (`eDSAuthMethodNotSupported`), and `sysadminctl` in this build has no `-automatic-login` verb at all (its option list carries
  `-screenLock`, `-afpGuestAccess` and friends only). The account and the pref key are deleted again; `piano` still authenticates
  with 123456 (`dscl . -authonly piano 123456` returns 0), but `dscl . -passwd` still answers -14483, so the password cannot be
  changed from ssh either.
- Consequence for the acceptance list: pointer cadence, both touch axes, full-screen switching and the widgets each need a person
  to type 123456 once per boot. Everything that does not need a session can be graded unattended.
- The same boot also graded the orderly path again: `/sbin/shutdown -r now` came back `boot_guard: healthy; restart reason
  normal` decided at 180 s, WindowServer 157 and loginwindow 163 up, load average 0.57 with nobody logged in.
- Note for log correlation: the board clock runs about five hours behind this host (it reported 23:52 while the host said 05:0x),
  so pair board timestamps with `uptime`, not with wall time.

## 2026-12-10 04:5x a rw remount of the union root drops the OS volume, and the kernel console brings it back

- Tried to make the SystemOS layer writable so the shared names could be materialized in place, with
  `mount -u -o rw /`. It reported success and `/` came back as `(apfs, local, journaled)` without `union`: every name the OS
  volume served went with it, so /bin/sh could not be found, ssh could no longer spawn a shell, and mount.real came back
  `Killed: 9` on the broken mount. Nothing on disk changed - only the mount flags - so a reboot is the whole cure.
- No userspace reboot path survived that (no shell, no reboot binary, no sysctl binary), so the recovery is the kernel console:
  `piano-console.ps1 -Port COM5 -Line reset`. The board went through `piano-halt: phase Notifying HaltRestart action handlers`,
  came back 60 s later, and reported `boot_guard: armed; restart reason bootloader; health at 180 s` with launchd at 1 s and
  `/` back as `read-only, union`. The Data volume and `/private/var/piano-bin` came through untouched. That is one hard-reset
  self-heal round measured unattended, with no button pressed.
- Rule for the round scripts: never remount `/` on this board. The SystemOS layer only becomes writable through a rebuilt window
  (`tooling/k273/make-systemos-variant.sh` keeps the pinned volume UUID); `mount -u -o rw` is not a way to get there.
- `audiomxd` at 73 percent and `configd` at 49 percent from the 00:36 boot are gone on this boot (load average 0.57 with nobody
  logged in), so that spin builds up over a long boot rather than starting with it; re-check it at the next long-running boot.
- `tooling/native/board-ssh.sh` is the ssh wrapper now installed as `mac-lan:~/Codex/pb.sh`: it puts
  `/private/var/piano-bin/{bin,sbin,usr/bin,usr/sbin,usr/libexec}` first on the remote PATH, so a probe reads real numbers
  instead of empty output. It takes `BOARD=<ip>` when the board moves.

## 2026-12-10 04:0x the board has had no userland binaries that share a name with another, and it now has them back

- `grep`, `ioreg`, `pgrep`, `rm`, `ln`, `chown`, `mount`, `uptime`, `base64`, `unzip`, `python3` were unrunnable and the reason is exact:
  on the installed root every file with `nlink > 1` opens as ENOENT (407 of them in `bin sbin usr/bin usr/sbin usr/libexec`, and
  `readable_multi=0` in each of the five), while single-linked neighbours open fine. Evidence and ruled-out causes:
  `docs/results-2026-12-10-every-multi-linked-file-on-the-root-volume-answers-enoent.md`; the scan is
  `tooling/native/link-read-scan.sh` and now runs in seconds because it uses a redirect per name instead of a fork.
- Not the image (the same volume opened from the Mac reads those objects, same file ids), not apfs.kext (the board runs the 27.3
  build 3288.60.7), not snapshots (the volume has none), not a plain union (cryptex over OS volume on a 27.2.1 host reads the
  lower layer's `grep`), not link creation (`cp -l` on Data gives a readable pair): it is the k27 kernel's read-only union at `/`
  that cannot reach a data record shared by several names.
- Workaround installed and self-tested: `tooling/native/piano-bin-install.sh` laid the 407 real files at
  `/private/var/piano-bin/<dir>/<name>` on Data (`ioreg -l | grep -c IOKit` = 14, `pgrep -x WindowServer` = 157, `uptime` works).
  Board-side probes must prepend `/private/var/piano-bin/{bin,sbin,usr/bin,usr/sbin,usr/libexec}` to PATH;
  `mac-lan:~/Codex/pb.sh` does it, and it should be added to the round scripts that build their own ssh command.
- This is why the earlier daily-check legs came back quietly empty: the probes were reading nothing, not a healthy board. Any
  `reports=0`, `passes=0` or empty `ioreg` note decided before 2026-12-10 needs re-grading.
- Still open on the root side: services that exec those absolute paths, and the 41,351 shared names outside these directories
  (1,748 MiB) - the best current explanation for the blank vibrancy surfaces and the empty desktop widgets. Fix options: carry the
  names in the SystemOS layer via `tooling/k273/make-systemos-variant.sh` (keeps the pinned volume UUID) or fix the union lookup.
- The board has been at the login window since the 00:36 boot (`/dev/console` root, 0 users, no Dock/Finder, load average ~2.1 with
  no session) and `machdep.piano_keyboard_pointer` is `reports=0` all boot, so the owner's pointer complaint belongs to the earlier
  boot and is still unmeasured: a 20 s cover drag grades it. Mechanism to confirm: `PianoKeyboard.cpp:1946` gates reads by
  `readEveryMs` once any edge was ever seen (5 s idle, 10 s slow), so a report with no fresh edge waits that long.

## 2026-12-10 03:2x ul206-net188 rebooted five times unattended; the desktop still needs a typed password

- Flash -> boot -> self-heal held five times: every orderly `shutdown -r +1` came back `boot_guard: healthy; restart reason
  normal` decided at 180 s, and a Data file written before the first one read back after it. No hands were needed for any of it.
- Reaching the board is `tooling/native/board-tunnel.ps1` (prints `127.0.0.1`), because aTrust's virtual NIC swallows the
  Windows-to-board TCP; the resident `capture-com.ps1 -Resident` is running and its log carries WindowServer, loginwindow,
  SecurityAgent and PianoA830's `gpu va/map` line for WindowServer (744 pmaps), so the GPU path is compositing the login window.
- Blocked on a person: autologin does not take on this build (both pref keys and the `AutoLogin` keychain item, with and without
  `-A`, still booted to the login window; the item is deleted again), and `dscl . -authonly piano 123456` succeeds while
  `dscl . -passwd` fails with -14483, so 123456 is the password but cannot be changed from ssh.
- On-glass list unchanged and now queued behind that login: pointer cadence with the reopen patch on the board, both touch axes,
  full-screen switching and its audio continuity, the blank vibrancy widgets.

## 2026-12-10 02:1x ul206-net188 is on the tablet: the clean 0130 kernel, the 188 network headers, and the DpuFlip reopen

- Flashed 01:58 from ABL (`esp-write-round.ps1 -ESP ul206-net188.img -Expect 80d00d7b... -Tag ul206 -FromAbl -ViaFastboot`, `logs/ul206-flash.log`)
  and it booted: Wi-Fi joined, `piano_dpu_direct_scanout hits=1 fallbacks=20 disabled=0`, `native_gop_cursor plane=on shown=1 swaps=1 moves=0`,
  `piano_touch_native native=1 published=1`, `piano_touch_mt mt=1 published=1`.
- Reaching it needs the Mac: `ssh -i retained/backups/usb-dev-key/dev2 -p 2222 -J mac-lan root@192.168.31.98`. Windows-to-board 2222 still times out,
  which is why phase 4 of the write round reported `wait-board` failures while the board was healthy. Its `Board()` needs the same jump before
  any unattended round is graded on it.
- The board's `/usr/bin/grep` and `/usr/bin/uptime` fail to exec (rc=127, ENOENT) while `/bin/ps`, `sed`, `awk`, `cut`, `sysctl` work; remote
  probes are written without `grep` until that is understood.
- To grade in the morning: pointer cadence with a finger on the cover touchpad (`tooling/native/pointer-lag-probe.ps1`), the touch up/down axis
  direction, `machdep.piano_dpu_direct_scanout` fallbacks before/after the reopen budget engages (5000 ms, 3 reopens), and whether a logged-in
  session is up (Dock and Finder were not in `ps`; WindowServer and loginwindow were).
- `dpu_vblank_client_host` failed once on `firedAfterDrain == 1` in the first suite pass and passed 5/5 when the binary was rerun; the suite went
  green afterwards (rc=0, 29 object trees rebuilt at header digest `53c186127243dbf068146b23eba73d8dbc313b125045a477c4336e41e9a1b2b7`).

## 2026-12-10 01:2x the 27.3 network headers are the family repo's, and a second copy in inc-hid won the include order

- Full write-up: `docs/results-2026-12-10-the-27-3-network-headers-came-from-the-family-repo-and-a-second-copy-in-inc-hid-won-the-include-order.md`.
  The base collection answers `IONetworkController` slots 2 to 5 with real methods, so the 27.2 SDK header (which reserves them) is
  the whole `PianoNullEthernet` link failure. `inc-net-piano` is now `apple-oss-distributions/IONetworkingFamily` tag 188 plus the
  four `IOKitUser` queue headers; the 27.3 KDK has no `IOKit` tree at all, so nothing else on the host can answer.
- `inc-hid` is a full `Kernel.framework/IOKit` copy and carried its own 27.2 `IOKit/network/`; `build-native-piano-dwc3.sh` puts
  `-I inc-hid` first, so `PianoUsbNet.o` still emitted `_RESERVEDIONetworkController2..5` after the fix. Both directories are 188 now.
- `tooling/kc/check-vtable-padding.py` reads a file's `#ifdef __PRIVATE_SPI__` branch (used cancels unused in the same file) and only
  the four staged sets, so a duplicate family cannot hide behind the include order or a stale tree under the header root.
  11 base classes match `kc273-mac17j.bin`; header digest `53c186127243dbf068146b23eba73d8dbc313b125045a477c4336e41e9a1b2b7`.
- Padding is inherited, so every native kext object is rebuilt, not relinked: `~/Codex/kbuild-0153-kexts.sh`
  (`PIANO_STOP_AFTER=kexts`, clean 0130 kernel, `~/Codex/kbuild-0153-kexts.log`). Then `UL205_KERNEL_ROOT=~/Codex/kbuild-0153/
  k273-native-wc-0130-cap0130 bash ~/Codex/ul205-kc.sh`, then `~/Codex/stage-0153.sh` (base `ul204-haltwatch`, the set installed).
- `PianoDpu dpu_vblank_client_host` failed once on `firedAfterDrain == 1` and passed 5/5 on the binary; the drain test rendezvouses
  on a 20 ms sleep, so a single failure under a full-suite load is not evidence yet.

## 2026-12-10 00:3x the clean train reaches 0130, and one held flip stops closing the direct route

- `K27_SERIES_CAP` (not `K27_TREE_TOP`) is what stops the tail; with `K27_TREE_TOP=130 K27_SERIES_CAP=130` the train applies
  53..130 cleanly, then needs `patches/armcpu` (`_armcpu_timer_deadline`) to link. kbuild-0153 `exit=0`, kernel
  `1ceae75ff82ca0739f345ffccaba857a...`; ten kexts link against it, `_piano_halt_stage` gone.
- `closeDirect()` + `directReopen()` (`piano-dpu-direct-reopen-ms=5000`, `piano-dpu-direct-reopens=3`) with a host test for
  the reopen and for the budget: `build-native-piano-dpu.sh` green against kbuild-0153's recipes. Built, to be run.
- Next blocker for the KC: `PianoNullEthernet`'s `_RESERVEDIONetworkController5` against the 27.3 base. Measure before changing.
- The network blocker is measured, not guessed: the 27.2 header reserves `IONetworkController` slots 2-5, the 27.3 base's
  padding starts at 8. `tooling/kc/check-vtable-padding.py` compares the staged headers with the base's own vtable and fails.
- The tablet went dark (cover closed) mid-session: `piano-display-power = No`, `gop-shot: no readable scanout`, the sweep moved
  nothing, then the Wi-Fi dropped. A dark panel mutes touch and nothing woke it from software.

## 2026-12-09 22:5x a clean train produced kernels, and the kext headers were the user variant

- `a7c60aab` makes the relink plan from the kernel it just linked, and the clean k273 train (top 89, cap 89, WC) finished `exit=0` twice:
  `~/Codex/kbuild-0148/...` kernel `bf127d4dd508efd0b20f` (armcpu applied) and `~/Codex/kbuild-0149/...` kernel
  `71424d21b80f46baf709` with `K27_ARMCPU_SERIES=0`, the recipe the installed kernel declares. The declared reference reserves
  0xabc000 where we link 0xad0000, which is the whole "overlap __TEXT_EXEC / __KLD" refusal.
- `da132290` stages the ESP helper; `da132290`+this round's script `tooling/ci/stage-kext-headers.sh` stage the header sets from the
  host. Full write-up: docs/results-2026-12-09-the-kext-header-set-has-to-be-the-kernels-own-copy.md. `inc-hid` has to come from
  `Kernel.framework/Versions/A/Headers` (`_IOKIT_HID_IOHIDDEVICE_H`), not `IOKit.framework` (`..._USER_H`); with that set plus
  kbuild-0148's recipes, `build-native-piano-keyboard.sh` runs green (host tests pass, 3 objects, pinned MCU image verified).
- Board: no USB on either host and the tablet is off the network (arp incomplete on 192.168.31.98), so no flash, no console, no sysctl.
  Flashing kbuild-0149's KC is the next thing that needs the owner's hands.
## 2026-12-09 21:3x the kernel recipe stops at 0089, the KDK was half-staged, and a cursor moved without a hand

- Full write-up: `docs/results-2026-12-09-a-kernel-recipe-that-stops-at-0089-and-a-cursor-that-moves-without-a-hand.md`. Three things it settles:
  a k273 train is base + relink + *every later patch*, so reproducing the installed kernel needs `K27_SERIES_CAP` (`9566998a`, `43253ae2`);
  the 27.2 KDK unpacks without the `.kdk` wrapper and its kernel-private headers are in the *other* payload, so a single-payload staging
  dies at `amfi.h`/`pmap_cs.h` after minutes of compiling (`c600f95e`); and the cover pad's pointer leaves through the multitouch route,
  which is why `machdep.piano_keyboard_pointer` reads `reports=0` on a working pad.
- Running on the Mac: `ul205-clean-build.sh` at top 89 / cap 89 in `~/Codex/kbuild-0146` (`~/Codex/ul205-0089.log`). When it links, the next
  steps are the recipes-into-`kext-headers` symlink, `build-native-piano-keyboard.sh` for `b6e2978b`, then KC, then `ul205-stage-esp.sh`.
- Board: Wi-Fi ssh alive at 192.168.31.98:2222; still no USB on either host (no COM, no fastboot), so no flash and no console ring. The
  network dropped for about ten minutes around 21:00 and came back on the same address.
- Instruments added and used (`28292dce`): `piano-pointer sweep`, `pt-flip-check.sh`, `pt-skip-ab.sh`. On the installed set a 12 s sweep
  (719 of 720 steps at a new x) left `clean: shown 1348 skip 1344` untouched in both `clean_skip` legs while `intf1` counted 3987 frames
  in 8 s, and `gop-shot` answered `no readable scanout`. A warp is not a device: the input half still needs a finger.
- Acceptance is still zero recorded: no cold-boot triple, no Android-macOS-Android round, no write-and-read-back, no hard-reset self-heal.

## 2026-12-09 06:5x the daily set is back on the tablet and the full acceptance chain is running on it

- `ul195-daily` (ESP `4f26a13d...`, KC `d1755c7b7ee2599e`, base ADT `85cfb0bd...`) is installed: `check-daily-args.py` PASS, `live args: MATCH`,
  marker `9f8729ce...` read back identical (`logs/ul195-flash.log`). First daily pass is healthy end to end (`logs/ul195-daily.log`).
- `board-window-suite.ps1 -Prefix ul195acc` is running the whole acceptance order unattended on it, touch axis legs included, and ends
  with `acceptance-summary.ps1 -Prefix ul195acc`. That record, not a desktop screenshot, is what closes the goal.
- The KC on the tablet changed from `165690926801bd24` to `d1755c7b7ee2599e` (the compression term, armed off), so the ul190-ul194 rows
  above and this one are not the same kernel collection; anything graded before ul195 belongs to KC `165690926801bd24`.

## 2026-12-09 06:5x the compression gate was real, the A830 lease is the next wall, and the daily set is going back on

- `native-gop-direct-compression=2` (ul194, ESP `e4f7388d...`, KC `d1755c7b7ee2599e`) took `machdep.piano_dpu_direct_scanout` from
  `format=9252` to `format=0`, and the refusals moved to `lease=4075` with `hits` still 0. The relaxed gate is off by default: it bought
  no hit, and the argument stays out of the daily line. Written up in
  `docs/results-2026-12-09-one-boot-argument-removed-9252-format-refusals-and-direct-scanout-still-took-no-base-because-the-a830-producer-lease-is-the-term.md`.
- The wall is PianoA830's whole-ring proof: `canAcquire` is `completed == issued` with the issue lock held, then the VM excludes the BO
  (`NativeAdrenoDisplayLease.h:11`, `NativeAdrenoPublish.cpp:2953`). The desktop is re-composited every frame (5779 submits in 374 s,
  `native_gop_gpu_presenter no_client=14`), so nothing static exists for a lease to cover. This is GPU-driver work, not a display argument.
- Main line: `ul195-daily` (ESP `4f26a13d...`, same KC, base args only) returns the approved daily set so `acceptance-summary.ps1` can
  be graded, after three sets in a row that `check-daily-args.py` arms (ul193 inject, ul194 inject + compression).

## 2026-12-09 06:1x the drag is measurable now: 33 HID reports a second arrive as 60-82 swaps and 50-84 % of WindowServer

- The pointer moves from `win-hid-input.py` on COM7 (12 drags, 336 reports, all `ok`), sampled by `pointer-lag-probe.ps1`
  (`logs/ul193-drag.out`): cursor plane `d_mv` 51-70/s against swaps `d_sw` 59-82/s, one to one, WindowServer 50-84 %. So each pointer
  update costs a swap of its own, and the panel can present it only at the two-frame interval (about 60/s).
- The path that would remove it is the quiet cursor update, and it is blocked by direct scanout taking no base
  (`hits=0 fallbacks=5063 format=4632 cursor=431`), the `comp=2` layout term of the morning note. PianoDpu itself refuses nothing on
  format (`refused: format 0 planes 0 ... size 0 stride 0 align 0 memory 0 slots 0` in 5547 flips), so the strict `compression == 0` gate
  in `GopDirectScanout.h:162` is stricter than the flip path it sits in front of. That is the next experiment: one boot argument that lets
  the direct path accept the configured compression type, host-tested first, graded on whether `hits` leaves zero or the refusal simply
  changes term.
- Write-up: `docs/results-2026-12-09-one-scripted-drag-costs-60-to-82-swaps-and-half-a-windowserver-because-the-cursor-never-runs-quiet.md`.

## 2026-12-09 05:5x ul193-inject is installed, the pointer moves without a hand, and ul191/ul192 measured the same thing twice

- Written 05:48 and proved by its first boot (`logs/ul193-flash.log`, `shot: source=flip`): `ul193-inject.img`
  (`273b13d7...`, KC `165690926801bd24`, ADT `f090e5e3`) = the base line again (no `native-gop-display-timed-present`) plus the
  TEST-ONLY `piano-touch-inject=1`. `check-daily-args.py` arms inject, so acceptance is not graded on this set; the daily set comes back
  on its own round.
- ul191 (`defer=0`, written 05:01) and ul192 (`timed-present=0`, written 05:09) both came back "no change": churn S3 326, S1 343 against
  the 327 baseline, transition p50 766-792 ms either way. Both arguments stay at their driver defaults.
- Why an added argument looks missing: the record's line is 744 chars, `kern.bootargs` is 1018 and stops at `piano-wifi-iova=1`; the added
  word lives in `/chosen/piano-boot-args-macos` and reaches the kext by the long-args merge. `machdep.piano_touch_inject` answering on this
  boot is the proof, and `live args: MATCH` only ever proves the record's own line.
- The pointer is driven on **COM7**, not COM5 (`win-hid-input.py`, `HidInput.h`): sent to COM5 the reports read as
  `unknown command: P 0 10 8`, which is what made three sample windows of `reports=0` look like dead input. The cover MCU and the glass were
  idle, not broken (`MCU running ... attaches 1`, `119 reads/s ... checksum ok ... contacts 0`).
- `cursor-plane-round.ps1 -Port COM7` on ul193: `ok 232`, `pointer moved 168 on the panel plane`, `VERDICT: PARTIAL - the plane latches but
  direct scanout still takes no base`, `hits=0 fallbacks=5063 format=4632 cursor=431`. `IOMFBNumLayers MaxNumLayers=2` and
  `IOMFBRGBSupportsCursorOnSCLregionKey=Yes` are published, so the pointer lag is not a missing cursor layer.
- Full write-up: `docs/results-2026-12-09-the-pointer-round-runs-without-a-hand-the-plane-latches-and-direct-scanout-still-takes-no-base.md`.
- Next: the flip pipeline depth (option 2 of `docs/display-flip-animation-fix-options.md`), because option 1's drain already exists at
  `NativeGopDisplay.cpp:4216` and `fBehind` counts copy-thread waits.

## 2026-12-09 04:3x ul190 is installed, and the display server's compression survives every switch that was tried

- ul190-pointercadence (KC 165690926801bd24) was written 04:12 with `-FromAbl -ViaFastboot` (the board was waiting in fastboot, and
  ABL was two retries from refusing the slot: `fastboot --set-active=a` refilled it to 7 first). Its first boot says `live args: MATCH`,
  the new `machdep.piano_keyboard_pointer` answers, and `machdep.native_gop_cursor` carries the flip counters (flips=1260 lossless=1260
  copies=2). The report gaps still need a finger: two probe windows came back `reports=0 ... nothing moved during the probe`.
- The copy thread's workload is now measured rather than estimated: with piano-frametime driving the frames, the display presents about
  61 frames/s and every one of them is refused on the layout test (`format` grows with `fallbacks`, comp stays 2, hits stays 0).
- Three rounds tried to make the display server stop compressing. The preference name in the first round was wrong
  (CAEnableIOSurfaceCompression; the plugin's own ask is CAEnableFramebufferCompression plus CA_DISABLE_FRAMEBUFFER_COMPRESSION), the
  second round's variable only reached the gui/501 domain, and the third reached both domains and the display server still submits
  comp=2. Write-up with the numbers: `docs/results-2026-12-09-the-display-server-compression-switch-does-not-reach-the-frames-three-rounds-the-same-comp-2.md`,
  reverted afterwards. The switch is not a preference: it belongs to the allocation, so the next probe is the 03:18 note's - what a surface the
  display server did not pick looks like.
- Tooling fixed on the way: `compression-off-round.ps1` had an unbalanced quote in its remote read, read `Groups[3]` of a two-group pattern
  (so every counter it graded was 0), and graded a desktop that was too idle to present. It now carries the right keys, prints which launchd
  domains hold the variable (`ps eww` cannot read env on this macOS), and runs a `-Load` stage.
- ABL's door and the suite's stale habits, both cost time tonight: `fastboot reboot` with no device on the wire waits forever, which is where
  `slot-rearm.ps1` sat for ten minutes after the maintenance shell failed; and `slot-rearm`'s maintenance step needs the host on
  192.168.88.0/24, which this machine's USB link no longer has (it self-assigns 10.80.x/169.254.x), so `maint-session` exits 3.
- The lag has a number and a cause: the fullscreen animation holds the panel at **60 flips/s on a 120 Hz panel** (285 flips over the 4.7 s of transitions in a 22.6 s stage), because every frame is handed to the driver ~10.75 ms after the previous latch - past the 8.33 ms deadline - and one swap is taken at a time, so it lands two frames late. Driver time per flip is ~7 ms; nothing is saturated (WindowServer 22 % CPU averaged, GPU 6 %). Corrected read, with the two runs that never animated (`piano-fs-loop` must run as the GUI user) marked:
  (cadence-ladder -Churn, `logs/ul190cad-cadence-1209-043800.log`) with the client display link at 121 Hz and the transition taking 785 ms; a
  presenter that asks for 120 gets 2004 flips in 60 s. The installed set performs **0 copies** (`copies avoided 14899`, a copy would cost 39.5 ms,
  and forcing them with flip_lossless=0 stops the panel at 0/s). WindowServer's `display.primary` thread sat in `mach_msg` in 5118 of 5119 samples,
  so it is waiting to be told, not computing. Write-up with the numbers and the next three probes:
  `docs/results-2026-12-09-the-glass-gets-13-frames-a-second-during-an-animation-while-the-client-ticks-at-121-and-it-is-not-the-copy-path.md`.
## 2026-12-09 03:4x the pointer's lane: the MCU says open, gpio80 says closed, and a report with no edge waits 500 ms

- Full write-up: `docs/results-2026-12-09-the-cover-mcu-says-open-gpio80-says-closed-and-a-report-without-an-edge-waits-500-ms.md`. Three things
  it settles: the cover MCU says `attached, link ok, SW_TABLET_MODE 0` (laptop) on a boot where gpio80 says `cover closed at start` and
  `0 accepted level changes`, so the poll plan has been sitting in `slow` (200 ms) with `idle` (30 ms) never entered; `irq high in 893 of 893
  polls` says the TLMM is not handed a rising edge per report, which breaks the model behind `waitMs` returning the 500 ms cap in every mode;
  and that 500 ms cap, not the panel (measured 2026-12-08), is where a pointer report can be made to sit.
- New, and the biggest daily-performance lead on the board: direct scanout is at `hits=0` because the frames WindowServer submits carry   compression type 2 (`layout-last=&BGA planes=1 tiled=0 tile=0 comp=2`), so every frame is a whole-panel copy. Full write-up:   `docs/results-2026-12-09-direct-scanout-has-no-hits-because-the-frames-are-compressed-and-the-term-is-comp-2.md`. 
 - Pushed: `db223f48` (the flip mode counts now on `machdep.native_gop_cursor`), `67617089` (the 4 ms wait while reports flow, plus
  `machdep.piano_keyboard_pointer`: min/median/max of the last 64 MCU report gaps), `94874f6b` (`tooling`: the flip A/B legs read the sysctl
  and fall back to the clipped note). `keyboard_host` green on the mac (`all passed (20124 I2C waits)`).
- On the tablet: unchanged `ul189-cursorstats` (ESP `6c956b09`, boot_a `a3dd49b0`). The acceptance suite `ul189acc` is running with
  `-ColdModes detached,shell,abl -ImageLeaf ul189-cursorstats`: cold1 (detached) exit=0 at 03:22, cold2 (shell) since 03:22:47. A first
  attempt at 03:10 died in six seconds per cold leg because `Start-Process` did not quote a `-Note` with spaces and the bare words landed on
  `-Board`; the legs after it were still worth running (`sw1 -> android` exit=0), and no `-Note` with spaces goes through `Start-Process` again.
- In flight on `mac-lan`: `~/Codex/ul190-build.sh` (head `67617089`) for `ul190-pointercadence`, staged from `ul188-contract120` with
  `stage-ul189.sh ul190-pointercadence`. Two compile errors of mine on the way (`)))` and `%llu`), fixed in the tree, to be committed once green.
- The pointer still needs one 20 s drag by a hand: `sysctl machdep.native_gop_cursor` (its counters stay frozen at `moves=1 swaps=173` when
  nobody touches it, proved 03:02-03:06), plus the new `machdep.piano_keyboard_pointer`. Ask the owner, once, whether the folio is folded
  behind the pad in daily use - that decides whether "closed" is a wrong reading or a correct one with a laggy consequence.
- Not the cause and not to re-litigate: the cursor plane, the refresh contract, the backdrop filter, the streaming decode (all closed on
  2026-12-08). Do not run cold2/cold3 in `door` mode on this self-feeding set.

## 2026-12-09 00:5x a stalled launchd looked like a dead board; the monitor, the password, and the wallpaper

- Full write-up: `docs/results-2026-12-09-the-kernel-monitor-is-the-channel-that-survives-a-stalled-launchd-and-the-aerials-cost-half-the-frame-rate.md`. Three things it settles: the COM5 kernel monitor answers when the user pipe and the network are both
  silent, so `uptime`/`args`/`ioreg` there is the first probe of an unreachable board and `reset` there is the recovery that needs
  no hand; the unreachable boot was launchd stopping after `entering ondemand mode` (no `process[pid]` line, no swap, no named
  interface), and the same ESP named `en1` on the next boot, so the handoff line "en1 has no address" was a symptom; and the panel
  password is 123456 (`private/piano-account-password.txt`) with the unlock proved through COM7 HID, so a locked panel no longer
  stops a round.
- Measured cost of the animated default wallpaper: WindowServer 73.6 percent, Aerials 26.6 percent, 50 shown frames/s; stopped,
  92/s; replaced by a flattened still through System Events, WindowServer 8.0 percent and 9.1/s idle. Decide whether a still is the
  daily baseline before the next acceptance set, because the numbers move every frame-rate row.
- Still the pointer's own lane: `cursor route ... (proved)`, `native-gop-display-cursor-plane: 1`, and a boot that recorded
  `plane_swaps=6` with copy-thread swaps at mean 24752 us, max 504928 us. The plane is proved and idle; the cursor is composed.
- Reachability that works now: `ssh -i retained/backups/usb-dev-key/dev2 -p 2222 root@<board>` (not `piano@`),
  `board-address.ps1` for the address, and freeze `com.apple.WebKit.GPU` before `gop-shot` when the repro page is playing.
## 2026-12-08 17:2x the Safari crash has a stack: WebKit asks for the screen, OpenGL-on-Metal fails to make a device and aborts

- `docs/results-2026-12-08-safari-aborts-in-the-opengl-on-metal-device-init-while-webkit-asks-for-the-screen.md`: the report is on
  disk (`out/crashes/Safari-165500.ips`), `SIGABRT` from `MTLReleaseAssertionFailure` inside `GLDDeviceRec::initWithDisplayMask`'s
  failure path, reached from `WebKit::WebProcessPool::initializeNewWebProcess` through `CGLQueryRendererInfo`. Nothing of ours is in
  the stack; the abort is how Apple's GL renderer unwinds a failed init.
- Two moves, in order. First the cheap measurement: launch Safari once after a fresh boot and see whether a crash report appears
  every time, because the browsing legs of the checklist may have been grading a relaunched browser all along. Then the documented
  arm: `piano-gpu-gl=0` removes `IOGLBundleName = AppleMetalOpenGLRenderer` (the `publishGl` A/B in `PianoA830.cpp`), which is
  exactly the gate this stack trips - at the cost of VLC/mpv GL contexts, so it is an experiment and an argument, not a setting.

## 2026-12-08 17:0x `ul182-cursor-flip` is the installed set; the shadow refusals are gone and Safari crashed under the ladder probe

- Installed: `out/persistent/ul182-cursor-flip.img` (`6be20d2dfd522ab844f874075e7e8ba1706c0ca51f54bdf54758947027fefd22`), built on the
  Mac from the `ul181-gpu-perf.json` base with the same store (seed `b2583ea517732505`, `linux_data` LBA 117735999) and a byte-for-byte
  identical 744-byte `macos` boot line. `logs/ul182-flash.log`: sha matches, `daily-args PASS`, first boot 16:52:24, pre-marker read
  back, `live args: MATCH`, `done`.
- The cursor fix did what it claimed. Same round, same bench: ul180 read `plane_swaps=22 refusals=shadow=237`, ul181 read
  `plane_swaps=222 plane_moves=168 refusals=direct=1`, ul182 reads `778 swaps flipped (no copy), 2 copied; plane_swaps=258
  plane_moves=168 plane_surface_changes=90 refusals=route-bonded=2` - no `shadow` term left in the refusals at all.
  The round itself printed INCONCLUSIVE because a round run inside the log window of its own boot has no earlier stats line to
  subtract; `f6715040` counts a boot younger than four minutes from zero instead of stopping.
- New, and it outranks the ladder: a panel shot taken 10 s after the ladder page was opened shows Safari's own crash sheet
  (Safari ???? / ????) over the desktop, and `ink-ladder.py` reported `unreadable - marker found red=... blue=None`.
  The boot is four minutes old, so the crash belongs to this boot. Next step is to read
  `/Users/piano/Library/Logs/DiagnosticReports/Safari-*` rather than to re-run the probe, because a crash in the same
  layer-host path as the lost group alpha would explain the invisible controls and the empty probe at once.
  The same shot also shows the desktop widgets (calendar, weather, the photos plate) drawn with content.
- The ladder page still cannot be graded as it opens: `ink-ladder-check.ps1` needs the view pinned before its detector runs
  (the far corner mark leaves the frame), which is the unfinished half of docs/results-2026-12-06-group-alpha-....
- Host quirk, recorded so nobody re-derives it: `Get-FileHash` returns nothing from a hidden child `powershell.exe` on this
  Windows host (three chain attempts, six tries, every one empty, while the same call from an interactive shell returns the
  digest). Chains no longer hash the staged image themselves; `esp-write-round.ps1` phase 0 hashes it against `-Expect` anyway.

## 2026-12-08 17:0x where the invisible controls point: a group alpha drawn without its own layer reaches the panel as nothing

- Re-read `docs/results-2026-12-06-group-alpha-...` with the owner's two live complaints in mind (bilibili's white buttons invisible
  until hovered, the desktop calendar's translucent plate empty). The ladder's own numbers separate the cases:
  `opacity: .6` on a leaf and on a parent are `max 0, ink 0`; the *same* rect with `translateZ(0)` (its own layer) is `max 153`,
  correct; `-webkit-mask-image` is also nothing; `backdrop-filter: blur(8px)` is fine. So it is not glass, not colour alpha
  (`rgba(255,255,255,.6)` = 153), and not the panel: it is the pass that draws a transparency layer when the element does **not**
  get its own surface, and bilibili's buttons and the calendar plate both live in that pass.
- Hypothesis, not yet a measured claim: the intermediate offscreen target that a transparency layer needs comes back empty from
  our GPU/surface path. It is the same allocation the display side already complains about - direct scanout misses on term 2,
  `!ioSurfaceLinear`, 1063 times this boot - so both symptoms sit on the allocator and the render-target path, not on the DPU.
- First cheap probe, no board risk: `tooling/native/ink-ladder-check.ps1 -Tag <set>` re-runs the ladder on the installed set and
  regrades 2/3/5/10/11 from a `gop-shot`, so a GPU change can be judged by the ladder instead of by eye. If probes 2, 3 and 10 stay
  at ink 0 while probe 5 is 153, the empty-intermediate theory holds and the next step is to find who allocates that intermediate
  (`IOSurface` attributes for CA's offscreen buffers) rather than to touch composition.

## 2026-12-08 16:3x the copy path is gone on `ul181-gpu-perf`; the cold triple's failure was a column of spaces

- Installed and proved: `out/persistent/ul181-gpu-perf.img` (`200f1aebfa595218ebb91e4f54bcb2c90fe932dd98481f016c01730f5693d0ac`),
  written 16:06 through fastboot with the ESP-only span, first boot read the pre-marker back and the desktop came up
  (`who` field-parsed: console user piano, Dock pid 1238). `logs/ul181-flash.log` ends `done`.
- The lag's own counter moved: 1063 swaps flipped with **0 copied** and `plane_moves=168`, where ul173 copied 15346 times at
  `mean-us=20577` per copy. `docs/results-2026-12-08-the-copy-is-gone-1063-swaps-flipped-with-none-copied-...md`, and the
  cursor round still reads PARTIAL because direct scanout has `hits=0` with `layout-miss-allocation=1063`: the base is not
  linear (`!ioSurfaceLinear`, `NativeGopDisplay.cpp:4704,4715`), so the DPU is never asked for it. That is the next display lever.
- Why the cold triple "failed" three times: `who` pads its columns (`piano` + twelve spaces + `console`), and the check matched the
  literal `piano console`, so three boots with a running desktop were graded as no session. The round now parses the console user and
  the Dock pid as separate fields, waits for both, and names a console user without a Dock as its own failure (`752d1e91`).
  `acceptance-rounds.ps1`'s default cold trigger moved from `detached` (two boots where launchd's own ask came back as
  `reboot(2)` opts 0 with no shutdown line at all) to the console `reset`, and `-ColdModes` grades one trigger per leg.
- The cursor plane's other trap is fixed and host-proven (`e14a407c`): `cursorWork` graded every cursor-only job `shadow` while
  `panel.cursor` was set, and only a frame job clears that rectangle, so one CPU-drawn glyph kept the plane off for the boot
  (`refusals=shadow=237` on the ul180 round with the route proved). A kCursor job with a base now asks for the lifting flip once per
  episode and remembers a refusal until the cursor leaves the splash. All NativeGopDisplay host tests pass;
  `build-native-gop-display.sh` takes `HOST_TESTS_ONLY=1` so the tests run without the k27 tree (they need only this repo).
- Build host: `~/Codex/upstream-tip`'s working tree is content-identical to `fork/main` at `e14a407c` except `HANDOFF.md`
  (verified with `git diff --ignore-cr-at-eol fork/main`), but its checked-out commit is an older one, so an image's git receipt
  from `git rev-parse HEAD` is not trustworthy - verify against `fork/main` until the tree is reset after this build.
- Running now: `ul182-cursor-flip` (kc then ESP from the `ul181-gpu-perf.json` base, same store/seed), then
  `%TEMP%/ul182-chain.ps1`: scp + sha proof, `esp-write-round`, the cursor round, `overnight-suite -ColdModes console,console,console`,
  and `acceptance-summary -Prefix ul182acc`.
- Still unrun, in this order: the legs `acceptance-summary` says missing (`daily-checks -Controls -Backdrop -FlipAB`,
  `control-on-panel-check`, `set-carriers`); the owner's Bilibili fullscreen round, which needs either the touch-inject set or the
  USB HID gadget (`tooling/native/win-hid-input.py` has `key`, `click`, `drag` - the keyboard `f` reaches the player without the
  kernel knob); and the group-alpha items (transparent web controls, the desktop calendar), where the open thread is
  docs/results-2026-12-06-group-alpha-... and a probe window that never appears.

## 2026-12-08 15:4x the acceptance chain grades green on both switch paths and the hard reset; the cold triple is the part that does not run

- Record `logs/ul180acc-acceptance.md` (12 of 61 rows green, prefix `ul180acc`, set `ul180-tcr2held`): PC-driven
  macOS to HyperOS and back twice (`sw1`, `sw2`, marker written and read back each side), and the same trip driven from
  the tablet's own menu (`dv1`, marker `1a044315df5c76d706004ff56cb217d0`, `boot_completed=1`), all PASS.
- Hard reset with a writer mid-write is green on its own: `logs/ul180hard3-hard.log` ends `writer after reset: 1629`
  (1559 before the reset) and `DONE-HARDRESET`, so the Data store resumed rather than restarted.
- The cold triple is what does not run. The `detached` trigger never reaches the board: the round submits
  `com.unixnu.restart.<tag>`, launchd answers with a plist fragment, and `restart-evidence.ps1` reads the boot as PARK
  because `reboot(2)` with opts 0 returns 0 - a sync, not a reset. The console for that boot carries no shutdown line at
  all (`logs/usb-console/ul180acc2-cold1-com.log` is A830 idle chatter), so this is the same fault as ul127acc-cold1, not a slow boot.
  Then cold2 and cold3 die in five seconds against COM5 because cold1's resident capture (`capture pid=174124`) still owns the port.
- The bench could not see the board at all over Wi-Fi on this host: 192.168.31.98 answers the Mac (192.168.31.183) but this
  host (192.168.31.57) gets no ARP answer and the board's own ping of this host is lost, both directions, while the router and
  the Mac answer fine. Every leg that trusted the literal default therefore waited on a dead address, which is what the record
  above reads as `missing`. Fixed by `Get-LiveBoard` in `tooling/native/board-up.ps1` (`202a2447`), wired into `slot-rearm.ps1`
  and into `hard-reset-round.ps1`'s `Alive` (`b16b1e09`), which also stops `Alive` matching the word PONG inside ssh's own error text.
  `cold-boot-round.ps1` now prints its reasons instead of a silent `FAIL ;` and no longer executes its own comment (`7e32774d`).
- GPU, from `hlf1997` (their branches sit on our `db63836a`): three cherry-picks with authorship kept - `a9575e18` A830 VSYNC
  fence deadline boost, `81e6e9f2` swap_wait timeline retirement, `ebb085ef` PianoThermal SCMI fast channel. Compared and not
  taken: their TCR2 sticky-bit mask (we retain the bits instead, so installed and read-back agree everywhere including
  `dpBankOwned`) and their `swap_wait` condition, which does not cover the waits measured here (`swap_wait(981, 0x80000001) =
  0xe00002d5` busy with `last 980`, the ID one ahead).
- Building them: the A830 kext failed `-Werror,-Wunused-function` on `PianoRscIrq.cpp`'s readback once the kernel offered the
  masked attach, and six governed GPU default rows had lost their reader to a twenty-one line shift; both fixed in `1bf28027`,
  `check-args-defaults.py` back to 0 failed. `ul181-gpu-perf` is building on the Mac from the `ul180-tcr2held.json` base
  (`out/ul181-kc.sh` then `out/ul181-esp.sh`), same store, seed `b2583ea517732505`.
## 2026-12-08 14:4x the route is proved on the panel; the cursor plane now refuses a software cursor already on the panel

- On the tablet: `out/persistent/ul180-tcr2held.img` (`5d86fb42db97de65b07ae2d1b2aed3d6c9a56108ee714ab6cc8dce5f207987fd`),
  ESP written through fastboot 14:23:10, booted 14:23:49, `live args: MATCH`, marker read back, board `169.254.48.117`.
- `cursor route: ... 00038061 ... (proved)`, and `plane_swaps` 2 -> 22 with `plane_moves` 14: the TCR2 refusal is gone.
- What refuses it next is `shadow` (237 refusals, `plane_moves` unchanged through a pointer round): `cursorWork` calls a
  job shadow while `panel.cursor` is not empty, and `commitJob` clears that rect only when a base flip latches, so the
  glyph reaches the plane across flips rather than per move. Read-before-write: docs/results-2026-12-08-the-route-proof-passed-and-the-cursor-plane-then-refused-a-software-cursor-already-on-the-panel.md
- Tooling: the cursor plane round had been grepping any `flip ... mode:` line, which is also the one-time software-cursor
  fallback line, so it graded a moved plane as never moved (`6af537be`). Compare-and-reject on two `hlf1997` branches
  (their TCR2 mask, their `swap_wait` retirement) is in the same result file.
- Next: the acceptance legs on this set, prefix `ul180acc` (`overnight-suite.ps1`, `daily-checks.ps1 -Controls -Backdrop
  -FlipAB`, `element-fullscreen-round.ps1`, `set-carriers.ps1`), then the bilibili fullscreen stutter and the invisible
  white controls, which the 60-line record has never covered.
## 2026-12-08 13:5x the cursor route's term is TCR2 bits the SMMU holds for itself; ul180 carries the fix

- On the tablet: `out/persistent/ul179-routeproof.img` (`5ebc310d100053ded54372106415548a3f2ea97b8c9dcb2f9e68d100d03f0c9e`),
  booted 13:49:32 with `live args: MATCH`, board `169.254.186.221`. It is the image that pairs each register the cursor route
  proof reads with the value the bank was set to, and it settled the question in one round:
  `cursor route: want ... 00038001 ... (refused at tcr2)` against `got ... 00038061 ...`. Seven of eight pairs agree.
- Why: `enableBank` writes `tcr2S1(pasize)` and the apps SMMU reads back with the boot loader's bits 5:6 kept (found
  `00000060`), and it never read TCR2 back. The route proof compared the whole word, so `cursorRoute()` has refused the DMA4
  cursor plane on every request since the plane existed: `plane_swaps=0`, 674 refusals all named `route-smmu`. WindowServer
  composes the pointer instead, which is the 842 `quiet-glyph-off-stage` fallbacks and the ~20.6 ms whole-panel copy per move.
  Write-up with the three console moments: docs/results-2026-12-08-the-cursor-route-refused-a-branch-of-tcr2-the-smmu-holds-for-itself.md.
- Fixed (host green, **not yet on the panel**): `wantRegs` retains `found.tcr2 & ~kTcr2Owned` (`kTcr2Owned = 0x00038007`),
  `enableBank` reads TCR2 back over the owned bits, `smmuProof` compares the same bits. `tooling/k27/build-native-piano-dpu.sh`
  is green, including the new retention case and a proof test that a held unowned bit no longer refuses the plane.
- In flight: ul180 (`--name ul180-tcr2held`, base `ul179-routeproof.json`) - `out/build-ul180-kc.log` then
  `out/build-ul180-esp.log`, and `logs/_wait_ul180.ps1` pulls `out\persistent\ul180-tcr2held.img` + writes
  `logs/ul180-pulled.txt` when the ESP build exits 0.
- Next after the write: `cursor route ... (proved)` in `machdep.piano_dpu_snapshot`, then
  `tooling/native/cursor-plane-round.ps1 -Tag ul180cp1 -Moves 4` for `plane_moves` growth, then the full set
  (`overnight-suite.ps1 -Legs switches|colds|hard`, `daily-checks.ps1 -Controls -Backdrop`,
  `element-fullscreen-round.ps1 -FlipAB`, `set-carriers.ps1`) through `acceptance-summary.ps1`.

## 2026-12-08 10:2x Wi-Fi is on the air: ul175 joins, gets 192.168.31.98, and carries https on en0

- On the tablet: `ul175-dma64.img` (`707dc8edd1c9f470613df477c4a0cc1e7bb498a665d38dd12451001ea4b5bc8e`), the same collection and
  kernel as ul174 with **one** argument changed - `piano-wifi-dma=64`. Written at 10:15 by
  `tooling/native/esp-write-round.ps1 -ESP ul175-dma64.img -Expect 707dc8ed... -Tag ul175 -Board 169.254.177.42 -ViaFastboot`
  (`logs/ul175-flash.log`, `logs/usb-console/ul175-first-com.log`). Grades: `en0 inet 192.168.31.98/24` via 192.168.31.1, ping
  1.1.1.1 0 % loss, `https://captive.apple.com` HTTP 200 in 0.121 s with `en0` +6186 in / +2005 out,
  `tx_stats submitted=1143 completed=1143 acked=1120 not_acked=0`, `piano_wifi_join: set (generation 1)`. Full write-up:
  docs/results-2026-12-08-the-64-mib-window-as-pages-opens-the-port-and-the-radio-carries-traffic.md.
- Why 64 MiB is affordable now and 16 MiB was not: the pages mode (8b41e1fe) asks for no contiguous run, so the only contiguous
  ask left is the page table, `pagesTablePages(64<<20)` = 34 pages = 136 KiB. At 16 MiB the window simply ran out under the
  firmware's six regions (`3584 KiB asked for, 3072 KiB given`). Do not go back to shrinking `piano-wifi-dma`.
- Unattributed: level 3 (`FAILED at stage 300: level 3 stopped here`) failed on passes 1-3 and reached L0 Gen2 x2 on pass 4; the
  restart ladder is doing the recovering. `slot-retry-count:a` was already at 6 before this round, so the boot before it had not
  stuck either - that is the same PCIe/link question, not the window.
- Next (the lag, not the radio): `machdep.piano_dpu_direct_scanout` on this boot reads `hits=0 fallbacks=639 cursor=619` -
  97 % of refusals are the cursor layer, and a fallback frame costs `mean-us~20577`. The design is in the section below and in
  docs/drivers/dpu-direct-scanout-design.md; ul176's job is a direct flip that leaves the hardware cursor stage alone.

## 2026-12-08 09:5x the DMA window becomes pages (ul174 in flight), and the lag has a counter that names the cursor

- On the tablet still `ul173-dma16.img`: no join (`machdep.piano_wifi_tx_stats` all zero, `piano_wifi_join: not set`, `en0` with no
  inet), and the way in is the USB gadget - `tooling/native/board-address.ps1` said 169.254.235.194 with ssh answering on 2222. The
  address is per boot, so a round takes it from that tool and never from a lease.
- Level 4's cause is settled and it is not a size: XNU cannot produce a contiguous run there at all (`vm_page_find_contiguous
  num=4096` scanned 3294013 free pages, yielded 3205 times, refused; PianoCamera won a 16 MiB run earlier in the same boot). So with
  `piano-wifi-iova=1` the window is now mapped from scattered pages through a level-3 table (`8b41e1fe`, written up in
  docs/results-2026-12-08-xnus-allocator-has-no-contiguous-run-left-for-the-radio-so-the-window-is-pages-now.md). Host:
  `dma_window_host: PASS`, `iova_pages_host: PASS`, `PianoWifi.o` through the stack and import checks. **Not on the unit yet.**
- ul174 in flight on `mac-lan`: the collection (`out/build-ul174-kc3.log`, `K273_TREE=$PWD/out/k273/k27-tree PIANO_KC_ONLY=1
  K273_ROOT=k27 LD_CLASSIC=$HOME/bin/ld-classic`), then `out/ul174-esp.sh` builds `ul174-pages.img` from `ul173-dma16.json` with
  `--kc out/k27/kc-k27-native.bin --adt out/k27/from-ul173.adt --carried-store --expect-seed b2583ea517732505
  --expect-store-lba 117735999 --expect-store-part linux_data` (`out/build-ul174-esp.log`). Then `scp` the img+json to
  `out\persistent\` and `tooling/native/esp-write-round.ps1 -ESP ul174-pages.img -Expect <sha> -Tag ul174 -Board <the address>
  -ViaFastboot`. Grade one thing: whether level 4 prints `dma: 16 MiB in 4096 pages of 4 KiB`, whether `tx_stats` leaves zero, and
  whether `en0` comes up active - not whether the build was clean.
- Tooling: `9462468f` keeps COM6 and COM7 out of the first boot's capture. The phase-4 re-ask of the address goes through the root
  pipe on COM6, which that capture used to hold for its whole 420 s - that is why ul173's round reported FAIL-4 while a working
  desktop was behind it.
- The lag is now a number, not an impression (`2b0210c7`): `sysctl -n machdep.piano_dpu_direct_scanout` reads
  `hits=0 fallbacks=16123 cursor=15777 format=334` with every `dpu-*` counter zero (the DPU was never asked), and a copy costs
  `mean-us=20577 max-us=35796` (`R3b DISPLAY`). Two places refuse a frame while IOMFB's slot 1 (the cursor) is in the layer mask:
  `NativeGopDisplay.cpp:4627` (`job.scanoutActive & 2u`) and, one level down, `dpu::singleBaseSwap` (`DpuOverlayPlan.h:230`) with
  `DpuFlip.h:1516` behind it - both want `active == 1`. ul175's job is to make the cursor's route to the hardware plane explicit in
  both and let `gop_direct_scanout_host` and `dpu_flip_host` grade it; ul174's first-boot capture should also carry the boot's
  `composition: layer 0 the frame, layer 1 the cursor ...` line and up to eight `flip refused (name)` lines, which the ring had
  already lost by the time this was read.
- Upstream re-fetched from `mac-lan`: `origin/main` is 0 commits ahead of `8b41e1fe`, so nothing to merge this round.
- Owed, unchanged: the switch in both directions, the controls/backdrop/fullscreen family, `hard reset during a live write`, the
  graded authorization password, `AppleKeyStore`, and the touch axis verdict (a finger).

## 2026-12-08 08:4x acm_fastsim is on the installed line (isFastSim=YES); the join now dies at level 4 for want of a 64 MiB contiguous window

- On the tablet: `ul171-nowifidelay.img` (`3d10f975980eaeb9dfc9065bc9504753d2f38ac26ce831ee080082c16430076b`), built on the Mac, written
  through `tooling/native/esp-write-round.ps1 -ViaFastboot` at 08:28 in one unattended round. `acm_fastsim=1` is on DarwinBoot's line
  (744 bytes) and the kernel says `ACMTRM: isFastSimTarget: isFastSim = YES`; the payload is unchanged (kernel.macho `717cac1b`).
  Full write-up: `docs/results-2026-12-08-acm-fastsim-is-on-the-installed-line-and-the-64-mib-window-is-what-kills-the-join.md`.
- Wi-Fi is the wall now, and it is not the delay: `PianoWifi: dma: no 64 MiB contiguous below 2^36` at level 4 with `piano-wifi-delay=90`
  (ul170) and without it (ul171). Six ladder restarts, all ending at level 4, `en0` never associates, `tx_stats` all zero. The fix is a
  halving retry ladder in `dmaWindow()` (`package/PianoWifi/PianoWifi.cpp:1651`), which needs a rebuilt kernel collection on the Mac.
- The cursor plane is cleared of the lag: 56.27 Hz (on) against 58.67 Hz (off) on the same boot, same probe. The 58 Hz ceiling stays where
  the 2026-12-02 file put it, and the console's `refusals=` field (truncated by the line limit) is the next read on the 655 copies.
- Tooling gaps this round hit: the board's USB address changes every boot, so a pinned `-Board` fails phase 4 while Wi-Fi is down
  (`find-tablet.py` only answers when the round's own capture is not holding COM6); and `daily-checks.ps1:204` was prose without a `#`
  (fixed in `8b322430`). Windows can no longer build ESPs (no mtools, no WSL): build with `ssh mac-lan`, `scp` the img back, flash here.
- Owed, unchanged: the acceptance rows behind a session (`device-switch-round.ps1` both directions, the glass/controls/fullscreen family,
  `hard reset during a live write`, `daily instruments`), a graded authorization prompt now that ACM is in software mode, and the touch axis
  verdict (the newest `logs/touch-axis-*.json` is still "inconclusive"). `slot-retry-count:a` is down to 3; the round repairs it itself at 0.

## 2026-12-08 06:3x the network is ours: airportd disabled, en0 active, https answered

- First association this unit has had: `ul169b-wifidelay.img` at the 06:13:40 boot, `en0 inet 192.168.31.98`
  `status: active`, gateway 192.168.31.1 answering 3/3, `https=200` in 0.35 s, `tx_stats acked` climbing
  (3156 -> 3264 over four minutes). The one change was `launchctl disable system/com.apple.airportd`:
  with the daemon on, level 7 gets to `step 707` and our own power handover cancels the ladder
  (`tx_stats submitted=0`, `noassoc 1`, `en0 inactive`). Full write-up:
  `docs/results-2026-12-08-airportd-off-is-what-lets-our-own-supplicant-join.md`.
- Codified: `tooling/native/piano-wifi-airportd.ps1 -Mode off|check|on` (PASS line `WIFI-AIRPORTD: PASS
  airportd=disabled en0=active https=200`), a graded wi-fi leg in `tooling/native/daily-checks.ps1`, and
  `piano-airportd-kick` now exits 0 instead of asking launchd for a service the owner disabled. Rollback is
  `-Mode on`; the override is on Data, so a rebuilt Data needs `-Mode off` again.
- Still owed, unchanged from the entry below: the cancel itself (`PianoWifi.cpp:4676/4686`), the recorded
  acceptance rounds, the flip-rate question behind the animation lag, and the reason the board reset once
  two minutes into the 05:5x boot. The ladder is one-shot per boot, so every join check needs a real reboot.

## 2026-12-08 06:2x ul169b installed; the network wall is one cancel, and the ADT tail is full

- Detail: `docs/results-2026-12-08-ul169b-is-installed-the-adt-tail-is-full-and-the-cancel-still-arrives-six-seconds-in`.
  The installed set is `ul169b-wifidelay.img` (`0eeb8e41`, ADT `9b5d7aae`), it boots to the desktop, and
  `out/persistent/installed.json` now matches it.
- Two hard facts for whoever picks this up: the ADT's `macos` boot-args set is full (1002 bytes read, `piano-wifi-delay=90`
  added at 1022 was never read), so any new argument must come with a `--drop-arg` of equal length; and level 7 now reaches
  `step 707: the peer's data set-up` before `PianoWifiPowerLifecycleV1 request on serial 0: power 1, join 1` tears it down,
  on every boot, ~6 s after level 7 starts, with `tx_stats submitted=0` - airportd's SET19, not the access point.
- So the next move is the cancel itself (`PianoWifi.cpp:4676/4686`) or keeping that request off the driver during a ladder
  join; ordering the profile later does not help, and neither does a boot argument. Read `WifiUserControl.h` before editing:
  `cancel()` means "the ladder owns it", and `canStart`/`matchesStation`/`permitsRefresh` all key off `nativeOwner`.
- Host fixes: `maint-session.py`'s log no longer dies on a U+FFFD under a GBK codepage (it had abandoned a write round with
  the tablet left in the maintenance image); a hand-run maint-session needs the seven `PIANO_*` variables the round sets, and
  the stock Android set lives at `retained/backups/android-set`.
- Accepted-but-unproven: this write skipped phase 1, so the marker read-back across a reboot is still owed, along with the
  cold-boot triple and the Android round. The board also rebooted itself once, ~2 min into the ul169b boot.
## 2026-12-08 05:4x the join's killer has a name, the desktop is logged in, and the console can read itself  - Full write-up: `docs/results-2026-12-08-the-console-backlog-answers-for-the-early-lines-and-our-own-power-handover-cancels-level-7s-join.md`.   Three things it settles: the early boot lines are reachable without a timed capture (the monitor's `log` verb dumps its   ring, ask it with `piano-console.ps1 -Port COM5 -Line log -NoReply`); auto-login works on this install (`who` reads   `piano console`, Dock and Finder run as piano), so the SecurityAgent/ACM chain is no longer the gate; and level 7's   join is cancelled by our own `piano-wifi-controls` power ON, not by the access point - `PianoWifi.cpp:4676/4686`   cancels a file-sourced (non-native-owner) join on any power ON, and the handover lands 22 ms after `step 705: the peer`. - Next, with no rebuilt kext: add `piano-wifi-delay=90` to the installed ADT's boot args (the arg sleeps at the ladder's   start, `PianoWifi.cpp:9285`, so level 7 begins after the one-time handover). Build it as ul169 from   `out/persistent/ul168-wifiowner.img` exactly as ul168's ADT was made (`--kc out/k27/kc-k27-native.bin` plus `--adt`,   then mcopy `kernel.macho.adt` and read the sha back), enter fastboot with `reset fastboot` on COM5, and write through   `tooling/persist/maint-session.py`. Grade it on one thing only: does `machdep.piano_wifi_tx_stats` leave zero. - Do not read the ladder from a fresh capture: a `-Resident -Supervised` capture writes   `logs/usb-console/resident/com-MMDD-HHMM.log` and ignores `-OutFile`, and a live-owner `.busy` marker silences it. - GPU, for the lag that the owner keeps reporting: the Adreno answers as the Metal device with   `acceleratorPort=answered 10755`, yet every 1 s `R3b WORK` sample reads `submitted=0` while `R3b DISPLAY` shows   493 submitted / 484 shown in 30.7 s (about 16 flips/s) and WindowServer sits at 21 percent CPU. The next GPU step is   the flip rate, not the clocks. - Records: `tooling/native/piano-wifi-scan/piano-wifi-scan.m` and `tooling/native/win-hid-input.py` committed and pushed   as `f8de7620`; `out/persistent/installed.json` corrected to the live `ul168-wifiowner.img` (kernel `717cac1b`, live ADT   `ab95b3ff` - the mcopy copy carrying `piano-wifi-native-boot=0` - image `418915ae`). - Acceptance is still zero recorded: no cold-boot triple, no Android-macOS-Android round, no write-and-reboot read, no   hard-reset self-heal. A GUI session is now a precondition those can be run in, which it was not this morning. ## 2026-12-08 00:1x the join gap: the kernel publishes 32 networks, CoreWLAN sees none  - On the installed `ul163-upstream` the desktop, the auto-login and `sshd -p 2222` are all up; the only daily piece   missing is the network. The radio is not the problem: `PianoWifiScanRefreshV1 scan 411xx completed after 2032 ms:   32 network(s), 0 expired, published`, and the Apple80211 summary reads `1199 scan(s) ... 38379 result(s) served,   1199 list end(s), 32 network(s)`. - The installed `piano-wifi-join` (the `.m` variant) reaches `native provisioning=verified` and then loops   `scan attempt=38 ... candidates=0`: CoreWLAN's `scanForNetworksWithSSID:` returns nothing, so airportd has no   candidate and never sends SET20, `machdep.piano_wifi_join` stays "not set", and `piano-wifi-supplicant` waits for a   LINK that is never made. `networksetup -setairportnetwork` returns 0 and does nothing. - The profile and the gates are right: `/private/var/db/piano-wifi/profile` holds `ssid=Xiaomi_36A1` and   `security=wpa2-psk` under root-only 700/600; `/var/run/piano-airportd-kick` carries this boot's receipt;   `machdep.piano_wifi_native_boot=1`; boot args carry `piano-wifi=8 piano-wifi-iova=1`. en0 still has the shared   constant `02:50:49:41:4e:01`, so our ADT still needs `tooling/adt/set-wifi-address.py --from-wlan-mac`. - Next, as upstream did on the ul10 unit (docs/results-2026-11-28-ul10-wifi-join.md): hand the profile to the kernel   directly with `tooling/native/piano-wifi-join/piano-wifi-join.c`, installed as `piano-wifi-join-native`   (sha `457b7250...`, built on `mac-lan:~/Codex/upstream-tip`), so the driver picks the network out of its own level-6   list and the supplicant answers the four-way. If that joins, the CoreWLAN record path becomes its own work item. - `tooling/native/win-push-file.py` (new): the Windows end of `usb-console.py`'s file push - base64 in verified chunks   over the user pipe, sha-256 before rename. built, to be run: the push of the tool above is what it is being written for. - Two pipe traps found the hard way: the user pipe stops answering for the rest of the boot once a foreground   tool on it has run too long (logs/com-reset.py sends Ctrl-C and closes an open quote, which heals a stuck quote but   not a dead reader), and the resident COM5 capture took COM6/COM7 at 00:12 until capture-com.ps1 started splitting   its own -ExcludePorts argument (see below).  ### The same evening, later: the pipes, and what the console says about the lag  - The resident capture is now the only thing that may hold COM5: `capture-com.ps1` took `-ExcludePorts COM6,COM7` but   `-File` delivers that as the single string `COM6,COM7`, so `-contains` missed and the resident capture opened the user   pipe and the HID port at 00:12. The parameter is normalised right after `param()`, and a `-Resident -Supervised`   start must arrive after the previous owner is gone, otherwise it refuses itself and exits 1. - `piano-console.ps1 -Port COM5 -Line help` answers with the kernel monitor's own list: `log`, `live on|off`,   `echo on|off`, `usb`, `usb cold`, `spmi`, `ioreg` and more below the cut - which is how the console is steered while   COM6 is silent. `live off` before a `help` keeps the reply readable. - COM6 (the user pipe, PianoDwc3 port 1) stops answering after `piano-wifi-join` runs in its foreground: the port opens   and closes cleanly (`port 1 opened (DTR/RTS 3)`) and the kernel keeps logging, but the guest shell never reads again.   Ctrl-C does not bring it back. Recovery needs a reboot, and the reboot itself is one of the acceptance items   (auto-login after a normal reboot), so it is the first thing to do at the next attended-free round. - Read while the console was open: `PianoA830: R3b WORK ... submitted=0 completed=0` with `row0 GPU SLP` most of the   time, yet `gpu va/map` lists WindowServer (10.7 GiB mapped), Dock, Finder, WallpaperAeria and VTDecoderXPCSe. Clients   are connected and mapped and the governor sits at `lvl=1 mhz=160 why=demand`: no CP jobs are being submitted, which is   the shape of the lag, not a clock ceiling. That is where the GPU work goes next.    ## 2026-12-07 22:5x the ESP write path runs on this unit: three reference-machine assumptions removed  - Image to write: `out/persistent/ul163-upstream.img` (`cb89e90d...`), whose `kernel.macho` is `94d10fec...` - the merged   tree's collection (31 natives, `NativeUfs` startup-disk ESP bridge, the two touch firmwares), store carried at LBA   117735999 / seed `b2583ea5`. Board is in ABL fastboot since the 22:22 round stopped at preflight; the live ESP region   still reads `ul141-gpuview.img` (`26069e64...`), which is backed up. - `maint-session` refused it three times for three unit reasons, all now fixed in `tooling/persist/maint-session.py`:   `inspect_esp` demanded BPB hidden = this unit's ESP start, so every image built from the author's chain (hidden   71527424 against our 124289792) failed - including the live ESP as its own rollback source; it now takes the BPB the   build record says it was stamped with and logs the difference. `verify_stock_backups` compared this unit's HyperOS   boot, vendor_boot and init_boot against the reference unit's pinned digests; `android-set/stock-unit.json` (not   committed: unit bytes) now carries ours, assembled from `stock-dump-20261116`'s verified slot-B partitions per   `test-backup-partitions.py`'s convention, and the files are still hashed and compared. And `read_nocache`/   `sha_nocache` opened without `O_BINARY`, so on Windows the digest was of CRLF-grown bytes: the "corrupt backup" was   the reader, not the backup. - Run the round against the **default** session dir: a fresh `--session` has no `boot_a` identity and the pair check   then refuses the 13310 MiB window. Dry run on the default session is green end to end (`boot-a-combined-ul18-sealed.img`   bound 13312 MiB, ESP = ul141, store seed `b2583ea5` valid, GPT clean). - Owed after this boot: the touch three legs (Y has come back inverted on the last two sets), boost above level 2, the   invisible white controls and the desktop calendar/weather, the drag flicker, `scripts/ci/self-tests.py`, the NAM ssbo   GL kit with its Metal bundle and trust cache.  ## 2026-12-07 21:3x the 46-commit upstream batch is merged, and the two fixes it needed are ours  - `upstream/main` `f51637c9..a3754fb2` (46 commits, 90 paths) merged as `cf56a518`, one textual conflict (the governed   defaults pins). Read group by group in `docs/results-2026-12-07-evening-the-46-commit-upstream-batch-read-group-by-group.md`:   the two-session native VT decoder work is upstream's answer to the overlap row in their own release notes and lands on   our bilibili symptom; the GL worker and shader-cache work is real but sits in the kit's newer Metal bundle, which our   installed bundle (`acbc2022?`, no `glcoreir` strings at all) cannot host - queued as its own item with its trust cache. - After the merge: `run-bringup-host.sh` 32 suites all passed (`d2d682e0` fixed the `hevcLevelOverride` call our earlier   sync orphaned), `check-args-defaults.py` 222 defaults 0 failed, `test-piano-pm.sh` clean, `test-policy-checks.py` 3/3   after `63d0aaeb` (0097's kernel halt header had lost our `PIANO_HALT_TRACE_KERNEL=0` fallback), `check-tooling-local-paths.py` OK. - Running: `mac-lan:~/Codex/ul163-build.sh` at `63d0aaeb`, log `~/Codex/logs/ul163-build.log`; the KC SHA must move off   `17cae9e2?` before an ESP round. Board is in macOS (booted 07:01, ssh -p 2222 root@192.168.31.98 works, `lvl=2 cap_mhz=1050`). - Windows hazard recorded: repository symlinks are text in this checkout, so policy-header checks run on the Mac only.  ## 2026-12-07 20:4x four latent breakages between the sync and the collection build, all of them now compiled and tested on the host  Every one of these was hidden because each build died at an earlier kext: `f47ed48c` and `9f2d7ffc` together ate single-node touches (`a82976a4`: a lone node counts at four times the blob level), `PianoTouch.cpp` had a stats line with nine arguments more than format specifiers and a `readFrame` call missing its length (`6cfb455f`, `5c2e1f3a`), `PianoAudio` referenced `AudioLive::late_run` that nobody declared, the stop-completion path left `spk_state` alone so it re-ran every tick and counted every late period, which latched the speaker off for the boot inside a single stall (`5a648c2f` - the mechanism behind the owner's sound disappearing after a few fullscreen switches), and `piano_audio_dsp_link` was called with six arguments against a seven-argument prototype (`6089ad59`, new `piano-audio-guard-recover=N`, 0 is today's behaviour). Both audio halves are missing from `v0.2.2` as published, so a build from the tag stops there too. All five PianoTouch suites and the whole audio suite are green on the Mac; ul162 is rebuilding at `6089ad59`. The standalone loop that found these in about 25 s instead of 8 min: `K273_TREE=$PWD/out/k273/k27-tree PIANO_K27_TREE=$K273_TREE K273_ROOT=k27 PIANO_KC_ONLY=1 JOBS=8 DEVELOPER_DIR=$(xcode-select -p) LD_CLASSIC=$HOME/bin/ld-classic PIANO_TOUCH_FW_DIR=~/Downloads/XiaomiPad8Pro-Ubuntu/xiaomipad-8pro-mainline/firmware/novatek PIANO_TOUCH_INVERT_Y=1 PIANO_TOUCH_CALIBRATION= bash tooling/k27/build-native-<kext>.sh` - run it for one kext, check the exit status yourself, a pipe through grep hides it.  ## 2026-12-07 19:3x why the collection would not link-then-pass: the coupling rule we took from a88c26d ate single-node touches  ul162 came back red at `touch_mt_gesture_stress_host.cpp:323` with `out=0 live=0` while the matrix reported ten blobs, ten points and `maxDelta=600` against a blob level of 100. The rig's contacts are one node wide, so the coupling test that `9f2d7ffc` took from upstream ShengNovatekTouch a88c26d never called them a finger: the reference kept following them, the `1/8` floor that used to hide this by leaving 1..7 counts behind was gone (the +-1 rule from `f47ed48c`), and the ten contacts were equalised away before the tracker ever saw them - `minOnsetNodes = 2` finished the job. Reverting `TouchMatrix.h` alone still failed, which is how we knew both halves were involved. `a82976a4` keeps both protections where they belong: a lone node counts as a finger at four times the blob level, the level the tracker already confirms at once, and the coupled rule keeps the weaker band where a drifted electrode actually lives; the spike row in `tests/touch_host.cpp` moved below that level so the two suites state one rule. All five PianoTouch host suites are green on the Mac (ASan/UBSan) and ul162 is rebuilding at `a82976a4`; **the finger legs on the board have not been run on either of these rules**, so the touch-flip, touch-axis and touch-axis-lr legs stay mandatory on the next round.  ## 2026-12-07 19:2x the upstream read, ref by ref: nothing left to merge, and the one kernel take still open  `upstream/main` `f51637c9` and `hlf1997/main` `56684681` are both ancestors of our HEAD, and `openarmboot` tip `64a50606` is exactly the pinned commit, so there is no upstream source left to bring in. PR 14 (the piano SPI IPI storm), PR 12, PR 11, issue 6 both halves, issue 7 and issue 9 are each already carried - the rows that decide it are in `docs/results-2026-12-07-the-upstream-issues-prs-and-assets-one-by-one-and-the-one-take-left.md`, together with the three release-asset CDHash digests and the note that `v0.2.2` itself leaves the overlapping-stream hardware decode falling back to software decode. One take is open: issue 8 (shared-cache AUTH remapped per exec on a fixed-user-PAC-key native build). It is a kernel patch, so it waits for the kernel lane, and the gate is two cheap facts: does our native kernel keep fixed user PAC keys, and what does one of our boots count for unnests.  ## 2026-12-07 18:1x why ul155-158 produced no image, the words that had no owner, and the lanes read commit by commit  - The KC has not been rebuilt since ul141 because `build-native-piano-dwc3.sh` died in its extra-vtable mini link and the   wrapper reported `build exit=0`: the real error was `com.unixnu.driver.PianoDwc3: unresolved symbol _piano_spmi_words`.   The descriptor already names PianoA830 as a library, the kext list already links PianoA830 first and the import check already   carries `--library-prefix _piano_spmi_words`; only the definition was missing. PianoSpmi.h says the board kernel owns it (k27   0097, past this tree), docs/spmi-lock.md says PianoA830 owns it, and nothing defined it. `93bb181d` gives PianoA830 the words   beside the SCM/rail/MM-vote words it already owns; `07dfc7b3` repins the eight `args-governed-defaults` rows the block moved   (`check-args-defaults.py`: 222 checked, 0 failed, run with PYTHONUTF8=1 on Windows). ul161 rebuilds the collection on the   kernel we can link today (k273 0089). - The standalone root (`K27_BUILD_ROOT`) is not usable here: `K27_SOURCE_REPO=$HOME/Codex/xnu-src` is 21 MB, not a clone, so   staging dies at `patches/k27/0058` on pinned XNU. The relink route (clone the 4.7 GB tree, apply past 0066) dies at   `patches/k27/0067` on `bsd/kern/ubc_subr.c:106`. Both stay open; the halt trail and the masked-attach armcpu row therefore   stay out of the collection, exactly as the fallbacks in `a63fd8de` already assumed. - Upstream read went commit by commit for all 32 pins (`docs/results-2026-12-07-the-pinned-lanes-commit-by-commit-...`):   ArmCpu's 17 commits are already `patches/armcpu/0003-0008`, the solid-state identity is `58669342`, SAE is ours, the LE event   mask is `67980b14`. Taken: ShengNovatekTouch `988239b0` as `f47ed48c` (the reference waits eight clear frames and never stalls   under its own 1/8 rate), host suite green including the two new checks. - Next: watch ul161 to a linked collection, then `build-k273-esp.py --base out/persistent/ul141-gpuview.json` (the Mac has no   `installed.json`, pass `--base` explicitly) with the ul161 KC, scp to `out\persistent\`, `esp-write-round.ps1`, then the rows   still open from ul141: `machdep.piano_gpu_boost` above level 2 with `boost #N:` and rising submits, the touch-flip/axis suite,   and the switch chain (`firmware/selector` parity, `tooling/openarmboot/spec-check.py`). ## 2026-12-07 evening upstream v0.2.2, the five imports, and the ul157 collection that has to carry both  - Merged `upstream/main` = tag `v0.2.2` (`f51637c9`, 44 commits, 81 files) as `665d0b13`; no conflicts, and the six   files both trees touched kept both sides (the `--switcher` menu beside upstream's RAM-SKU read in   `tooling/k273/build-k273-esp.py`, our `fcntl`-free `maint-session.py`). What we actually wanted from it: the daily   profile pinned `piano-cpuidle-pd=0` (`REA-early-boot-freeze`), the row-66 wallpaper-aerials fix in   `package/PianoVideo/vt/PianoVideoVTHost.cpp`, and `desk-login.sh --device/--ssh` for the login window. The freeze pin   changes nothing here yet: `out/persistent/ul141-gpuview.json` carries no `piano-cpuidle*` token at all, so our unit   already runs the compiled default 0 - our parks are not that path. Full account:   `docs/results-2026-12-07-upstream-v0.2.2-came-in-clean-and-the-freeze-fix-it-pins-is-what-we-wanted-most.md`. - Validation of the merge on the desk Mac: 164 self-tests from the touched directories. Two were ours and are fixed in   `fceaa6c8` (restart patches 0135/0136/0138/0141 had no `diff --git` headers, 0141 had four stray CRs; `WRITE-PLAN.md`   link). Five needed Pillow, now installed on the Mac. The rest - `vt_contract_host`, `test-piano-guard.sh`,   `test-piano-halt.sh`, `test-restart-arm-lock-order.py`, `test-still-wallpaper.py`, `test-abl-state.py`,   `test-partition-safety.py`, `test-store-switch.py` (`maint.need_bound_store`), `test-unit-profile.py`   (`unit_profile.parse_head`), `test-nocache-read.py` (`maint_session.O_RDONLY_RAW`) - fail identically at the pre-merge   commit in a second worktree, so they are our fork's existing drift, not merge damage, and they are open work. - Kernel parity is the real gap and it is written down rather than papered over: the kext sources import the halt trail   (k27 0097) and the ArmCpu masked attach, and no 27.3 kernel this host can link against exports them. The 27.3 clone   refuses the renumbered patch (it is a pre-renumbering snapshot: its `sysctl.c` still calls the console door "k27 0086"),   and the standalone build from the Apple mirror stops at `k27/0058` not applying to pinned XNU - reproduced again today,   `logs/ul157-xnu-stage.log`. Upstream's own `docs/build-identities.md` says the reference kernel came from a private   tree 427 source files away from the tag, so this is not a pin we can refresh. - `a63fd8de` makes the kext side honest about it: `build-native-kext.py` reads `K27_KERNEL`'s exported symbols and defines   `PIANO_HALT_TRACE_KERNEL=0` / `PIANO_ARMCPU_MASKED_ATTACH=0` for whatever it lacks; the halt refusals are what the   installed image already does, and `PianoRscIrq` now performs the masked attach's own sequence (attach, mask before the   TCS is armed, read group/enabled/priority from the distributor) and still requires `kPriority << 8 | 1`. - Running now: `mac-lan:~/Codex/upstream-tip` `logs/ul157-kc.log` - `PIANO_KC_ONLY=1 K273_ROOT=k27` with kernel   `kernel-k273-0089-s0001-native.macho`; args governance passed (221 rows, 0 failed) and the A830 host suite is the long   leg. Next when it is green: the ESP from `out/persistent/ul141-gpuview.json` with `--switcher`   (seed `b2583ea51773`, store `linux_data@117735999`), scp back, `tooling/native/esp-write-round.ps1 -Tag ul157`, then   `board-window-suite.ps1` with the three touch legs, the widget plate and `acceptance-summary.ps1`. The board answers   neither ssh nor fastboot right now; the resident capture (`capture-com.ps1 -Resident`) is up, so its next words land   in `ufs227-com.log`. ## 2026-12-07 15:1x the bigger sync loss: the no-board GPU cap, and what upstream still has that we do not  - `e6b67916` (the public-tree sync, 11:00 today) did not only drop the touch diagnostic: it reverted `4c190908` (2026-12-05,   the no-board GPU cap) in all four source files and kept only `tests/test_r3b_noboard.cpp`. Since then   `run-a830-host-tests.py` could not build that test, so `build-native-piano-a830.sh`'s gate was red and every collection   build died there (`logs/ul154-kc.log`). Restored and resolved against the gpu-thermal-latch and docked-band code, with   `machdep.piano_gpu_state`'s hold reason 2 now silent while the guard runs on the tsensors, and the `R3b LV` line carrying   `noboard=` beside the newer profile/mode columns. `tooling/k27/args-governed-defaults.txt` re-pointed (8 rows, +13..+15   lines): `221 governed defaults checked, 0 failed`. Nothing measured on the board yet. - `--switcher` was gone from `tooling/k273/build-k273-esp.py` (dropped by `dda76f3a`): the constant, the `config_text`   parameter, the option, the record field and the menu read-back. All restored, plus four new cases in   `tooling/persist/test-k273-only.py` (with and without `--switcher`): `PASS: 0 failure(s)`, 205 checks. Pushed as `d9f7417e`. - Every ranked upstream item re-checked against this tree rather than against the pin (section 3 of   `docs/results-2026-12-07-the-public-tree-sync-had-also-dropped-the-no-board-gpu-cap-and-upstreams-queue-is-mostly-ours.md`):   the UFS write-invalidate fix and the ArmCpu timer-PPI raise are already ours (`RootCommands.h:367`,   `patches/armcpu/0004`); the GopFramebuffer snapshot rules and the QcaBluetooth LE changes are for other bases; SAE is an   architectural port (their supplicant restructure against our own `PianoWifi` + `piano-wifi-supplicant`); the only cheap new   thing is `ArmCpu 7620b651`'s boot SPI-IPI serialization, queued as our patch 0008 for the collection after this one. Pins   stay locked. - Build line: the A830 host suite is running with the restore (`logs/ul155b-a830.log`), and a chain   (`~/Codex/ul155-chain.sh`) starts the 27.3 collection (`PIANO_KC_ONLY=1 K273_ROOT=k27`, `ADRENO_FIRMWARE_KIT`,   `PIANO_GPU_FW`) as soon as it is green. Next: the ESP from `out/persistent/ul141-gpuview.json` (seed `b2583ea5`,   store `linux_data@117735999`), then `tooling/native/esp-write-round.ps1`. The switching legs stay on   `tooling/native/switch-round.ps1` (PC-side `boot_a` swap; the installed `boot_a` is `df6d5a18`, so pass   `PIANO_MACOS_BOOT_A_SHA256`): `fastboot boot` of a selector image stays forbidden (the 2026-12-07 write-plan gate failure). ## 2026-12-07 15:0x the touch rules the upstream author fixed on hardware, and a diagnostic our own sync had dropped  - Touch, on the desk Mac only: `TouchMatrix.h` freezes the reference now only for a rise with a coupled neighbour, so one   drifting electrode cannot hold the reference still for the rest of the session; `TrackConfig::minOnsetNodes = 2` stops a   single-node spike from starting a contact. Both from upstream `ShengNovatekTouch a88c26d`/`988239b`, expressed in our own   tracker rather than by taking their file (UPSTREAM says our tracker is ours). `tests/touch_host.cpp` covers both new   rules and passes, as do `touch_mt_host`, `touch_native_host`, `stylus_hid_host` (2281) and `touch_irq_status_test`.   Nothing measured on the board: the complaint this is aimed at (touching fine at boot, then reporting nothing, or   reporting taps nobody made) needs the board's own `touch-flip`/`touch-axis` legs and a long-usage watch. - Found while doing it: `touch_host.cpp` has not compiled since the dp2 take `dda76f3a`, which reverted `Nt36532.h` and   `PianoTouch.cpp` but kept the test. The torn-frame breakdown (`TornEvidence`, `piano-touch-reread`, the bad-frame   counters) is restored and resolved against the current frame loop. That file is the gate of   `tooling/k27/build-native-piano-touch.sh`, so the PianoTouch kext build was one step from red and nobody saw it because   the collection build dies earlier, today on the Adreno830 pinned-kit fetch. - The wider question -- did a take-upstream merge eat any of our other fixes -- is answered for 2026-12-03 onward: 12 lines   in 8 files, all of them `k27 NNNN` comments renumbered by the restart-series renumbering. Method and the PianoTouch story   are in `docs/upstream-pins-2026-12-07.md`, which also holds the scan of all 32 pinned sources against upstream. - Still open on the build line: `ul153` died on the Adreno830 host-suite kit fetch (the pinned `AdrenoFirmware` checkout on   the desk Mac is at its pin now, so the fetch is the flaky part, not the state); the Adreno830 firmware `test_sha256` pair   needs the stock firmware directory the way `run-host-tests.py --pins` expects it. ## 2026-12-07 14:0x every pinned source measured against its upstream branch, and the per-user keybag answer taken  - All 32 `unixnu.lock` sources compared with their upstream branch: 9 identical, 21 drifted, `Mu-Silicium` unmeasured (its   clone flakes from this host). Per-source verdict and the ranked queue: `docs/upstream-pins-2026-12-07.md`. Raw tips,   commit lists and the blobless clone trees are on this host (`logs/pin-tips.json`, `logs/pin-local-log.json`,   `E:/project/upstream-drift/upstream-drift`) so the next scan starts from fetches rather than clones. - Taken: upstream `AppleKeyStoreState a6f1434` into `package/AppleKeyStoreState` -- a device-state query for a per-user   macOS session handle (below -3, e.g. -501) answers `kIOReturnNotFound` instead of the device bag's DER, which is what   MobileKeyBag needs to report -8 and let LocalAuthentication go through OpenDirectory. That is the road the   password-accepting-nothing prompt and the placeholder widget plate are on. `test_closed_boundary.py` PASS on the desk   Mac with the two new assertions; nothing measured on the board yet, so the two plates stay open. - Not taken, ranked next in the same doc: WiFi (SAE/TKIP supplicant + the UFS multi-UPL DMA window as one change), the   touch reference-gating and 2-node-onset rules (`TouchMatrix.h:321` freezes on any node at half the threshold, the same   failure the upstream author fixed after hardware), the `GopFramebuffer` snapshot-lock/teardown pair against our   drag-time flicker, and the `uefi-sheng` pre-OS guard pair with the OpenArmBoot rollback entry. - `scripts/fetch-pins.py --outdated` cannot run on Windows (HTTPS to github.com:443 resets); SSH `ls-remote` plus   `--filter=blob:none` clones do. `upstream/main` is still `e6b67916` and `main` stays 0 behind it. ## 2026-12-07 13:1x the tablet's zone was US/Pacific, now Asia/Shanghai, and the widget row re-measured without luck  - Clock was never wrong (UTC matched the PC to the second); `/etc/localtime` pointed at `US/Pacific`. Fixed on the   installed unit with `systemsetup -settimezone Asia/Shanghai` (reads `Mon Dec 7 13:04:06 CST 2026` now). Fresh sets   still inherit the seed zone: the place to fix it is the post-boot phase of `tooling/native/selector-install-round.ps1`,   not `piano-first-login.sh` (login items only). Evidence:   `docs/results-2026-12-07-the-installed-clock-was-right-and-the-timezone-was-us-pacific.md`. - Widget plate re-asked on the live board: `widget-host-check.ps1` says `calendar=0` before and after `-Fix` (same   `ink 2348 (5.44%)`), and chronod after a kickstart does only placeholders with `hasDefaultIntent: NO`. Recorded in   `docs/results-2026-12-07-the-supply-side-answers-chronod-still-resolves-no-default-intent-and-the-plate-stays-placeholder.md`. - Collection build: the Adreno830 kit fetch from GitHub failed a second time and left an empty   `out/native-kexts/PianoA830/host-tests/kits/AdrenoFirmware`; the board/macOS/upstream suites passed and   `git ls-remote` answers fine, so it is bulk-transfer flakiness on the Mac. Debris cleared, build restarted   (`logs/ul153-kc-legacy2.log`). If the kit fetch flakes again, seed the three kits from   `~/Codex/upstream-tip/unixnu-research` the way the XNU mirror was seeded. ## 2026-12-07 13:0x where the touch gate actually lives, so nobody rebuilds it  - The touch axis regression is already a gate, in two places: `board-window-suite.ps1` runs legs `touch-flip`   (`touch-flip-check.ps1`), `touch-axis` (`-Axis ud`) and `touch-axis-lr` (`-Axis lr`) at lines 185-187, and   `acceptance-summary.ps1` turns `logs/touch-axis-<tag>-live.json` into the row with the driver's own decode   (lines 291-321, including the `the glass decodes Y reversed, as this unit is mounted` line and a `missing` row that   tells you to run the probe). `daily-checks.ps1` line 132 reads the same json set. Nothing new is needed for the   `add touch to the checklist` request; a flip regression fails the suite leg and lands as a row. - KC on the legacy route is running now: `exec bash tooling/k27/build-native-image.sh` after the `0089` kernel line   was chosen (`logs/ul153-kc-legacy.log`), with the Adreno830 host suite green this time (`region0_allow_check: ok   (7 allowed runs, 1288 MiB; 13 never spans)`, kit firmware staged). ## 2026-12-07 12:5x the standalone build breaks at `0058`: the exported series is internally inconsistent  - Inputs all verified: vma2 base from `fetch-k27` (pin match), 49 baseline patches at `abcbc18f` (`k27-inputs.py   baseline` rc=0, fetched on the Windows host because `raw.githubusercontent.com` resets connections from the Mac),   XNU `ac9718fb` from a local shallow mirror. `0001`-`0057` apply with `git am`; `0058` fails at   `osfmk/console/serial_console.c:534` because its context still carries the pre-governance wording of `0055`.   Both patches are byte-identical to upstream, so the defect is upstream's. Detail and repro in   `docs/upstream-sync-2026-12-07.md`. - Device line therefore stays on the legacy relink tree: `K273_TREE=`pwd`/out/k273/k27-tree PIANO_KC_ONLY=1   K273_ROOT=k27 tooling/k273/build-k273-image.sh` (log `logs/ul153-kc-legacy.log`), expected `kc_natives` 29 to 30   with `com.unixnu.driver.AppleKeyStoreState`. Standalone becomes a separate branch whose first task is refreshing   `0058`'s context while keeping the `DBGR` header and `PSTORE_HDR_BYTES`. ## 2026-12-07 12:4x the standalone kernel build is running on the desk Mac, through a mirror  - Apple OSS `xnu` at `ac9718fb` cannot be fetched on either host over HTTPS (GitHub bulk transfer stalls at tens of   KiB/s; the Mac stalls under 1 KiB/s, and the Mac has no GitHub SSH key). Windows fetched it shallow in 12 min,   `E:\project\xnu-mirror-r1`, tarred the `.git` to `mac-lan:~/Codex/xnu-src`, and a by-SHA `--depth=1` fetch from   that copy returns the pinned commit. `K27_SOURCE_REPO` is upstream's supported hook for exactly this. - Running now: `mac-lan:~/Codex/ul152-standalone.sh` with `K27_BUILD_ROOT=~/Codex/upstream-tip/out/kernel-build`,   `K27_KC` from `fetch-k27`, `K273_KC` from `out/inputs/k273/kc/kc273-mac17j.bin`, `LD_CLASSIC`   `48cd5258`… and `K27_KDK_HEADERS` digest `78f485c0`…. Log: `logs/ul152-standalone.log`. - Our 27.2 KDK image has the thin modern layout (`KDK_SDK.pkg/Payload` with 31 headers, no `.kdk` bundle), so   `tooling/ci/stage-kdk-headers.sh` finds nothing; `~/Codex/kdk-stage2.sh` stages the same filters from that payload.   The kernel stage is the check that the subset is what the build wants. ## 2026-12-07 12:2x the upstream read is complete, and the three suites we were not running now run  - Re-audited upstream: `upstream/main` is still `e6b67916`, `main` is 0 behind, every added line of the 529-path sync is   present at `main`, and the 30 paths that still differ are deliberate. Detail in `docs/upstream-sync-2026-12-07.md`. - First local runs on `mac-lan:~/Codex/upstream-tip` (now `755e5152`, merged to `main` `5915bd13`, stale   `NativeGopDisplay.cpp` working copy replaced by the committed fix): `make -C firmware/bootmenu test` passes 8 suites   including the AArch64 register check, and `tooling/kernel/test-k27-kernel.py` passes 5 tests. - `k27-inputs.py fetch-k27` produced the pinned vma2 base at `out/inputs/k27/kc27.bin` (fileset digest matches   `tooling/repro/pins.json`); the 27.3 base stays `out/inputs/k273/kc/kc273-mac17j.bin`. - Standalone kernel build started under `out/kernel-build` (`logs/ul152-standalone.log`), which retires the last   private-source input. Found on the way: `stage-kdk-headers.sh` does not match our KDK payload layout, so the subset is   staged by `~/Codex/kdk-stage2.sh` with the same file filters and a locally computed `--hash-tree` digest. - Next: rerun the A830 host suite with the standalone env (`test_r3b_noboard` passes on its own, the kit fetch flaked),   then the kext stage with `K273_KERNEL` and `K27_RECIPE_DIR` from this build instead of `K273_TREE`. ## 2026-12-07 11:5x the 529-path upstream sync lands, three export gaps close, and the 27.3 GOP instance hits kalloc's ceiling    - Read `e6b67916` and merged it: `main` `dbe2cff5` (pushed), build tree `mac-lan:~/Codex/upstream-tip` `eb461182`, whose   content is now byte-identical to `main`. Full read, what we took, what it costs: `docs/upstream-sync-2026-12-07.md`. - Closed by the sync, not by us: `NativeUfs/StoreWindow.h` (the Data write gate header no revision had, which is why   neither `main` nor `upstream/main` could build a collection), `build-native-apple-keystore-state.sh` (the keystore kext   that the widget gate needs), and `NativeGopDisplay/CopyRows.h` with the seventh `gopshot::BusyReason` our driver already   uses. `unixnu.lock` drops the private `pin "k27"` for public `xnu`/`libdispatch`/`libplatform`/`AvailabilityVersions`,   `tooling/repro/pins.json` pins both Apple KC bases (the 27.0.1 vma2 member fetched from Apple's IPSW matched   `kc27.bin` byte for byte upstream), and the baseline origin commit `abcbc18f` is present here in `~/Codex/k27-tree`.   The legacy relink contract changed: `K273_TREE=$PWD/out/k273/k27-tree` must be named now. - Cost, fixed here: with the sync's 3798-lines-larger driver and the 27.3 `IOMobileFramebufferLegacy` at 9120 bytes,   `sizeof(NativeGopDisplay)` measured 16392 and `OSDefineMetaClassAndStructors` refused it (16 KiB kalloc ceiling; the   k27 line's 7640-byte base is why this never showed). The layer-kind census is now allocated in `ensureBuffers`   (instance 15760, measured with `NATIVE_GOP_IOMFB_ABI=2`); the gop host suite passes on the Mac. - Cost, open: `patches/k27/0078-0089` is twelve duplicated prefixes (upstream's volfs/volgrp/sleep/boot-guard series and   our `piano-restart-*` family, which is what the installed kernel runs). No kernel rebuild until they are one ordered   series - our numbering runs to 0129, so upstream's renumber at the tail. - Running: `logs/ul151b-kc-aks.log` (keystore kext + the sync's display driver, one collection). Next: confirm   `kc_natives` 29 to 30 with `com.unixnu.driver.AppleKeyStoreState` present, ESP set from the ul141 record, the   maint-session write round, then `widget-gate-check.ps1 -Minutes 10` and the display gates as the newer driver's baseline.  ## 2026-12-07 10:5x upstream read, our codec proven equal to the published one, and the collection rebuilt byte for byte on the installed lineage  - Upstream itself is quiet: `lenzhang/UniXNU-xiaomipad8pro` main is still `1bcbbfaa` (v0.2.1, merged as `5ce0cad2`) and PRs 10-12 are   accounted for. The unread pile was `lenzhang/openarmboot` (v1.0.0-rc1, `64a50606`), which the goal names for multi-OS boot; it is   now pinned as `[pin."openarmboot"]` and read-only (nothing vendored). Layer by layer, what it offers and what piano already runs:   `docs/upstream-openarmboot-2026-12-07.md`. - Adopted: `make -C firmware/selector parity` (`03a11f21`) compiles `firmware/selector/bootflag.h` next to upstream   `include/openarmboot/bootflag.h` and compares them over every byte, every writer request and 64 selector input combinations:   **9881 checks, 0 failures** on `mac-lan` (10:2x). And `tooling/openarmboot/spec-check.py RECORD.json` (`e91fcc77`) reads our ESP   manifest out of a build record, scores it against spec 01, and then runs upstream's own validator. On `ul141-gpuview.json` both   agree on exactly two hard errors: our `android-default` / `macos-default` entry actions are not in spec 02's five-action vocabulary   (a persistent default is a writer request, 4 and 5). Everything else it prints is a v1.0 key we do not write (`[control]`, `role`,   `guard`, `health_milestone`, `rollback_id`, the `/EFI/OpenArmBoot/armboot.toml` path). - The single idea worth taking next: spec 02 5.3's pre-OS guard FSM with a rollback payload. We arm and clear `0x4A` from macOS   (k27 0063) but the ESP has no last-known-good entry, so a bad build still needs a person. Upstream states the invariants we lack:   write `0x58` so the next manual power-on is not locked out, verify the rollback payload exists before choosing it, and shut down   instead of parking in fastboot below 3600 mV. - Reproducibility, measured: `PIANO_KC_ONLY=1 K273_ROOT=k27 tooling/k273/build-k273-image.sh` at `d4ffa252` reproduced the installed   collection **byte for byte** (`17cae9e2...`, `mac-lan:logs/ul150-kc-control.log`). Two inputs were missing on the build host and are   restored or recorded: `piano-boot.dtb` (pinned `50636eff...`) and the inputs directory itself (now a symlink into `~/Codex/dp2-main`);   the 27.3 root triple is gone from both machines, and the control proves the collection does not need it. - Blocker found, upstream's, not ours: `main` and `upstream/main` cannot build the collection at all - `NativeUfs.cpp:64` includes   `StoreWindow.h`, added by upstream `ed84c31f`, and that header exists in no revision of either repository. It is the Data-store write   gate, so we do not invent it. ul150 therefore builds on `codex/ul150-lineage` (= `d4ffa252` + `6a770218`, the keystore package,   descriptor and kext-list row taken from `0b329967`), which is pushed. Full write-up:   `docs/results-2026-12-07-upstream-nativeufs-includes-a-header-no-revision-has-and-ul150-builds-on-the-old-line.md`. - Two gates touched: `0b329967` repoints the stale `piano-thermal-adc-s` row in `tooling/k27/args-governed-defaults.txt` (it stopped   every build from main). Still red and needing a decision, not a rename: `test-repo-manifests.py::test_patches` against the six   duplicated `patches/k27/00NN` prefixes (0083/0085/0086/0087/0088/0089). - WIP preserved: the uncommitted `--carried-store` builder work conflicted with the merged `build-k273-esp.py`, so it is parked as   `~/Codex/backups/carried-store-2026-12-07.patch` and `logs/carried-store-2026-12-07.patch` (153 lines, unfinished, its own test in   `tooling/persist/test-k273-only.py`). - Running now: the keystore collection on `codex/ul150-lineage` (`mac-lan:logs/ul150-kc-aks.log`). Next once it is green: the ESP set   from `--base out/persistent/ul141-gpuview.json --entry macos --switcher --root-part linux_rootfs --kc out/k27/kc-ul150-aks.bin   --adt out/adt/piano-k27-ul113a.adt` (confirm `kc_natives` 29 to 30 and `com.unixnu.driver.AppleKeyStoreState` present), the   `maint-session.py` write round, then `tooling/native/widget-gate-check.ps1 -Minutes 10` for `KB1 true / KB2 inGracePeriod /   KB3 ClassA` and `BLOCKED 0`. Also still open from the previous round: the `-Fullscreen` white-control arm, the flip-drain plan 1,   `piano-boot-quiet` never installed, the touch-axis finger rerun, and the acceptance table recompute.  ## 2026-12-07 05:1x a fixture arm that was never asked: Safari drops the query on a file:// URL, and what the first arm that ran said  - The GitHub sign-in the owner saw (`http://127.0.0.1:3901/?code=...`) was Git Credential Manager's GitHub OAuth   (Chrome history at 02:41, `client_id=0120e057bd645470c1ed`), provoked by an HTTPS `git` operation against   `https://github.com/UniXNU/UniXNU.git` in the `D:\Temp` clones used for the FD-patch hunt. Both that repository and   `apple-oss-distributions/xnu` answer an anonymous `ls-remote`, so nothing was needed: no credential was stored   (`cmdkey /list` has no GitHub entry), and the callback's listener had already exited, which is why the page came up dead.   Every remote of this repository is SSH and `gh` is not installed here; `credential.https://github.com.interactive=false`   is now set globally so a future HTTPS fetch fails instead of opening a browser at 03:00. - Windows is usable again for the install path: `maint-session.py`, `fetch-chunks.py` and `test-persist.py` no longer die on   `import fcntl` (e5e86c2e). `maint-session.py --list` and `test-prepared-maint-image.py` pass here; the pad2, pool, k273-only,   data-store and partition suites still spawn POSIX helpers and stay the `run-tests.sh` job. - A set carrying `native-gop-display-damage=0` was built, copied, and abandoned at phase 0: that value is in the daily   profile's forbidden list with a measured round behind it. No boot of it happened; the ledger wording that invited the repeat   is fixed (2e057aa6, docs/results-2026-12-07-the-damage-arm-was-about-to-be-re-armed-for-a-question-already-answered.md). - Why `overlay-controls-check.ps1 -Backdrop` graded UNKNOWN twice: `open -a Safari "file:///...?pause=9000&thin=1"` reaches   Safari as the bare path - the query and the fragment both go - so the clip never paused (the fixture's own status line read   `playing ... t=29`), `gop-shot` refused the moving scanout, and the grader found no thin tints because no arm had been asked.   The leg now stages one copy of the fixture per arm with its parameters baked in (`window.PIANO_PARAMS`; a real URL parameter   still wins), and one array-literal precedence bug fell out with it: inside `@(@('thin', 'pause=' + $PauseMs + '&thin=1'))` the   comma binds tighter than `+`, so the element arrived as the bare `pause=`. - The first arm that actually ran is a result, not a tooling note: `logs/ul143bk-overlay.log` 03:52 grades   **PASS - both bars are on the panel over the clip (red 16112, green 16960, ratio 1.05), glyphs included**. A page's own   overlay chrome and its white glyphs do reach the glass on the installed set, and the `backdrop-filter` bar is not the one   that disappears. `osascript` is not a way to navigate Safari here: telling Safari to set a URL hangs on Apple Events   consent, which is a hand at the keyboard. - Next: the backdrop pair from `ul143bk2` (in flight at the time of writing), then the same staging for the other legs that   open this fixture with a query (`element-fullscreen-round.ps1`, `control-on-panel-check.ps1`), then the widget supply   question: `CalendarWidgetExtension` never starts and `widget-host-check.ps1 -Fix` does not start it   (`logs/ul142fix1-widget-host.log`, 03:26).  ## 2026-12-07 03:0x dp2 build: the pianoPkg series is fixed, the UniXNU series and the k27 baseline are not reproducible from public pins  - Fixed and pushed: `firmware/patches/0008` re-cut onto `piano-uefi 31545f9` and `0007` set aside as obsolete there (`9fc0c325`), so   `setup-mu.sh` now clears the pianoPkg stage it used to die in. Evidence and the porting rule:   [results-2026-12-07-the-pianopkg-series-meets-the-pinned-piano-uefi.md](docs/results-2026-12-07-the-pianopkg-series-meets-the-pinned-piano-uefi.md). - Blocked, with evidence in [results-2026-12-07-what-the-dp2-pins-reproduce-on-a-clean-host.md](docs/results-2026-12-07-what-the-dp2-pins-reproduce-on-a-clean-host.md):   (1) `firmware/patches/unixnu/0010-0012` do not apply at the pinned `UniXNU d830d23b`, and `0010`'s pre-image blob `5224243` is in no   commit of `UniXNU/UniXNU` (1839 commits, all refs) - so the FD needs the UniXNU revision the dp2 reference build used;   (2) the 27.3 relink needs a k27 baseline whose `patches/xnu-12377` applies; it does not take Apple tag `xnu-12377.121.6`   (`ac9718f`) at `0001-their-21-patches` (`make_symbol_aliasing.sh:34`, `config/MASTER:328`), and our old tree is a third variant. - Still true and reusable: pins 28/28 materialised, the 27.3 Apple inputs verified pin-for-pin, `kernel-k27-0066-native.macho` rebuilt   in `~/Codex/k27-tree` tonight, dp2-main switched onto branch `dp2-line` = the fork's `main`, and the Mac's stale local `main`   contributes nothing the fork lacks. - Next: ask upstream for the two bases (UniXNU commit for `0010-0012`; the Apple revision behind `patches/xnu-12377`) and, while that is   open, build and host-test the dp2 `package/*` drivers and kext set, which does not need either kernel rebuild; the installed FD and   kernel keep working, so the acceptance ledger can run against a driver-level dp2 update without pretending the kernel line is done.  ### Ops state at hand-off (03:1x)  - Nothing runs on the Mac any more: the retry/build helpers under `/tmp` were removed after six of them turned out to relaunch themselves   (the heredoc terminator landed inside the file, so the launch line became the script's last statement; `prep2.sh` had reached 2798   iterations). Write helpers from a file or with `printf` lines, and re-read the file with `tail` before launching it. - `~/Codex/k27-tree-dp2` is a staged baseline that is deliberately left unpatched: pinned k27 entry tree, clean Apple   `xnu-12377.121.6` (`ac9718f`) at `out/k27/xnu`, plus `out/k27/kdk-notb` and `out/x12377` reused from `~/Codex/k27-tree`.   The Apple source is also at `/tmp/xnu-12377.tar` (92 MB, from `apple-oss-distributions/xnu` tag `xnu-12377.121.6`) and   `D:\Temp\xnu-12377` on the Windows host, so it does not have to be fetched again. - `/tmp/dp2-build.log` had its 2798 duplicate `prepare rc=1` lines filtered out; the surviving tail is the real sequence. - Disk: 28 GiB free on the Mac; a from-source kernel needs the cleanup of `~/Codex/upstream-tip/out/{persistent,root-shim}` decided first,   and that decision follows the inode check recorded in the section below. ## 2026-12-07 02:5x dp2 build host stood up; a derived-cache deletion that was really one aliased copy, and the recovery  - Mac build host for dp2 is live: `~/Codex/dp2-main` (merged main `aca3432b`), brew nasm/mtoc/acpica installed, `~/.config/piano/env` supplies   `PIANO_K27_TREE=~/Codex/k27-tree` (the baseline series 0001-0054 the dp2 patch files apply onto) and the Novatek firmware dir; check-host reads   0 FAIL. `scripts/fetch-pins.py` is running; the Apple inputs come from `tooling/repro/fetch-ipsw.py` (the SKILL toolkit), queued next. - Incident, recorded honestly: freeing disk, `rm -rf ~/Codex/upstream-tip/out/inputs` removed 42 GiB that looked like the second of two copies.   It was the only one: `~/Codex/native-main/out/inputs` was a SYMLINK onto it, so the earlier `rsync -c` identity check had compared the directory   with itself. The rule this teaches: `ls -ld` both paths and check inode/link BEFORE deleting any "duplicate"; a size-identical pair can be one directory. - No unique data is lost, all re-staged or re-fetchable: the canonical Apple 26C5035r inputs live in `retained/apple-26C5035r` (32 GiB, decrypted   AEA dmgs with hash sidecars) on this machine; the seed base for the installed store (`b2583ea517732505`) survives on the Mac at   `~/Codex/piano-esp/out/base/b2583ea517732505/` (base.json, kernel.macho.trustcache, scratch-data.img), and its trustcache/scratch-data were copied   into `dp2-main/out/inputs` as real files that same night. `piano-boot.dtb` survives at `out/inputs/piano-boot.dtb`. The full set regenerates anyway from   Apple via `tooling/repro/fetch-ipsw.py`, which is the supported path for any second device. - Free space went 21 to 60 GiB with that deletion; the planned dp2 build reuses the retained copies rather than re-downloading where hashes match. - `native-main/out/inputs` is now a dangling symlink by the same mechanism; native-main is a frozen lineage and nothing must rebuild through it untouched;   its unique build outputs were never in the deleted directory (they live under out/persistent, out/k273, out/installed, untouched).  ## 2026-12-07 01:4x main merged to upstream v0.2.0-dp2 (223b22cc, reference build w49-r5u9d); the upstream boot selector replaces the switcher research branch  - `git merge lenzhang/main` landed as `dda76f3a` (731 upstream commits). All 42 conflicted paths resolved to upstream except `.gitignore` (union);   that makes `package/*` (kexts), `configs/userland.toml`, `tooling/persist|userland|k27|k273|bootimg|metal` the dp2 line. Windows-side tests green   (`test-leg-paths`, `test-flipcheck-verdict`); the two python host tests that need POSIX are the upstream `run-tests.sh` job, not Windows ones. - Everything this fork added since the last merge is kept on branch `codex/line-2026-12-07-pre-merge` (= `b899302f`), and the line-level inventory of   what upstream does NOT carry is inventoried in `out/merge-2026-12-07/miss-*.txt`. Re-apply candidates that the acceptance legs actually grade:   the audio late-stop run-counter (`late_run`/`piano-audio-guard-recover`, AudioLive.c), the Adreno tunnel/hold-line observability   (`native_adreno_hold_line`, `native_adreno_tunnel_opens`), and the touch boot-arg block (`piano-touch-panel/raw/reread`). None exist upstream by symbol search. - What dp2 fixes overlap with our open rows: touch going dead at rest (upstream keeps fast reads while the controller interrupts - same family as our axis complaint),   GPU locked at 160 MHz when one thermal path dies (their per-path tolerance), mic silent (`piano-audio-mic-quad=0`), PD charging stuck at 0.2 A, the on-screen   keyboard, and NAM `bac0381f` (Electron ES 3.0 GPU acceleration, shader cache across boots) - the last one is the most likely jump for the Safari/bilibili feel. - The objective multiboot answer is upstream, not our selector: `docs/STATUS.md` marks the firmware boot selector on `boot_a` as Works (installed), quiet build,   boots with no keyboard cover, verified 2026-12-01; `firmware/bootmenu/` is a graphical macOS/HyperOS/Ubuntu picker (docs/switch-apple-ui.md), UniXNULib maps the   choice, and c17.3 (built, tablet verification pending) adds the in-macOS OS switch and Startup Disk. Our two tablet-menu FAIL rows should be retired by flashing   their selector, not by our selector-r1 RAM gate - which the 12-07 note already proved cannot be taken unattended. - Known-issue match worth remembering: upstream counts an early-boot freeze returning the tablet to fastboot in 3 of ~50 boots (12-06), which is the family our   morning mystery (board parked overnight, back at 08:5x) belongs to. Round-6 kernel commits are not linked into the release kernel yet. - Tooling consequence to handle before the next build: upstream `maint-session.py` is their reference-device-gated installer, ours (ECID-aware, resume guard,   selector-r1 hooks) is on the pre-merge branch. Reconcile before building the dp2 ESP for THIS unit; until then the installed ul141 line stays as it is. - Next, unattended, in this order: `bash tooling/repro/check-host.sh` on mac-lan; diff the dp2 ESP layout against our installed one; build the dp2 line on the Mac;   then a planned write (authorized: the owner said flash freely, no re-asking) to the dp2 boot_a+ESP, keeping HyperOS OS3.0.309.0.WPYCNXM on the other leg,   and re-run the acceptance queue there - including the upstream selector legs for both switch directions.  ## 2026-12-07 01:2x the quiet legs run on the recovered boot: the flip row closes, the thermal feed is real, and the ledger learns to read the last run  - The board is back on the installed line on its own (bootflag 0, PianoTouch active); no writes were involved. The resident console recovered with it   (`logs/usb-console/resident/com-1207-0113.log`); a duplicate supervisor started last night was stopped after confirming the old tree owns the ports. - Touch flip row PASSES with the instrument fixed: the orientation line reaches only the serial console (on-board unified log carries 0 kernel matches   on a boot the capture recorded in full), so `touch-flip-check.ps1` now reads the resident capture first (`ul141-flipcheck.log` 01:24:33 PASS, Y 1 / X 0,   as this BOE glass is mounted). `acceptance-summary.ps1` grades that row on the last run, not on every stale FAIL in the file system. - Thermal feed row PASSES (`ul141b2-thermalfeed.log`): rounds 190->284 over 470 s, 466 LV rows since boot+120 s, none hard-limited. It needs `-Console`   pointed at the resident capture; the cold-round capture it picked by default predates the boot. - Widget row re-graded on this boot: `hosts: calendar=0 chronod=1 notify=1 seservice=1` and plate ink 2348 = placeholder - NO SUPPLY stands, and the   supply probe itself was fixed (Windows OpenSSH drops the remote quotes, so its printf printed `%s`; hosts are now counted one ssh word at a time). - The switch rows were a naming miss, not a gap: ul141acc2 ran both PC round trips green (`1206-225444..230038-to-macos`, target checks PASS);   read the ledger with `-Prefix "ul141,ul141acc,ul141acc2,ul141-gpuview"`. Open rows now: 31. - Morning queue (09:00 window or the owners standing offer of audio): `fullscreen-audio-round -Tag ul141 -NowAudio` (D died only on the hour guard),   `fullscreen-leg`, the two overlay arms with `-Audio`, the streamed-clip arm (`-Mse`), `element-fullscreen-round -FlipAB`. The press-driven arms   (real page bar, element fullscreen presses) still need the owner finger or a diagnostic RAM line; the selector re-pack is the unattended path there. - Owner check owed from the icon work: does bilibili still hide its white controls on this boot (30 s trial window), and does the 自动 label sit visible?  ## 2026-12-07 01:1x the icon family lands to the quantum, the ladder gained the SVG-at-alpha cells, and two probe pages disqualified themselves  - New leg `icon01` PASS: `ink-ladder-check.ps1 -Page tooling\native\assets\icon-ladder.html -Spec "control,...,bili full" -Cols 4 -Rows 3 -InkFloor 300`   grades the exact bilibili control mechanisms (span wrapper, CSS-sized `svg viewBox`, `path fill=currentColor` at .8) on a static page:   all twelve cells reach the panel, every .8 cell measures 204 = 0.8x255 (`logs/icon01-ink-ladder.log`). The tool now takes   `-Page/-Spec/-Cols/-Rows/-InkFloor`; defaults unchanged; `tests/test-leg-paths.ps1` green. - The `opacity:.6` leaf and `mask-image` cells that `ink-ladder02` recorded at ink 0 paint fine on the installed line now   (153, 255) - that fast-path family is closed by the set this board runs, and the ladder will say so on every future boot. - Self-detection: the first two rounds missing cells were the probe grading itself - the label CSS `.cell span{position:absolute}`   grabbed the probe wrapper spans (text inside a span also "vanished"). Asset fixed to a `.lb` label class. A desktop gop-shot   needs Safari closed first: the restored tab replays the trial clip and gop-shot refuses moving frames by design. - Plate re-shot (`logs/alpha-desk-0903.png`): placeholder art on the panel under working vibrancy - unchanged, supply row stays   (PlugInKit never launches the appex). Glass effects are out as a cause for both symptoms. - The live-page check is now the only open half of the controls row: scripted press legs cannot raise the bar on this line and the   unlogged page swaps its controls for the login wall at 30 s, so the row waits on the owner reopening bilibili on this boot.   Written up in `docs/results-2026-12-07-the-web-icon-family-fits-and-two-of-its-three-first-fails-were-the-page-grading-itself.md`.  ## 2026-12-07 00:4x the panel is measured fresh and alpha-exact, the real-page arm is disqualified, and the queue that never ran is running  - Translucency is not the defect, now twice over. `daily-checks -Ramp` graded twelve shots of the page's own alpha ramp:   alpha 0.2/0.4/0.6/0.8 come back at panel 0.20/0.40/0.60/0.80, worst error 0.00, exponent 1.00   (`logs/ul141queue2-A.log` 00:07:50). Independently, bilibili's own `rgba(255,255,255,0.8)` label measured 207 on the   panel where arithmetic says 206 (`out/shots/lum.py` over `out/shots/alpha-desk-1206-2332.png`). Freshness was read the   same way: a 1 Hz clock page showed the wall-clock epoch that `date +%s` reported at the capture   (`out/shots/clock-warm.png`), and an idle desktop gives one distinct hash across ten shots   (`logs/stall/idle-desk2-1206-233858`) - so identical shots mean a still page, and only that. - Calendar plate: `seserviced` is registered and running, chronod was restarted, and `CalendarWidgetExtension` is still   0 while the plate's ink sits exactly at the placeholder's 2367 (`logs/w-cal-fix1-widget-host.log`). The chain stops at   PlugInKit never launching the appex, which is earlier than the App Intent 30 s timeout blamed on 12-06. The acceptance   row was rewritten to grade the extension and the ink rather than a `WidgetRenderer` that stock macOS does not run   either, and reads `missing` until `widget-host-check.ps1 -Tag ul141-widget` runs. - `control-on-panel-check.ps1` could not grade anything until now: millisecond click epochs against second shot epochs   (44d69cd3) and, before that, an scp source split into two arguments (e2dd7c80). With both fixed the arm still cannot   be used against bilibili: the unlogged trial ends at 30 s, `BTN 10` at the layout pass becomes `BTN 0` at every graded   eval, and the shots show the 登录 plate. Its FAIL rows are not evidence, and `-FlipAB` in `daily-checks` is built on   that arm (daily-checks.ps1:545-552), so the flipped/copied pair inherits the disqualification. Details in   `docs/results-2026-12-07-the-panel-is-fresh-at-one-hertz-...md`. - `logs/ul141queue.log` looked like a queue that listed legs and gave up: `& $script @args_` binds an array splat   positionally, so `-Tag ul141` landed in the callee's first parameter (`SshPort=ul141`) and legs A-J died in a second.   `logs/ul141queue2.ps1` hands each leg to `pwsh -File`; started 00:03, A exit=0 (shutdown tail FAIL, class A policy   PASS, ramp PASS, flip flipped FAIL / copied UNKNOWN), C running when this was written, J ends the queue. - Write preconditions re-checked against the worktree rather than memory: `boot-a-combined-ul18-sealed.img` 624535ff...,   `ul128-switcher.img` d68df6a7..., rollback `boot-piano-macos-persistent-v6-sealed.img` df6d5a18... and   `retained/backups/persistent-boot-20261128-092655-v3k3hmv5/boot_a.img` 7c444a2d... - all four hash-match   `docs/write-plan-2026-12-05-ul128-switcher-and-selector-boot-a.md`. `tooling/native/selector-r1-probe.ps1` is finished   (2e3d78ab): it names whether the RAM boot parked in a piano-uefi fastboot, stayed in ABL or left nothing, and reboots   onto the installed `boot_a` on every failure path. built, to be run. - Next, in this order, once leg J frees the board: selector R1 over COM5 with no writes; if it passes, the `boot_a`   write through `maint-session.py ... --selector-r1 BOOT_SHA ESP_SHA` per write-plan section 2.3 with the ESP hash taken   from `maint-session ... map backup --dry-run` off the medium; then `device-switch-round.ps1` both directions twice and   a fresh `ul129acc` cold set. One hand-waiting item is on the glass: a Safari privacy sheet (设备并收集数据, 不允许/允许) is up over the page and a   scripted press cannot dismiss it. The injection argument is `ln=1` (package/PianoTouch/TouchInject.h), not anything   named piano-touch-inject, and `configs/daily-boot-args.json` forbids it in a daily profile on purpose - with a scripted   frame driving the pointer no touch leg measures the glass, `daily-checks.ps1:160` voids its own axis verdict and   `acceptance-summary.ps1:271` fails the record - so the installed line drops it. Scripted-press legs (the real-page bar   arm, the element-fullscreen press, the touch flip) therefore need the owner's finger or a diagnostic RAM line, and their   `missing` rows say that rather than pointing at a defect.  ## 2026-12-06 23:2x three cold boots and two PC-side switch rounds pass on ul141; the tablet-decided switch fails for a reason that is already documented  - ul141-gpuview acceptance so far: `cold1/2/3` PASS (marker MD5 read back, boot time advanced), and both PC-side round trips PASS in all   four legs (`logs/switch-rounds/1206-2254*`..`1206-2305*`, HyperOS still `OS3.0.309.0.WPYCNXM`, `slot a: successful=yes retry=6`). - `device-switch-ul141acc2dv1-android` FAILed at 23:14 (`HyperOS did not come up, the flag did not reach the selector`): the flag was   written and read back as `0xa1: default macOS, next boot once: Android`, and the board came back into macOS eight minutes later. This is   the condition recorded in `docs/results-2026-12-05-the-installed-boot_a-carries-no-selector-so-the-one-shot-flag-has-no-reader-and-the-switch-goes-through-the-pc-side-boot_a-swap.md`:   the installed `boot_a` (`df6d5a18...`) is the v6 persistent loader with BootShim + FD only, so the one-shot SDAM flag has no reader on the   device side. Making the tablet decide for itself means packing the selector into `boot_a`'s kernel field (`tooling/switch/pack-selector.py`)   plus the FD patch its menu actions need, and flashing that - a persistent write on the previously attempted `--selector-r1` gate, not a   leg that can be re-run. - Three bugs in the acceptance record itself, all fixed and host-tested: PowerShell names are case-insensitive, so the tablet-menu loop's   `$d` wiped the repo root in `$D` and the skin-feed row claimed there were no console captures while four were on disk (it reads PASS now);   a pass with any ssh refusal crashed on `$chHits.Count + ' ssh refusals'` (int + string converts the string); and `ReadAllText` threw on a   log the runner still holds open, which is why the record died mid-write at 23:1x. - A queue is wired to the acceptance runner and starts the moment the board is free: `daily-checks -Tag ul141daily2 -Fullscreen -FlipAB -Ramp`,   the real-page white-control verdict with the `@file` harness, the widget supply experiment (`seserviced` + chronod restart), the churn audio   arm, the GPU thermal feed, the carrier ledger, the touch flip, element fullscreen with both flip arms, the backdrop arm, and one more cold   boot so the restart-budget row quotes `kern.bootargs`.  ## 2026-12-06 22:5x two translucent complaints, two different problems: the widget plate is missing supply, and the cold round stops waiting for a bite that cannot come  - Panel shot taken without a hand on the tablet (`/usr/local/bin/gop-shot` over ssh, `out/shots/glass-desk1.png`, 3200x2136). The calendar plate is not a lost repaint: it carries ChronoCore's own placeholder art (dashed grid, circle with a minus), which is what the desktop   shows when a timeline never arrived. - Corrected a wrong conclusion of ours with a stock Mac: macOS 27.2.1 / 26B131 on `mac-lan` has the same `CoreServices` widget inventory   (`WidgetKit Simulator.app`, `WidgetRenderer_Activities.app`), no `CoreServices/Widgets`, and the same nine `chrono|fuse|widget`   PrivateFrameworks including `FuseBoardServices` and no `FuseBoard`. Apple ships no Default-domain `WidgetRenderer` on macOS either, so   "our system volume lacks the content host" was wrong: on macOS the widget's own `.appex` process is the host, and the tablet runs   eighteen of them but never `CalendarWidgetExtension`. - Where the chain stops: chronod waits 30 s on `LNFetchOptionsDefaultValueConnectionOperation` (`INCWidgetIntentProvider ... Failed to load   default values`, `LNConnectionErrorDomain Code=1014`) and then parks the widget with `Lazy refresh timer fired - no pending work`. On the   Mac that connection is answered by `/usr/libexec/seserviced`; on the tablet the binary, the LaunchAgent and the `gui/501` job are all   there with `active count = 0, state = not running`, and `launchctl kickstart gui/501/com.apple.seserviced` brings it up and keeps it up.   `tooling/native/widget-host-check.ps1` now reports that supply state and takes `-Fix` to start the job, restart chronod and ask again.   Written up in `docs/results-2026-12-06-the-widget-content-host-is-the-extension-itself-and-the-calendar-is-stuck-on-app-intents-defaults.md`.   Built, to be run: whether a live `seserviced` actually gets content onto the plate. - The bilibili controls are not that problem (WebKit content, no App Intents in the path). The blocker for grading them was the harness   losing its probe script through ssh + a nested `sh -c`: `-E` now also takes `@path`, new binary `21374b07e05265fa20889928a9689c4b8d2171751e37e9a017ea77f07d272215`   recorded in `artifacts/ARTIFACTS.md`, pushed as `e2cd995f`. The real-page verdict is the first leg to run when the board is free. - `ul141acc-cold2` in `door` mode spent its whole 1500 s waiting for a boot-guard bite that cannot come on a boot that reached healthy   (`sysctl machdep.piano_boot_guard` answers `healthy ... holders guard; 118 pings, longest gap 10.0 s`). The leg now reads that line and   closes in about 2 s with it as the reason (`607892cf`, verified on the tablet at 22:43). The suite is resumed with `detached` for cold2   and cold3 (`logs/ul141acc-resume.log`): cold2 PASS 22:47 (marker `d13746c5...`, boot 1796568385 after 1796568209), cold3 running, then   the two switch rounds, the device-side menu rounds and the dirty hard reset.  ## 2026-12-06 22:1x the GPU sandbox was the door: one boot argument and the hidden seed copy, and Safari paints all 15 primitives  - Installed set is now `ul141-gpuview.img` (`26069e64...`), `ul140-failover600.img` plus `sheng-gpu-addon=1` and nothing else: the k27   kernel shows `/private/var/ngpu/addons` as a read-only bindfs union view over `/System/Library/Extensions`, the one plugin directory   GPUProcess.sb may map, and `/Library/GPUBundles` (searched first by IOGPU) is hidden on the store, so sandboxed helpers load the very   same plugin bytes (`630786a49a455274...`). - Proof on this boot and after a normal restart (202 s down): `ink-ladder-check.ps1` = `all 15 primitives reach the panel`, was   `4 of 15`; `tooling/native/gpu-view-check.ps1` = five legs green; bilibili's white header icons show with no pointer on them. - Found on the way: `check_store_size` refuses the installed store (117735999) because `common.DATA_LAST` predates this tablet's ESP   being appended at LBA 124289792 (linux_data then ends at 124289791). `build-k273-esp.py --carried-store` keeps the recorded window   (24b63d0d, test added); `c0310e23` reads the flip counters from the resident console capture. - Still open, unchanged by this fix: desktop widgets have no content host at all (`FuseBoard.framework` and `WidgetRenderer` are not on   this system volume, `chronod` logs `[com.apple.chrono:placeholder]`), the owed rows listed below (touch ud/lr, the shutdown stall, the   fullscreen audio arm, flip A/B, `acceptance-summary -Prefix ul141`), and the harness `-E` leg that has to take its JS from a file. - Written up: `docs/results-2026-12-06-the-gpu-sandbox-was-the-one-door-between-safari-and-the-adreno.md`.  ## 2026-12-06 21:0x native apps reach the glass, the whole native chain paints every group, and the four web primitives are now WebKit's own problem  - The wall that closed off layer-tree work is retired: a binary exec'd over ssh never draws, but `launchctl asuser 501 open <bundle>.app` does. Instruments added: `tooling/native/ink-host{.ps1,/main.m,/build-on-mac.sh}` (16 graded cells: eight CoreGraphics primitives into the window's own surface, eight CoreAnimation groups), `tooling/native/cg-alpha-headless.m`, `tooling/native/cg-surface-alpha.m`. - On `ul140-failover600.img`, minutes apart on one boot: `ink-host-check.ps1` says `verdict: all 16 primitives reach the panel` (153 for a .6 group, 163 for nested .8x.8, masks and blend isolation exact) while `ink-ladder-check.ps1` still says `4 of 15 ... 2 opacity .6, 3 parent .6, 10 mask-image, 15 blend screen`. Also ruled out this turn: the flip-vs-copy display choice (`machdep.native_gop_flip_lossless=0`, verdict unchanged, value restored), CoreGraphics' rasteriser on this board (byte-identical to the build Mac, both in malloc and in IOSurface memory). - Written up: `docs/results-2026-12-06-a-native-app-reaches-the-glass-and-every-coreanimation-group-arrives.md` and `docs/results-2026-12-06-the-cpu-paints-every-group-on-this-board-into-malloc-and-into-a-surface.md`. Pushed as `365a34b7` and `75c76e33`. - Open defect, unfixed and unproven as the cause: the sandbox denies `com.apple.WebKit.GPU` the `file-map-executable` of `/Library/GPUBundles/NativeAdrenoMetal.bundle/Contents/MacOS/...`, so Safari's GPU process never loads our Metal driver while any uid-501 process does (`piano-metal-devices` answers Adreno 830 + acceleratorPort). IOGPU's second search path is `/System/Library/Extensions` and `/System` is a read-only snapshot; the GPU xpc carries no `.sb`, so the profile is compiled in. Fixing it means a system-volume change, not a file copy. - Desktop widgets are a content-host gap, not a paint gap: `widget-host-check.ps1` reports `NO CONTENT HOST`, chronod is alive with `widgets 3` and finds the Calendar extension, but nothing ever launches WidgetRenderer; `FuseBoard` is absent from the image (only `FuseBoardServices`) and chronod repeats `AppleKeyStore ... 256`. - Rows still owed on this set: touch ud/lr re-measure (stale boot), the `>60 s` shutdown stall, the fullscreen-churn audio arm that fed 0 periods, the flip A/B counters that print `UNKNOWN flips=? cursor-copies=?`, `acceptance-summary.ps1 -Prefix ul140`, and `control-on-panel-check.ps1` on a real page.  ## 2026-12-06 20:0x installed set ul140 passes the whole round list: cold1/2/3, sw1/sw2 both directions, dirty hard reset back in 61 s, restarts 99 and 146 s    - `logs/ul140acc-rounds.log` ends `rounds done, failures=0`: three cold boots each wrote a marker on Data before the restart and read the same MD5 back with the boot number advanced, and both switch legs went macOS -> HyperOS -> macOS through `boot_a` (sw1 marker a70ed0ee..., sw2 marker 42bd4f09...), ending with `slot a: successful=yes unbootable=no retry=6`.  - `logs/ul140acchard1-hard.log`: writer at 2000 lines, console `reset` (no sync, no unmount), board gone in 5 s, same macOS back in 61 s, writer file 2117 lines, every ul140 marker readable. Silicon-level case still needs a boot with `piano-boot-guard-ping=0`, which no published image has.  - Restart on the same set: 146 s and 99 s, `pass=2 fail=0`, no failover used (`logs/ul140nr2-normal-restart.log`).  - Running now: `daily-checks -Tag ul140daily1 -Fullscreen -FlipAB -Ramp`. Then `gpu-device-probe`, `widget-host-check`, the touch legs (injected, so unattended), the audio graph in the daytime window, and `acceptance-summary -Prefix ul140`.  - Details: `docs/results-2026-12-06-the-installed-set-ul140-passes-three-cold-boots-two-switch-rounds-a-dirty-hard-reset-and-two-restarts.md`.    ## 2026-12-06 19:3x installed set is ul140-failover600 (279a3619...): a normal restart self-heals in 99-146 s, and the round that said FAIL-4 had never waited for the board to go down        - Control experiment settled the restart question: with `piano-restart-failover=600` the board still came back at 146 s and 99 s (`logs/ul140nr2-normal-restart.log`, `tally: pass=2 ... fail=0 of 2`), so 100-150 s is this board's own restart time and the two FAIL-4 readings were the fixed 100 s floor, not 0079 saving the board. 0089's swapfile wait was patching the wrong hole.    - Harness fix, hardware-verified: `normal-restart-round.ps1` now grades the edges (`Wait-Down` then `Wait-Back`, span measured from the command, PASS still needs `kern.boottime` to move), because `Wait-Back` returns `macos` the instant ssh answers and the old boot is alive right after `shutdown -r now`. That single-sample bug produced one bogus `PASS self-healed in 0s` and one bogus `FAIL-2`. A board still answering 150 s after the command is now its own grade, FAIL-6. Tests: `test-restart-edges.ps1`.    - The tablet was unbootable for a while through no fault of its own: ABL's retry budget hit 0 (`unbootable no / retry 0 / successful no`), every write round died at maint-session's door, and `slot-rearm.ps1` only reached for `--set-active=a` when unbootable read yes. It refills at retry 0 or 1 now, verified: 0 to 7, unbootable cleared, macOS back by itself. Test: `test-slot-rearm-door.ps1`.    - Owed on this set (they PASS on ul138, `logs/ul138acc-rounds.log` ends `rounds done, failures=0`, and the hard reset reads `DONE-HARDRESET` / back in 61 s): three cold boots, two Android-macOS-Android switch rounds, one hard reset. Then `gpu-device-probe`, `widget-host-check` (its scp pull only just got fixed), `daily-checks -Fullscreen -FlipAB -Ramp`, the two touch legs, `acceptance-summary`, and `control-on-panel-check` on the real bilibili page for the group-alpha symptom.        ## 2026-12-06 19:1x asking the same question at CoreGraphics is blocked by two named things, not by the panel        - The PDF probe is built (tooling/native/assets/make-ink-group-pdf.py writes ink-group.pdf: plain rect, fill alpha .6, a form xobject with a /S /Transparency group at ca .6, and the same form without the group at ca .6, on a black plate with two corner marks). Preview renders PDF through CoreGraphics and its window does reach the panel, so this is the right instrument for "is the group buffer lost under CG on this bridge, or only in WebKit's tiles".    - Blocker one: a tool built on mac-lan and launched over ssh never puts a window on the panel, even though it runs to completion, reports the Adreno device, and survives every variation tried (launchctl asuser 501, sudo -u piano, bare binary, .app bundle with Info.plist, an NSApp run loop instead of a main-thread sleep, setActivationPolicy:Regular). open -a Preview on the same ssh session does show, so it is app registration, not the panel. ink-group-probe.m carries this in its header.    - Blocker two: Preview restores its own zoom and scroll, so the far corner mark leaves the frame and the probe box cannot be sized. Pin the view first next time.    - ink-ladder.py now finds corner marks as squarish blobs sitting on black (a global bbox is fooled by the sunset wallpaper) and takes --spec/--cols/--rows so any two-mark probe reuses it. The web ladder verdict is unchanged by the stricter detector: 2 opacity .6, 3 parent .6, 10 mask-image, 15 blend isolation are still nothing on the panel.    ## 2026-12-06 18:3x 隐形白按钮有了判决：不是玻璃，是需要中间缓冲的那批画法整块丢失（opacity<1 / mask-image / blend isolation 到面板上就是零）        - 新仪器 `tooling/native/ink-ladder-check.ps1`：一页 15 格，每格一种画法，两枚角标（红=视口左上、蓝=右下）让 `ink-ladder.py` 自己在面板图上定位网格，不信页面给的坐标。首跑 `ladder02`：`opacity:.6` 的叶子格 max=0 ink=0、父层 `.6` 格 0、`mask-image` 格 0、blend isolation 格 0；而 `translateZ(0)`+`.6` 与 `will-change`+`.6` 都是 153（=255x.6，正确），`rgba(255,255,255,.6)` 也是 153，`backdrop-filter` 255，svg/text/gradient 全部 255。    - 结论的骨架：丢的是"要先做一层组缓冲再合成"的那些画法，而且是整块丢（0），不是 alpha 被乘两次；像素自己带 alpha 的和走合成器自带 opacity 的都完好。这正好是 B 站那条现象的形状：图标常驻 opacity<1 所以看不见，`:hover` 把它们提到 1 所以鼠标一到就出现。    - 还没做：真正的 B 站页面自己的 bar 要用 `control-on-panel-check.ps1` 量（`-FlipAB` 那条腿今天才第一次能跑）；日历那块的板级证据继续加：没有 WidgetRenderer、没有 `WidgetArchives`、没有 `~/Library/Caches/com.apple.chronod`，60 分钟日志里没有任何一次 renderer 拉起尝试，chronod 自己报 `unable to load FuseBoard` 与连不上 AppleKeyStore；`WidgetRenderer.framework/WidgetRenderer` 是断链（`Versions/A` 只有 Resources/_CodeSignature），`launchctl asuser 501` 那个路径回 `posix_spawn(): 2`。    - 又抓到一根同族的坏仪器：`widget-host-check.ps1` 的 scp 写成 `-o UserKnownHostsFile=($env:TEMP + ...)`，PowerShell 在参数模式下把它拆成 `-o`、`UserKnownHostsFile=`、`D:\Temp\piano-known-hosts` 三个参数，所以拉图必然失败、只能报 no panel shot。已改成预先算好的 `-oUserKnownHostsFile=$KH`，`tests/test-leg-paths.ps1` 现在把这种参数形状一起扫。    - 详见 `docs/results-2026-12-06-group-alpha-is-what-disappears-element-opacity-masks-and-blend-isolation-reach-the-panel-as-nothing.md`。            ## 2026-12-07 evening upstream sweep (see the dated results file for detail)  - pull/14 ArmCpu SPI-IPI serialization adopted (`0879316c`): the patch pre-image matches our 0001-0007 chain exactly   (28b1f548 -> f1f49b20), and the extended `test-armcpu-idle.py` passes on the desk Mac. Queued for the device: the relink   kernel carries no armcpu series, so `machdep.armcpu_timer_stats` does not exist on the tablet and a storm cannot be read there. - pull/10/11/12 are already covered by our tree; only their grant-list host test is new and it must be rewritten for our 0090. - Translator 10,194 behind, adapter 243 behind: the Metal rebase is the biggest unclaimed upstream value, and it is the lane the   composition/alpha and first-draw stutter live in. - Board telemetry correction: `lvl=2 mhz=222 ... cap_mhz=1050 why=demand want=2 skin_ok=1` - demand ladder, not skin band.   ## 2026-12-08 02:40 ul165-rtcline is on the tablet; the clip fix; the upstream merge (results file: docs/results-2026-12-08-boot-line-clip-rtc-cell-and-the-upstream-merge.md)  - On the tablet: `ul165-rtcline.img` (`5728a4b2436fa074`), written 02:16 in one unattended round (no key press).   Data marker read back identical, slot a successful, `live args: MATCH`. `out/persistent/installed.json` is still   stale (it names `ul141-gpuview.img`); the installed set is what `esp-write-round.ps1` logged, not that file. - Clock: `piano-rtc=1` reaches the kernel now (the clip fix), but the calendar still starts 12.52 days early because   the PMIC SDAM offset cell is stale and PianoPower - the only thing that rewrites it - is not installed on this unit.   The remaining unknown is the RTC `count`; see the results file for the three ways to get it. - Fixed and pushed (`4e5d048a`): the arguments read through `kern.bootargs` now take the head of the ADT tail, so a   longer entry line no longer pushes `piano-usb-shell` out of k27 0066's 1023-byte clip. The y12u replay test that   used to assert the refusal now asserts visibility. - Merged upstream `db68336a` (`bc1bb7e2`, branch `codex/merge-upstream-1208` until the host jobs pass): slot-role   display series + the dual-HEVC revert. `check-args-defaults.py`, `test-boot-args-length.py`,   `test_gop_cursor_path.py`, `test_gop_initial_start.py`, `test-daily-args-gate.py`, `test-boot-quiet.py` pass on the   mac; `scripts/ci/self-tests.py` is running (`logs/selftests-1208.log`). The merged tree is not on the tablet yet -   the next ESP has to be built from it before any display claim is made.

## 2026-12-08 12:1x the device-side switch round trip is real, and the return leg had been reading the other OS
- Full write-up: `docs/results-2026-12-08-the-device-side-switch-carried-the-macos-file-and-the-return-leg-had-been-reading-the-other-os.md`.
  One Android->macOS->Android trip decided by the selector (no fastboot, no key press) on the installed `ul176-cursorquiet.img`:
  flag 0x00 -> 0xe1 -> HyperOS (`OS3.0.309.0.WPYCNXM`, slot `_a`, `boot_completed=1`) -> plain reboot -> macOS at 12:10:04,
  `piano_bootflag` back to 0, and the macOS Desktop marker byte-identical (`283dfab8...`).
- The dv rows could never go green: the macos-direction leg was invoked with `-ReadMarker`, which reads HyperOS's
  `/data/local/tmp` rather than the macOS Desktop file the android leg wrote, so the acceptance pair did not exist. Both suites
  now use `-MacReadMarker` and the return leg writes `<prefix>-dv2-macos`; `device-switch-round.ps1` records each marker's
  digest in `logs/markers/<name>.md5` and checks later reads against it when `-ExpectMd5` was not passed.
- Still owed on this set: the ul177 quiet-term counters (kc build still running on the Mac at 12:15), then the full acceptance
  set (sw/dv legs, three cold boots, hard reset, daily, fullscreen, carriers), and the group-alpha plus content-host work.

## 2026-12-08 12:5x ul177 answers the cursor question, and the next refusal is named
- Full write-up: docs/results-2026-12-08-the-pointer-glyph-never-reaches-the-dpus-cursor-stage-and-the-refusal-would-not-name-its-term.md.
  ul177-quietmiss (63e7fb9f, booted 12:21:47, live args: MATCH): all 434 cursor refusals are quiet-glyph-off-stage, the driver reads
  cursor_plane=on plane_swaps=0 refusals=route=420, and MaxNumLayers=2 is published - the glyph never reaches the DPU's cursor stage,
  which is the lag and the drag-flicker in one line.
- ba70f9cf names the six route terms and the three layout terms and keeps the rejected base's fourcc/planes/tiling; host tests green
  (PianoDpu B1b host tests: all passed, gop_direct_scanout_host exit=0). ul178 has been building on the Mac since 12:5x.
- Wi-Fi joins unattended on both boots: 192.168.31.98, HTTPS 200 in 0.135 s, tx_stats submitted=1241 completed=1241 acked=1218.
- The synthetic fullscreen-audio-round PASSes on this set, so the owner's audio drop is the Safari fullscreen gesture path, which
  needs the touch-inject diagnostic set or a real HID click to reproduce unattended.

## 2026-12-08 17:4x ul182 is green on every switch leg, and the Safari abort has a home
- ul182-cursor-flip (6be20d2d, booted 16:52): both PC switch round trips (sw1, sw2) and the tablet's own menu round trip (dv1)
  exit=0 in `logs/ul182acc-suite.log`; only the three cold legs failed, on the `who` column layout and the capture that held the
  root pipe - both fixed in 752d1e91 and be4dc634, re-queued as the cold chain (`logs/ul182-cold.log`).
- The Safari SIGABRT is Apple's vendor/family gate, not WebKit: `GLDDeviceRec::initWithDisplayMask` asserts "Unknown GPU!!"
  (line 405) unless `supportsFamily:` says YES to Apple7 or Apple5, and the bundle on the medium stops before frontend 0015,
  the patch that answers for that caller. Written up with the disassembly, the CDHash trail and what a rebuild needs in
  docs/results-2026-12-08-the-metal-bundle-on-the-medium-stops-at-frontend-0014-so-every-cgl-client-hits-apples-unknown-gpu-assert.md.

## 2026-12-08 19:0x what a cold boot on this set really costs, and the table is being filled again
- Root cause of the empty 18:06-18:22 pass: every leg was handed the link-local address of the boot that started at 16:52, and a
  connect to a dead link-local costs the 21 s default here. `tooling/native/board-follow.ps1` (472b1d82) resolves hint, then
  `logs\.board-address`, then the root pipe, and `board-address.ps1` now caches what it found; set-carriers, daily-checks,
  fullscreen-leg, pulse/overlay-controls-check, element-fullscreen-round, ink-ladder-check, safari-launch-probe and tu-debug-ab
  all take their address through it. Proved on the unit: handed 169.254.217.102, set-carriers graded four carriers on
  169.254.164.157 (`logs/ul182acc-car2-carriers.log`) after printing `board: now at ...`.
- The same mis-aim explains the 17:59:50 skip of the hard leg. With the follow in place the PMIC hard reset during a live write
  ran at 18:53:55 and exited 0 (`hard exit=0`, `logs/ul182acc-suite.log`).
- thermal-feed-round searched only `logs\usb-console`, so it read a four-hour-old round capture and called the temperature feed
  missing on a boot whose feed was moving (944c918a): the same boot now grades `verdict: PASS`.
- Three cold boots need three doors that this build can actually carry. The console reset and `reset fastboot` are out (k27 0081
  claims the SDAM reason as normal before its own byte lands), and the guard's own door is closed on a healthy boot because the
  guard pets its own watchdog. `shell` mode typed `/sbin/shutdown` into COM5, which is the ABL console: while macOS runs, nothing
  there takes a command, and ul182acc-cold2 read NOT-STARTED. The kernel's user pipe is the third real door - piano-console.ps1
  -Port COM6 answered an echo in 3 s - so the suite now hands its cold rounds `-Port COM6` (088b4216).
- Both launchd paths sometimes end in `reboot(2)` with opts 0. That state is not the end of the boot: this set carries
  piano-restart-failover ("the tablet resets on its own if it is still here at 902 s"), and ul182's parks ended by themselves
  about 140 s and 150 s after the ask, each coming back healthy with its marker. cold-boot-round used to exit 3 after 90 s of
  silence and ask the owner for a power cycle; it now waits up to -ParkWait for the board to finish it (b6625894, host tests
  test-cold-park-confirm / test-acceptance-verdict / test-restart-evidence green). cold1 with the detached door took the clean
  path and PASSed at 18:41:34; cold3 with an ssh-issued shutdown parked and was recorded as PARK by the tool that was running
  then, so it is re-queued behind this pass rather than counted twice.
- Carriers on the boot that is installed now (18:25, `logs/ul182acc-car2-carriers.log`): `audio-guard-verdict` PRESENT,
  `audio-charger-hold` and `late-stop-run` NOT CARRIED (the reads are behaviour-gated: no charger blip and no back-to-back late
  stops this boot), and `damage-copies-off` NOT ARMED - the installed boot line has no `native-gop-display-damage=0`, so the arm
  that the white-control report points at is not in what is running. `-FlipAB` decides which path loses the control before any
  new leaf is built for it.
- Queued behind this pass (`logs/ul182-run4.log`): cold2 through the user pipe, the ink ladder with its corner marks inset away
  from the Dock (efa912a8), and the Turnip fbflush A/B against the desktop widgets (b235292e lets that leg see the board come
  back after the restart it asks for).
- Safari is still the one item that needs a rebuild: the v0.2.1 release asset of `NativeAdrenoMetal` carries patch 0015's
  anisotropy clamp but not its GLD caller half - `AppleMetalOpenGLRenderer.bundle` and `gldRendererImage` are absent from the
  downloaded asset, so swapping the upstream bundle cannot pass Apple's `supportsFamily:` gate. The frontend trees on the build
  host hash `1c25c426...`, the pin wants `8a4ba451...`; that gap, not the patches, is the work.

## 2026-12-08 19:4x the six blind legs had one cause, and it is the same gate as Safari's
- Full write-up: `docs/results-2026-12-08-our-own-page-host-is-a-cgl-client-too-so-the-safari-gate-blinded-six-legs.md`. Three things
  it settles: `piano-fs-loop` is itself a CGL client (WKWebView asks CGL for the screen as soon as a web process pool starts), so the
  fullscreen cadence, the pulse burst, the alpha ramp, the control boxes, the backdrop A/B and MSE all sit downstream of the Metal
  pin; the frozen bursts were real (`12` shots, `1` digest), so `UNKNOWN` was never a verdict about alpha; and the report that named
  it had been on the unit since 19:21 while four more legs ran.
- Instruments, host-tested and run against the ul182 shots: `pulse-controls.py` now folds `frames: N read, M distinct` into every
  burst, and `tooling/native/harness-crash.ps1` names a page host that aborted (called by `fullscreen-leg.ps1` on INCONCLUSIVE and
  `pulse-controls-check.ps1` on any burst that did not PASS). Its three branches were exercised against a fabricated report; the
  tablet branch runs with ul185.
- `ul185-nogl.img` (`c74b0c8b62b469d0...`) is `ul182-cursor-flip` plus `piano-gpu-gl=0`, which unpublishes the GL renderer so the
  assert path is gone for every CGL client at once. Credential: the accelerator's own start line `CGL publication off
  (piano-gpu-gl=0)`; cost is legacy GL only. Queued as `logs/ul185-run.log` behind ul183, grading that line, the carriers, three
  Safari launches and then the page legs that have been dark all day.
- Also open from ul182's table (`logs/ul182acc-acceptance.md`, `run4 done` at 19:33:44): the ink ladder read
  `verdict: unreadable - marker found red=(1934, 2049, ...) blue=None` for the same cause and not a layout fault, because its page
  is Safari's (`ink-ladder-check.ps1:35` runs `open -a Safari`): no browser, no page, no blue corner. The inset markers of
  efa912a8 are therefore still untested, and the leg now names the dead browser on the next unreadable round. The flip A/B row
  read `UNKNOWN flips=? cursor-copies=?` on that same boot.

## 2026-12-08 20:0x the CGL arm is on the tablet, and the ESP path that was supposed to write it was broken
- Full write-up: `docs/results-2026-12-08-the-esp-round-died-demanding-gpt-json-on-a-unit-that-runs-the-stock-tables.md`. The first
  ul185 round spent seven minutes inside the maintenance image and then died in `maint-session.py:3085` with a `TypeError`, because
  `check_step` demanded `gpt.json`'s tables on a unit the map step had already graded as running the stock pair. Fixed and pushed
  (`77c2672f`): the step accepts either known pair, names which, and refuses rather than passes when it has neither;
  `test-persist.py` and `test-pad2-session.py` pass on the build Mac.
- The board came back with no hand on it, which is worth recording as a recipe: the maintenance image runs telnetd on the address in
  `out/persistent/maint/prepared.json` (this unit: `10.80.216.86`), `tooling/native/maint-shell.py` gets a root shell there, and
  `sync; piano-maint fastboot` returns the unit to fastboot (19:50:28) for a `-ViaFastboot` write. ul185-nogl was on the panel by
  19:53:34, exit 0, `slot-retry-count:a: 5`.
- `piano-gpu-gl=0` reached the driver: `ioreg -c AGXAccelerator -l` shows `MetalPluginName = NativeAdrenoMetal` and no
  `IOGLBundleName`/`IOGLESBundleName`, so no CGL client can reach the Unknown GPU assert. The 1034-byte ADT tail is not clipped
  (`piano-boot-args: ... 1034 bytes appended, boot-args 1779 bytes`); what was wrong was the round's own credential grep, aimed at a
  resident capture that had not been attached during early boot.
- Three instruments were reporting a tablet they had not measured, all from the same cause: PowerShell drops double quotes when it
  builds the ssh command line, so remote commands arrive as bare words. `safari-launch-probe.ps1` never wrote its page, every open
  failed, and it still printed `VERDICT: PASS` (logs/ul182acc-saf1, ul185b-saf); its registry read produced
  `sh: IOGLESBundleName: command not found`; `HarnessCrashLine` produced `sh: -c: line 0: syntax error`. Fixed in `987a102b`: the page
  is a staged asset that is verified before the first launch, a launch that never produced a Safari process exits 5, and the crash
  reader carries no quoting of its own. Verified against a real report on the unit:
  `piano-fs-loop-2026-12-08-192422.ips | EXC_CRASH SIGABRT 6 SIGNAL | ... <- MTLReleaseAssertionFailure <- GLDDeviceRec::initWithDisplayMask(unsigned int) <- gldCreateDevice`.
- The Metal gap may be smaller than the 19:0x note claimed. On the build Mac, `piano-frontend-patch.py` over
  `~/Codex/UniXNU-turnip/drivers/AdrenoMetal/NativeBridgeMetalFrontend.mm` followed by the whole
  `tooling/metal/turnip-a830/frontend/*.patch` series (including `0015-frontend-gld-apple7` and `0020-frontend-gld-command-queue`)
  applies with no rejects and yields a 6742-line `frontend.mm` carrying `FamilyCallerGLD` three times, `gldRendererImage` twice and the
  `family Apple7 answered` line. The installed bundle's source is the 6406-line `out/turnip-a830/plugin/frontend.mm` with none of them.
  So the caller half is a build, not a fetch; `8a4ba451` is what the digest gate wants, not what the code needs. Next: build the bundle
  with `PIANO_METAL_BRIDGE_SHA256=83c29eaf...` and run `test-family-host.sh`'s `as-gld` case.
- Chain on the tablet now: run8 (`logs/ul185b-run.log`, ul185 daily legs) -> run9 (`logs/ul185c-run.log`: the repaired Safari probe, then
  the ladder and the fullscreen leg, which can now name a dead host) -> run10 (`logs/ul183-run9.log`: ul183-contract120 through
  fastboot, the `refresh contract` credential, carriers, the cold triple and its table). ul182's table (`logs/ul182acc-acceptance.md`,
  19:33:44) is still the reference for what ul185 has to beat.

## 2026-12-08 20:1x the CGL abort is gone on ul185, and the page host now stalls somewhere else
- No crash report exists for the ul185 boot (`/Users/piano/Library/Logs/DiagnosticReports`, newest 19:33, this boot started 19:51:42),
  and `piano-fs-loop` ran 19:58:37 to 20:07 without dying. That is the first time this harness has outlived its own launch on a
  WKWebView page: `piano-gpu-gl=0` does remove the Unknown GPU path for it, exactly as `docs/results-2026-12-08-our-own-page-host-is-a-cgl-client-too-so-the-safari-gate-blinded-six-legs.md`
  predicted.
- What replaces the abort is the harness's own first line: `fs: display link refused (-6661), the beat reports only the GPU and the
  clip`, then `fs: beat 1 ... gpu=? pos=-1.00` and nothing more for ten minutes. -6661 is the CVDisplayLink slot already being taken, so
  the cadence question and this stall are probably the same owner. It also explains the round's
  `presented cadence: none reported by the probe` and `ft-ul185b-daily.json could not be pulled`, and it is the same lane as the refresh
  contract that ul183 exists to answer.
- A harness that outlives its launch also outlives the ssh that launched it: the leg's launch call hung from 19:58:36 until the
  harness was killed at 20:07, holding the whole daily round with it. Worth its own instrument fix (launch with a detach that cannot
  hold the channel, and a leg-level watchdog on the launch call).

## 2026-12-08 21:0x two WindowServer deaths name the bridge's copied-buffer scan, and the page legs get a door  - Full write-up: `docs/results-2026-12-08-two-window-server-deaths-inside-the-bridges-copied-buffer-scan-name-why-tonights-page-legs-measured-nothing.md`. Three things it settles: the fullscreen churn kills WindowServer in `metal2vulkan_runtime::copied::CopiedBuffers::copy_in` (two reports, `195614` and `204303`, the same frame-for-frame stack on the `native-metal-encode` thread), so tonight's blind page legs (`open` refused 125, display link refused -6661) were measuring the missing desktop rather than the driver; the upstream guard (`CopiedBuffers::retire_overlapping`, plus reading the caller's side through the kernel) is already in `tooling/metal/c179/bridge-inputs/recover-c178.patch` and is **not** in the shipped plugin (`grep -a -c retire_overlapping` = 0 on the live `NativeAdrenoMetal`, `copied-host-pages` = 1); and auto-login is not the gate (the 20:30:43 boot put `piano` on the console with Finder unattended) - the login panel is where loginwindow parks after the window server dies. - Next: build c17.8 on `mac-lan` (`~/Codex/build-c178-run.sh`, log `~/Codex/logs/build-c178.log`, worktree `~/Codex/wt-metal178` at `08b74067`, snapshot `m2v-624bab39.tar.gz`, Rust `nightly-2026-11-15`), relink the plugin, take the new CDHash through `tooling/k273/recipes/metal-bundle-update.sh` and `metal-bundle-swap.ps1`, and grade on the fullscreen leg surviving twice with no `WindowServer-*.ips`. - Instruments: `tooling/native/session-gate.ps1` (new) plus the six page legs that now exit 6 with no desktop; the probe's first valid round is `VERDICT: PASS - 3 of 3 starts left a running Safari` with `piano-gpu-gl=0`, so that knob is settled for daily use. - Watch out: `private/piano-account-password.txt` no longer authenticates (`dscl . -authonly` refuses it), so `desk-login.sh` would mistype - regenerate before any HID login.

## 2026-12-08 22:3x the guarded bridge holds the desktop, the contract moves the client target, and the GPU helper is next
- Full write-up: `docs/results-2026-12-08-the-window-server-survives-the-churn-on-the-guarded-bridge-and-the-refresh-contract-reaches-the-family-at-120-hz.md`. Three things it settles: the guard is on the unit (live CDHash `1b91e2af`) and two fullscreen legs on the 21:57:47 boot left no `WindowServer-*.ips` behind, so the death that took the desktop is closed; `ul188-contract120` (ESP `0dbfff26…`) publishes `IOMFBDisplayRefresh` min = max = `0x2222222` (1/120 s) with step 0 and the display-link target reads **119.05 Hz** where ul185 read 57.64 Hz, which is the pointer-drag complaint measured; and the ceiling that remains is the compositor, not the family - 47.64 Hz reaches the glass with WindowServer at 73-77 % CPU and `WallpaperAerialsExtension` at 27.6 %.
- Next, in order: (1) A/B the GPU-helper death - boot `NativeAdrenoMetal.prev` (the bytes the unit ran until 21:56) and run `fullscreen-leg` twice; `com.apple.WebKit.GPU-*.ips` appearing there too means `tu_cs_alloc` reached from `binding::push_set` predates the guarded bridge and the work is a command-buffer lifetime bug, not ours; (2) the compositor ceiling, where the aerial wallpaper is a third of WindowServer's load and is the cheapest 120 Hz win; (3) the rows the table still refuses: three cold boots, two Android->macOS->Android rounds, the write-then-reboot check, and the finger axis row (the table will not accept an axis verdict taken on another boot).
- Instruments: `metal-bundle-swap.ps1` takes `-Bundle` because the driver reads `/private/var/ngpu/addons/NativeAdrenoMetal.bundle` (bind-mounted read-only at `/System/Library/Extensions`; `/Library/GPUBundles` is the seed's hidden copy), and its wait loop re-resolves the address (`458c3e0e`); `session-gate.ps1` matches tokens because `fullscreen-leg`'s `Str` joins the ssh answer with a space (`dcdc154f`). Build line on `mac-lan`: `~/Codex/metal-c178/prepared/NativeAdrenoMetal` -> `~/Codex/stage-ul187c.sh` (trust cache over the cache the panel runs, then `build-k273-esp.py`); Windows side `D:\Temp\ul187c-round.ps1`.
- Watch out: `stage-soft-metal.py` cannot stage into the seed on macOS 27 (the seed's APFS volume mounts read-only), so build the ESP from the trust cache it writes first, and never over the *installed* cache - over the one the panel boots, or `NativeAdrenoMetal.prev` stops being admitted; the recipe's `codesign --verify --strict` gate fails on this unsealed bundle for the shipped bytes too; `gop-shot` took nothing on the ul188 boot (`logs/ul188-daily.log` 22:32:03), which blinds every leg that reads the panel; and the driver's own `refresh contract: 120 Hz` line is still unaccounted for even though the published attributes say 120 Hz.
## 2026-12-08 23:3x a 125 Hz pointer is nearly free, so the trackpad lag is not the display path - Full write-up: `docs/results-2026-12-08-a-125-hz-pointer-costs-two-copies-in-nine-hundred-moves-while-the-trackpad-still-feels-laggy.md`. Three things it settles: the refresh credential the last section was owed is the registry, not a log line - `IOMFBDisplayRefresh` publishes `displayMin/MaxRefreshInterval = 35791394 = 2^32/120`, and the console's `Kernel boot args:` line is captured only 304 of its 1804 bytes, which is why `refresh contract: 120 Hz` was never seen; a 930-report 125 Hz sweep through COM7 moved `cursor` +980, `quiet-overlay-damage` +783, `quiet-glyph-off-stage` +2 and whole-panel copies +2 (`plane_moves` +168 on the earlier round), so the DPU cursor stage serves a fast relative pointer and the direct-scanout refusals are the *composed* path working as designed; and idle on this boot is WindowServer at 14.8 % of one core with 17.2 presents/s and `format=76051` refusals, i.e. the tiled base is still the open item. What is left for the owner's complaint is the cover's own report rate under a finger: no throttle exists in the plain path (`fGate` is the lid gate), so macOS accelerates one report per I2C frame at a declared 400 dpi against the pad's 865 counts/inch - measure it with the driver's `touch N:` trace (one line per 25 reports) across a ten-second drag; none exists in the last 25 minutes, so nobody has dragged by touchpad on this boot. Also: `esp-write-round.ps1` passed `-ExcludePorts COM6 COM7` space-joined, which binds only `COM6`, so the resident capture held COM7 and `win-hid-input.py` was locked out all evening; both call sites now pass `COM6,COM7`.

## 2026-12-09 00:1x the panel was the login window all along, and a reboot has not brought the network back - Full write-up: `docs/results-2026-12-09-a-closed-cover-locks-the-panel-while-the-session-stays-healthy-and-the-gate-misses-it.md`. Four things it settles: `gop-shot` is healthy again (155,419 B on the first try), so tonight's blind page legs were never the grabber - the panel was the login window because the cover is closed (`hall closed`) and PianoPolicy locks on cover-close on external power; `session-gate` cannot see that (console `piano`, Finder alive, System Events says frontmost `Finder`), so a panel leg's UNKNOWN is only worth something next to a shot that shows a desktop, and the gate needs a panel-side test, not a session-side one; the one credential in `private/piano-account-password.txt` is refused by `dscl . -authonly`, so the PC cannot unlock over HID; and `shutdown -r now` did reboot the board but reachability has not come back - `en1` has no address, ssh 2222 refuses and the COM6 pipe answers `no completion marker`, while the kernel keeps printing, so the way back is a cover opened and a login (or the ABL path), not another reboot. Two hazards for the next round: a stale `win-user-pipe.py --timeout 40` holds COM6 and makes every later `board-address.ps1` read as if the board were dead, and `-ExcludePorts COM6 COM7` space-joined excluded only COM7's neighbour (fixed in 638b80cc).




## 2026-12-09 10:1x both proofs asked for the same base and both were refused, so the refusal now carries a name
- Full write-up: `docs/results-2026-12-09-lease-proof-ab.md`. `ul196-directcomp` (ESP `98cf9eb8...`, KC `33f6e0b5...`, `native-gop-direct-compression=2`) went through the Android door with no hand: `machdep.piano_bootflag=1` over the root pipe, launchd `shutdown -r +1`, HyperOS on adb at 09:44:01, `adb reboot bootloader`, ABL fastboot at 09:44:14, maintenance image re-read the span it wrote and returned the image's own sha256, ABL reported `slot-successful:a = yes`.
- One boot, both proofs (`logs/ul196ab-lease-ab.log`): drain `hits +0 fallbacks +854 lease +854 cursor +0`, plane moves 0; owner `hits +0 fallbacks +1233 lease +1045 cursor +188`, plane moves 164. The owner proof is not the fix, but it is not the same refusal either: 188 requests reached the cursor term under it that drain never reached. The single `lease=` count cannot say which term refused, so acquisition now reports one per term: `machdep.piano_adreno_display_lease_terms` (`c551b97a`), with `canAcquire` reduced to `acquireTerm(...)==termOk` and the host test asserting they agree.
- `ul197-build.sh` is running on `mac-lan` from `c4215341` (`~/Codex/kc-ul197.log`, started 10:09:49); stage it with `~/Codex/stage-ul197.sh ul197-directcomp`, same single argument, same `ul188-contract120` base. The question the terms answer: is the base refused by a fence term (the request's producer epoch never the ring's, or the frame not retired) or by the VM (`vm`, `backing`, `late`)?
- Build-host hazards found the hard way: the tree on `mac-lan` lives on branch `build-main`, and remote `fork` is the fork while `origin` is lenzhang upstream - `git checkout main` there lands on a branch 1833 commits behind the build head and `git pull` then reports divergence. The ul196 build's edits sit in `stash@{0}` on that host and are fully inside `c551b97a`; do not pop it.
- Tooling: `android-door-chain.ps1` takes `-Board` because the Wi-Fi address was stale while the USB link-local answered, and `esp-write-round.ps1` wants the bare image name (a path makes it `FAIL-0 ... missing`); the touch-flip gate needs `ul196-directcomp.json` copied back from the build host next to the image.

## 2026-12-09 12:5x the lease gate refused the compression the layout gate had just armed
- Full write-up: `docs/results-2026-12-09-the-lease-gate-refused-the-compression-the-layout-gate-had-armed.md`. It names the base from the ring (`a frame surface 3200x2136 format 0x26424741 row 3200 offset 0 ... is not read`, `logs/usb-console/resident/com-1209-1138.log:4399` - `0x26424741` is `'&BGA'`), and it names the gate: `NativeGopDisplay.cpp:4783` reads the armed compression type and `:4832` did not, so a compressed base became `Layout::linear` and was turned back to `unknown` inside the same job. That is `format=16076` on top of `acquired=15111` with `layout-miss-*` all zero, read at 12:38 on `ul199-directcomp`.
- Fix `7bc54f15` arms the same value at both gates; `6d553357` retargets the seven args rows that the format-term lines had shifted. Host side green: six `package/NativeGopDisplay/tests/test_gop_*.py` on `mac-lan`, `check-args-defaults.py` 0 failed. Nothing hardware-verified yet.
- `ul200` is building in `screen -dmS ul200` on `mac-lan` from `7bc54f15` (`~/Codex/kc-ul200.log`, started 12:52:12, end is only ever the `build exit=` line); stage with `~/Codex/stage-ul200.sh ul200-directcomp` (base `ul188-contract120`, `--arg native-gop-direct-compression=2`), write through `tooling/native/android-door-chain.ps1 -Esp <bare name> -Expect <sha> -Board <board-address.ps1>`.
- Two host hazards cost time today: `nohup ... &` over ssh dies with the connection on macOS and there is no `setsid`, so a 26-minute build silently stops after its first line - use `screen`; and `scp` to the tablet closes the connection, so a binary goes over as gzip + base64 inside the ssh argument the way `metal-bundle-swap.ps1` sends a script.
- Pointer round on this boot (`logs/lag-a-*`): the DPU cursor plane does move (`plane_moves` 0 to 168) but 1887 swaps came with it and `quiet-overlay-damage` is 220, so the wall behind a taken base is `QuietMiss::overlayDamage` (`GopDirectScanout.h:218`) - the drag keeps costing a swap while the compositor redraws the overlay. `machdep.piano_keyboard_pointer` and `machdep.piano_touch_native` both read `reports=0` this boot, so nothing measured today came from a finger.


## 2026-12-09 14:4x the inherited base-stage blend words were the single-base refusal, and the panel now has no unnamed gate
- Full write-up: `docs/results-2026-12-09-the-inherited-base-stage-blend-words-were-the-single-base-refusal.md`. `ul201-directcomp` (KC `023a9669`, ESP `9f8ebfc3`) named the term it was built to name: `term 5`, i.e. `overlay::matchesSingleBase`, with the bonding sub-term clean (`bonded[term 0 ...]`) and `dpu-plan=4039`, `hits=0`. The register behind it is the base stage, read off the panel twice: `stage 5 fg-src 00004140 op 00000400 alpha ffff0000` against the plan's `0x100`/`0x03ff0000`.
- The bonding term is now exonerated with data instead of a guess: sampled through `machdep.piano_dpu_snapshot` (20 samples, idle and under ten CPU hogs), the two INTF frame counters agree every time and the line counters differ by 3-7 lines of 2310; the 17-line reading that looked damning was one snapshot taken while the round was busy.
- Change: the plan accepts ABL's opaque words on the base stage only, `matchesSingleBaseDetail` reports `{which, addr, want, got}` for the first disagreement, and the one-shot crossbar note prints it. Host side green (`build-native-piano-dpu.sh`, 7 objects, snapshot 2777 checks, vblank 31 checks; `check-args-defaults.py` 0 failed). Nothing hardware-verified yet.
- Two host habits worth keeping: `esp-write-round.ps1` prepends `out\persistent\` itself, so pass the bare image name (a path costs a whole door round at `exit=5`); and a round's own `capture-com.ps1 -Seconds 420` keeps COM5 after it prints `done`, which silently starves the resident capture - check the newest file in `logs/usb-console/resident/` is actually growing before a boot whose notes you need, and kill the stale capture if it is not.
- Next: build `ul202` from this head, stage it the same way (base `ul188-contract120`, `--arg native-gop-direct-compression=2`), and read `machdep.piano_dpu_direct_scanout` after a pointer round. `hits>0` opens the quiet-cursor term (`QuietMiss::overlayDamage`); `hits=0` now comes with the register, the expected word and the word the panel holds.


## 2026-12-09 15:4x the direct base is taken at last, and one unnamed hold closes the door again
- Full write-up: `docs/results-2026-12-09-ul202-takes-a-direct-base-then-closes-the-path-on-one-unnamed-hold.md`. `ul202-directcomp` (KC `71373df0`, ESP `d57357fd`, head `213da687`) through the door with no hand: `dpu-plan` 4039 to 0 and `hits=1` - the first direct base this project has latched, which confirms yesterday's diagnosis of the inherited blend words.
- Then one flip held, `dpu-indeterminate=1`, and `dpu-off` has been climbing ever since (4433 to 7599 in three minutes): `holdDirect` sets `directFailed`, the retire path never clears it, and `requestDirect` answers off for the rest of the boot. Four different terms return the same code and `underruns()` consumes interrupt bits, so the reason now prints once with the flush word, latch time, fsr faults, underrun word, producer verdict, slot and shown.
- The same pointer round (`logs/lag-c-stdout.txt`) shows the cursor route refusing on its bonding term 6 times while 20 snapshot readings say the true line skew is 3-7 of 2310 with equal frame counters: `bondedDetail()` now samples the pair up to four times and keeps the closest wrapped distance.
- Host side green (`build-native-piano-dpu.sh` 7 objects, snapshot 2777 checks, vblank 31 checks; `check-args-defaults.py` 0 failed); neither change is on hardware yet. Next set: `ul203` from this head, same stage recipe - it either shows `hits` climbing or prints the hold's reason.
- Habits that paid: the door takes the bare image name; check the newest `logs/usb-console/resident/com-*.log` is growing before a boot whose notes you want, because a finished round's `capture-com.ps1 -Seconds 420` still holds COM5; and `machdep.piano_dpu_snapshot` is a sampling tool, not just a one-shot dump - twenty reads of it answered a question that one read had gotten wrong.

## 2026-12-09 15:5x the ul202 boot stalled on Data, was parked through the door, and a stage on a stale KC was caught before the wire
- Console truth at the park (15:48:1x, `logs/ul203-park-com.log`): the boot was not merely slow, it was dead on its Data volume - `apfs_vnop_read ... device is not ready` + `IOBlockStorageDriver: request failed to start` on a tight loop, sshd accepting TCP but never answering, `sysctl` via ssh hanging 3+ minutes. The resident capture stopped growing at 15:42:51 (last file `logs/usb-console/resident/com-1209-1519.log`), so the minutes between 15:43 and the reset are unlogged and whether the UFS path died at 15:2x or only during the reset teardown is not yet settled. Owner-visible consequence: the trackpad pointer lag this boot was at least partly an I/O stall, not only the DPU cursor route - grade the next pointer round only on a boot where `disk3s1` never prints `device is not ready`.
- Parked unattended: COM5 `reset fastboot` answered, board is in fastboot (`7ccdd855`), no hand touched the unit.
- Trap caught: `stage-ul203.sh` was launched while the ul203 build was still in its driver loop, so it packaged the ul202 KC - `ul203-directcomp` came out byte-identical to ul202 (`d57357fd`, KC `71373df0`) and `kc-k27-native.bin` carried a 15:05 mtime from the previous round. Do not stage a round before its `build exit=` line exists, and check the KC mtime against the build start before believing a stage.
- ul203 build (`4259941f`, started 15:32, screen `.ul203`) was still in the per-driver phase at 15:5x; when `build exit=0` prints and `kc-k27-native.bin` is newer than 15:32, re-run `bash ~/Codex/stage-ul203.sh ul203-directcomp` (it rm -fs its own outputs), then ship img+json to `out\persistent\` and write through the open fastboot door (`esp-write-round.ps1 -ESP ul203-directcomp.img -Expect <new sha> -Tag ul203 -FromAbl -ViaFastboot`).

## 2026-12-09 16:1x ul203 moves the pointer on the DPU cursor plane with zero whole-panel copies; the ssh route went flaky on this boot
- ul203-directcomp (KC `9715c33f`, ESP `f4e2f7fc`, head `4259941f`) through the open fastboot door, `logs/ul203-flash.log` done at 15:52:48. First boot: no `device is not ready` anywhere in `logs/usb-console/ul203-first-com.log` or the resident file, so the ul202 Data stall did not repeat (cause still open).
- The pointer round the owner asked for, over the HID gadget (128 reports, 4×(220,140) steps=16): `machdep.native_gop_cursor` moves 1→129, swaps 28→156, **copies stayed 2**, flips +136 - every pointer update reached the panel's own cursor plane, which is the first time this project has done that at 1:1. The 1056-swap first-boot line confirms it system-wide: `1056 swaps flipped, 0 copied`.
- What still costs: `quiet-overlay-damage` rose 24→152 (exactly the 128 moves), so each move still trips the damage term behind the latched base - worth its own look once the feel is graded. The direct base still latches (`hits=1`) then holds once: `direct flip held: bad 8` = `surfaceDirectProducer` read 0 (`DpuFlip.h:1696`), and `dpu-off` runs the rest of the boot. Lossless plane flips carry the desktop either way, so the hold no longer strands the round in copies.
- ssh on this boot is intermittent (TCP accepts, banner often never arrives; `sshd-auth` sits in `Resolve user group list`; dwc3 `drops: receive 119`). The root pipe on COM6 answers everything, so the round ran through `piano-shell.ps1`. Track dwc3 receive drops in the next net round before blaming sshd.
- Owner test pending: trackpad drag feel on ul203 (the complaint that started the round). Counters are primed for a before/after read.

## 2026-12-09 16:2x the ssh detour was mine, not the board's; the ul203 acceptance chain is running
- Two wrong roads cost 25 minutes: the harness talks to the board as root@ with BatchMode (`esp-write-round.ps1:17`), while `piano@` has no `.ssh` at all and hangs in an interactive password prompt (`piano-sshd` authorizes `/var/root/.ssh/authorized_keys`); and a cold link eats the first one or two SYNs, which looks identical to a dead sshd. `root@ + BatchMode + ConnectTimeout=10` answered with a normal shell on the first real try.
- The cold-link behaviour matches the 2026-11-28 NCM TX-freeze note in kind (device-to-host frames lost right after the link has been idle; `to the Mac` frame counters keep moving here, so it is the mild form). Board side today: receive `drops: 119 (queue)` against the 64 KiB `kQueueBytes` ring, but nothing today reproduced the full freeze.
- Started the goal's acceptance chain on ul203 with no flash: `resume-and-accept.ps1 -Tag ul203acc -Legs all -SkipFlash -QuietColds` (cold boots through shutdown/console/abl, both switch round trips, hard reset, markers read back). Log `logs/ul203acc-resume.log`; the table builds as `logs/ul203acc-acceptance.md`.
- Pointer lane is waiting on one thing only: the owner's feel test on ul203 (the panel side is proven by counters: 129 moves for 128 HID reports, zero copies).

## 2026-12-09 17:0x the acceptance chain is on its legs; four host-chain faults were cleared on the way in
- `resume-and-accept -Tag ul203acc -Legs all -SkipFlash -QuietColds` (attempt 8, 16:56:4x) is past every gate this time: listener refresh exit=0 with the kill-and-respawn PASS, slot flags already right (`successful yes, unbootable no, retry 5`), resident capture running with `-ExcludePorts COM6,COM7`. Cold boots, both switch round trips and the hard-reset legs run unattended from here; watch `logs/ul203acc-resume.log`, table lands in `logs/ul203acc-acceptance.md`.
- Four host faults fixed on the way, each its own commit: the resident capture the round starts held COM6, the pipe the address tool needs (`02c9cd94`); the resume probes' `ConnectTimeout=6` could not outlive the cold-link SYN retries (`1846cc22`); one missed `Board-Address` after the resident handover was treated as a dead pipe, now it retries and can fall back to the opening probe's address (`88012371`, `fee8b671`); and `refresh-sshd-job` hashed its staged files through `Get-FileHash`, which once came back CommandNotFound inside the piped child and made the gate grade against empty hashes - it now hashes in-process with SHA256 over the bytes (`fee8b671`). The stale REFUSE exit=7 was that empty-hash comparison, not the board: the board listener already carried `cdd35137` and still does.
- The cold link itself is still open driver work: after ~30-60 s without traffic the device-to-host side eats the first connection (SYN-ACK/ARP reply lost), later ones flow. A 2 s keep-alive to port 2222 (`logs/link-warmer-ul203acc.ps1`, started for this pass) keeps it awake and is the current workaround. Mild form of the 2026-11-28 freeze; the full-freeze witness (`to the Mac` counters frozen) is not what we have here.

## 2026-12-09 17:5x the restart's freeze names itself: wifi's way out, ul204 carries the markers

- Normal restart try 1 (16:59:22) never reached `reboot(2)`: launchd's bootout stalled after the utun2 quiesce lines, kernel printing died at 83 s, and the guard's watchdog bit (pon-history of the next boot: reset-type=HARD). A reason-0 boot guard parks the *watchdog reset*, so 0/4 clean is the freeze's symptom, not ABL's fault.
- The 17:10 monitor-reset restart got its full restart-word/failover lines, ran the wifi ladder to its end, printed `PCIe NoC: SN4 withdrawn ... taken (0)` and then nothing until failover's 1154 s self-reset (that boot's 17:20:04 came back on its own, matching the deadline). Every clean restart since 17:26 ran with Wi-Fi *not joined*; both freezes ran with the join live. The halt stage's last `piano-halt: begin` was proc_shutdown dexts; the success-path logs show the rails `put:` and `powered down` lines follow the NoC withdrawal right away, so the stop sits between them.
- Prime suspect on the code side: `piano_wcn_kernel_mutex_lock` was an unbounded `IOLockLock` taken as the first act after `nocVote` (no wait ever prints) - `26f0c2df` makes it waited-and-speaking (names the wait at once, every 5 s, and how long it took) and adds direct-console halt steps for chip power-off, the PMIC BT_EN read, the NoC vote, and the rails put. Built, to be run: the ul204 KC (Mac screen, head 26f0c2df, log `~/Codex/logs/ul204-build.log`); stage-ul204.sh adds `piano-wifi-haltwatch=1` on top of ul203's line.
- Owner's trackpad ask: no pointer report reached this boot (PianoThermal: input reports 2, pointer 0; cursor plane moves=1 eleven minutes in) and no HID relay runs on the Windows side - a drag test must wait for the owner's setup; the counter lane is otherwise ready.

- Gate follow-up (same evening): a dext termination asks as driver stop, which the first halt gate kept quiet - `e05dc407` prints the entry/exit of PianoWifi::stop directly and lets that path speak the halt steps; the ul204 build on the Mac restarted on this head (PID 47793, `~/Codex/logs/ul204-build.log`) so the KC carries both halves.

## 2026-12-09 19:2x build provenance: the flashed kernel is 23 patches behind the repo
- Checker: `tooling/native/k27-patch-presence.py`; write-up: `docs/results-2026-12-09-the-kernel-on-the-tablet-is-not-this-repositorys-patch-series.md`. Both prepared trees on the build Mac (Dec 1 and Dec 7) miss the same 23 of 72 patches, including 0080 (orderly reboot sets the reason normal), 0097 (the persistent halt trace `piano-halt-trace=1` asks for) and 0100/0101.
- Consequence for the restart leg: the park at uptime <180 s is 0063-without-0080, so 'no failover arm line, no halt banner' was not evidence about the hang. Re-grade every kernel-side restart/sleep claim made from the tablet since Dec 1.
- Build Mac freed 34 GiB (126 old ESP images, two stale prepared trees, three tarballs); ul205 goes through the standalone recipe with `K27_BUILD_ROOT`, gate = the checker reports only the WC pair missing.
- The tablet is out of reach since 18:39 (console bytes stopped at uptime 164 s, no gadget, no ssh, no fastboot, and the watchdog did not bite); the owner is reconnecting the cable.

## 2026-12-09 20:1x the pointer lag has a mechanism, and the flashed kernel is a 0089 WC build
- Owner reported the cover touchpad pointer laggy again. Mechanism (`Wn8030Piano.h PollPlan::mode`): gpio80 reads closed all boot while the MCU says attached and laptop mode, so the plan selects `slow` and the interrupt wait is bound by `hallMs` (500 ms); a pointer report the MCU queues without a fresh gpio97 edge therefore waits up to half a second at the start of every drag. A folio folded behind the pad parks its magnet on gpio80 *while the pad is in use*, so closed cannot mean rest.
- Fix `b6e2978b`: `PollConfig::hallSlowsPoll` behind `piano-keyboard-hall-poll` (auto/never/always); auto lets a closed reading slow the loop only where the reading gates input (`-lid`, `-lid-drop`), and the cover power gate keeps slowing on its own. `keyboard_host` asserts both branches (all passed, 20124 I2C waits). To be run on the cover.
- Provenance of what is actually flashed: `out/persistent/ul204-haltwatch.json` says `about: macos from ul188-contract120.img`, so ul202-ul204 only restaged ESP entries and every kernel-side measurement since then belongs to ul188. ul188's kernel is named `kernel-k273-0089-s0001-native.macho` (ul190's build log), i.e. `PIANO_K27_GPU_TIER_WC=1` with `K27_TREE_TOP=89`.
- That tree is gone with the deleted prepared trees, which is why a kext-only rebuild of PianoKeyboard is not possible either: the kext compile recipes live with the patched tree.
- ul205 (`K27_TREE_TOP` default 66, non-WC) dies at 0130 on machine_routines.c: that series excludes 0077/0089, and the driver cleans the tree on failure, so nothing was left to inspect. ul206 reruns the standalone build with the WC variant at top 89 (PID 61705, `~/Codex/ul206.log`, `~/Codex/kbuild-0142/build-kernel.log`).
- Channel: the tablet is back over Wi-Fi ssh (`192.168.31.98:2222`, key `~/.ssh/piano-board`, reached through `ssh mac-lan`; `~/Codex/pb.sh` is the wrapper), but there is no USB path on either host: no COM ports, no fastboot device. A cadence sampler reads `machdep.piano_keyboard_pointer` every 5 s into `~/Codex/pt-drag.txt`; every counter has been 0 since the 18:36 boot, so the 20 s finger drag the owner was asked for has not happened yet.

## 2026-12-09 21:5x the series past 0130 is re-anchoring, one patch per 9-second step
- 0130 re-anchored (`712c01bd`): its four hunks were cut against the prepared tree (hunk 1 above the reason writer where 0097's recorder now sits; hunk 2 on an `obsv[]` writer that `halt_bus_take()`/`halt_read()`/`halt_write()` replaced). Behaviour unchanged, header half byte-identical, `git apply --check` green against the staged series at 0129 with `piano_restart_claim()`/`piano_restart_take_normal()` resolving.
- `tooling/native/k27-series-apply.py` in use: `rm -rf ~/Codex/series-0089 && python3 -B tooling/native/k27-series-apply.py --stage ~/Codex/series-0089 --line k273 --variant native-wc --top 89 --xnu-repo ~/Codex/xnu-src` restages and walks the plan (8 s to the first refusal) and prints the rejected hunk beside the tree. It does not commit; the stop position lives in `.piano-series-state.json`.
- Where it stands: 116 of 135 entries, stopped at 0131 (`kern_shutdown.c`, where the tree has `unmountroot_pre_hook()` where the hunk expects the dext-termination notification). 19 entries to go, then the first thing worth believing about this kernel is that it compiles: `K27_BUILD_ROOT` plus `tooling/ci/k27-kernel.sh` is the documented standalone chain and needs no tablet.
- Still owner-bound: no USB device on either host (no COM, no fastboot), so nothing can be flashed and `machdep.piano_keyboard_pointer` has stayed at `reports=0` since the 18:36 boot - the 20 s cover drag that grades the pointer fix has not happened.

## 2026-12-10 05:3x the HID input port was locked by our own console capture; the pointer lane is clean at 1:1
- All three ACM functions were held: two `-Resident` captures (PIDs 191664, 189488) open every advertised port, so COM7 (piano-usb-hid input) answered Access denied and every `win-hid-input.py` run failed to open it. The resident capture is back with `-ExcludePorts COM6,COM7`; the comma-joined exclusion habit from 12-09 is why this recurred.
- With COM7 free the gadget works end to end: `status keyboard 1 pointer 1`, and one `drag 240 160 --steps 40` pair (84 reports) took `machdep.native_gop_cursor` from `moves=0 swaps=1` to `moves=79 swaps=81` with `copies=0`. Pointer reports reach the DPU cursor plane 1:1, so the complaint is not this lane.
- No physical input reached macOS during 32 min of sampling: `piano_keyboard_pointer reports=0`, `piano_touch_native reports=0 downs=0`, and the console agrees (`alive at 1920 s: keys 0, touch 0, mouse 0`, `idle: 2050 active at 4 ms, 100 idle at 30 ms, 0 slow at 200 ms; hall closed; poll idle`). The laggy-pointer complaint has no measured counterpart on this boot, and the axis-direction question stays open.
- The board is at the login window, not a session: console owned by root, `loginwindow` pid 164, no SecurityAgent, no Finder. Typing the password over the gadget (the device answered `ok 56`, then `ok 212` after click, clear, type and Return) does not produce a session, and `log show` on the board never returns (past 2.5 min), so loginwindow cannot be read this boot. Candidate cause for both this and the reported wrong passwords: the 407 multi-linked root-volume files that answer ENOENT (directory-services helpers), not the password itself.
- Committed and pushed to origin/main (`ab438c90..016c02e9`): `e4f56c9f` (the cover counter now counts its own kind-02 mouse reports, `mouse=` names that route; `keyboard_host` green at 20124 I2C waits, still to be run on a cover), `6bff4c0b` (the pointer sampler named `machdep.touch_native`, an OID no build registers, so its touch column was always zero), `016c02e9` (TASK notes). Upstream `lenzhang/main` has nothing newer than this head.

## 2026-12-10 06:1x the seed has no SecurityAgent, auto-login is the only way in, and multi-linked files still cannot be exec
- Two boots graded the same way: console owned by root, `loginwindow` (pid 163/164) with **no SecurityAgent process and no Finder**, `machdep.native_gop_gpu_presenter offered=0`, cursor plane alive (`moves` 0 to 21 from a HID drag, `copies=0`). `gop-shot` returns 89,711 bytes of pure black on both boots (`source=flip`), which is the stale flip surface while direct scanout owns the panel, so it says nothing about what the owner sees.
- Why the screen stays at a login state with no way to type: `/System/Library/CoreServices/SecurityAgent.app` **does not exist in the seed** (SecurityFoundation.framework likewise absent, `/System/Library/CoreServices` holds 224 entries and includes LoginWindow.app). Deleting `autoLoginUser` and killing loginwindow produced no auth agent and no login UI after 60 s, so the auth UI cannot appear on this seed at all; auto-login is the only route to a session. The plist was restored from `/tmp/loginwindow.plist.bak` (autoLoginUser=piano, autoLoginUserScreenLocked=0 back in place, root:wheel 644).
- The auto-login failure now has a candidate mechanism: multi-linked files on the root volume still answer ENOENT **on exec**, live proof `-rwxr-xr-x 5 root wheel 251680 /usr/bin/grep` then `/usr/bin/grep: No such file or directory`. `/usr/libexec/security_authtrampoline` execs fine and `security authorizationdb read system.login.console` returns the full evaluate-mechanisms rule, so the authorization database is not the problem - a mechanism helper that cannot be exec is.
- Tooling learned: the board-side runner must not pass `tr -d \015` - BSD tr reads that as NUL plus the digits 1 and 5, and it silently deleted every 1 and 5 in a probe body (`2>&1` became `2>&`, `head -18` became `head -8`). Bodies are written LF-only and copied verbatim now: `~/Codex/board-run.sh <body>` on the Mac runs `~/Codex/<body>` on the board through pb.sh, and `~/Codex/shot-run.sh` re-ships `/tmp/gop-shot` (rebuilt for arm64 at `~/Codex/tip-check`) and fetches `/tmp/s2.png` back. Both are worth promoting into `tooling/native/gop-shot/`.
- `shutdown -r now` over ssh works (the earlier `nohup ... &` form did nothing); the reboot self-healed through ABL in about four minutes and the slot budget still has room. The COM5 console in macOS is kernel-console only - typed lines (`help`) are swallowed, so a reboot has to come from ssh, not from the console.

## 2026-12-10 06:4x the link-count rule is now measured, a launchd job was caught in its loop, and an earlier claim here was wrong
- Open (not just exec) fails by link count and nothing else, measured on the live board with shell redirects so no broken binary was needed: `/usr/sbin/appleh13camerad` nlink 2 FAIL, `/usr/bin/grep` nlink 5 FAIL, `/usr/bin/login` nlink 1 OK, `/sbin/launchd` nlink 1 OK, `/usr/bin/true` nlink 1 OK, `/bin/sh` nlink 1 OK. This is the k27 union at `/` losing a shared APFS record, exactly as `docs/results-2026-12-10-every-multi-linked-file-on-the-root-volume-answers-enoent.md` concluded, now with a second independent instrument.
- A victim caught in the act: `com.apple.xpc.launchd <Error>: Missing executable detected. Job: com.apple.appleh13camerad Executable: /usr/sbin/appleh13camerad` once every 5 s, pids 66386 to 71745 in 40 s, which is what made the resident capture 11 MB and every console grep slow. `launchctl bootout system/...` answers Could not find service while `launchctl disable system/com.apple.appleh13camerad` (and the h16 twin) takes: console growth is back to about 150 bytes a second. The disable lives on Data and survives reboots; the daemon cannot work while its own binary will not open.
- Correction to the 06:1x entry above: the claim that the seed has no SecurityAgent is not supported. The console of the previous boot carries `SecurityAgent[96596] triggered unnest of range ...`, so the agent does exist and does run; what is true is that no SecurityAgent process exists on either boot while I probed, and that the boot carries the credential-manager fix (`ACMTRM: acm_fastsim = 0x1`, `AppleCredentialManager: init: inited KE[1] ... SIM=YES USESEP=NO`). The most likely reading of the failed login is therefore a helper in the auth chain that cannot open, not a missing agent.
- Also true of this boot: the login config was restored (`autoLoginUser=piano`, `autoLoginUserScreenLocked=0`), and typing the password over COM7 produces no session and no agent. The open question that grades next: whether launchd logs an exec failure for the auth chain the way it does for the camera job - the capture is now quiet enough to read it.

## 2026-12-10 07:0x the k27 series walks to 0134 of 135, so the kernel that can carry the union fix is close
- `k27-series-apply.py --stage ~/Codex/series-0089 --line k273 --variant native-wc --top 135` moved the checkout from 116 of 135 to a stop at `k27/0134-k27-piano-restart-failover-the-restart-holds-the-watchdog-from-its-start-and-pets-it-as-its-stages-advance.patch`: 0131, 0132 and 0133 land as they stand, and 0134 refuses in three files (`osfmk/arm64/piano_pm.h:92`, `osfmk/arm64/machine_routines.c:1126`, `bsd/kern/kern_shutdown.c:97`) because 0131-0133 already added the restart-word and sleep-sched declarations the hunk expects above its own block. Two entries to re-anchor, then the union fix becomes buildable.

## 2026-12-10 07:2x the 0134 claim is retracted: --top is a split point, and the real frontier is 0131 in five patches
- The 07:0x entry above is wrong and was measured with the wrong plan. `--top` is `base_series_top`, the split inside `local_series` (`tooling/repro/k27-inputs.py:159`): `groups = patches 0053..top + patches/k273 relink + patches >top`. Passing `--top 135` therefore puts 0090-0135 **before** the relink series instead of after 0089, so the run was applying a different order into a tree that already had the 0089 order - whatever it reported is not the installed kernel
- Measured the right way, a clean stage (`~/Codex/series-wc89`, `--line k273 --variant native-wc --top 89`) stops where the 21:5x note said: **116 of 135, `k27/0131-k27-piano-restart-failover-a-restart-that-will-not-finish-resets-the-tablet-on-its-own.patch`**, refusing in `bsd/kern/kern_shutdown.c:284` and `osfmk/arm64/piano_pm.h:79`. So the work is 0131 through 0135 - the whole restart-failover five - not two entries, and 0134 depends on symbols 0131 introduces (`piano_watchdog_freeze_pings`, `piano_reboot_stage_begin`, `piano_restart_failover_arm` are absent from `piano_pm.h` until then).
- Standing rule for anyone re-anchoring: always `--top 89` for this line, check the plan with `k27-inputs.local_series` before blaming a patch, and never continue in a stage directory built under a different split.

## 2026-12-10 08:0x the restart-failover five is re-anchored, the series walks to k27/0141, and the 135-patch kernel is building
- Owner reported the cover touchpad pointer laggy again. Measured on the running boot instead of theorising: `machdep.piano_keyboard_pointer` `reports=0 sent=0` and `machdep.piano_touch_native` `reports=0 downs=0` over 14 one-second samples, with `machdep.native_gop_cursor` frozen at `moves=21 swaps=26` for the whole window, and the previous boot's console agreeing over 420 s (`alive at 420 s: keys 0, touch 0, mouse 0`, yet `346 reads / 138 frames / 131 edges` - the MCU answers commands and sends no input report). So this is a dead pointer path, not a slow one, and the axis question cannot be graded until a report arrives. The in-tree answers (`piano-keyboard-irq-quiet` default 2000, `piano-keyboard-hall-poll=auto`, and the `mouse=` counter that covers the kind-02 route) are all newer than the flashed ul188 kernel, and the running kext still prints the counter without `mouse=`, which is why a working pointer could read as `reports=0`.
- The k27 plan's frontier (0131-0135) plus 0139 is re-anchored onto this tree and pushed as `7a8fca58`: `kern_shutdown.c` gained the `piano_halt_stage(PH_*)` blocks the 27.0.1 context did not have, `piano_pm.h` now declares past `piano_boot_guard_orderly`, 0133 moves `machdep.piano_restart_started` to `piano_restart_begin_claimed`, and 0141's swapfile wait had to be placed by hand around the `XNU_VM_GUEST` arms. 0136, 0137, 0138, 0140 and 0141 land as they stand; only `armcpu/*` remains and the k27 tree does not carry those.
- How to redo it, since the order matters: `--top 89` always (it is `base_series_top`, a split point), one `git apply --reject` per patch against the committed stage, fix only the rejected hunks, commit, and regenerate the patch file with `git show --format= <sha>`. Applying the same patch twice is what produced duplicated `piano_watchdog_ping_stage` bodies earlier; `git apply --check` from a clean stage first, and count the definition (`grep -c "^piano_watchdog_ping_stage(void)\$"`) before committing.
- ul207 (`mac-lan:~/Codex/ul207-build.sh`, log `~/Codex/kbuild-135/build-kernel.log`, launched 06:24) builds the k273 native kernel from a clean tree with the re-anchored patches, `K27_TREE_TOP=89`, `PIANO_K27_GPU_TIER_WC=1`, `JOBS=6` on 32 GiB of free disk. Its gate is `tooling/native/k27-patch-presence.py`. Track it to a result before starting another tree.
- Next after the kernel: the union lookup at `/` (the k27 kernel's `union-hide-lower`) has to resolve a shared APFS object record, because a name with nlink >= 2 answers ENOENT - that is the gate to a desktop session, and `docs/results-2026-12-10-every-multi-linked-file-on-the-root-volume-answers-enoent.md` holds the measurements. The hiding logic to read is `~/Codex/k27-baseline-49/0015-union-lookup-*.patch` (bsd/vfs/vfs_lookup.c) and the `virt_union_*` helpers in `0023-union-hide-lower-*.patch`.

## 2026-12-10 08:4x the re-anchored series compiles-fails, is fixed in place, and the ENOENT narrows to open()
- ul207-ul211 each died for a different reason, all of them build-host facts worth keeping: the plan needs `0141` re-anchored too (only ul207's log showed it, because the earlier run stopped before it); `tooling/kernel/build-kernel.py` wants `<repo>/out/inputs` to exist, so a fresh worktree needs `out` pointed at the shared tree (`~/Codex/tip-main/out -> ~/Codex/upstream-tip/out`); and the standalone chain requires `K27_KDK_HEADERS` plus `K27_KDK_HEADERS_SHA256` (`tooling/ci/stage-kdk-headers.sh` on `~/Codex/kdk/Kernel_Debug_Kit_27.2_build_26C5035r.dmg`, hashed with `build-kernel.py --hash-tree`). ul211 got all the way through staging (so the re-anchored patches reproduce from a clean baseline) and then failed to compile.
- The compile errors were in my re-anchored text, not upstream's: three `printf` format strings had lost their backslash-n (`kern_shutdown.c:285` and `:290`, `machine_routines.c:1155`) because a shell here-doc plus a Python string literal each ate one backslash, and `piano_psci_reset();` was called bare where this tree declares `piano_psci_reset(unsigned site)`. Fixed in the patch text itself (`213eaa87`): the joins keep the hunks' counts right, the failover deadline now resets from `PR_FALLBACK_RESET` and a panic inside a restart from `PR_PANIC_FALLBACK_RESET`. ul212 builds `213eaa87` in `~/Codex/kbuild-135f`.
- Habit for anyone re-anchoring with a scripted edit: write the insert file with a quoted here-doc or a scp'd script, never let the shell rewrite backslashes, and check the result with a quote-parity scan (`/tmp/ser/repair.py check` on the Mac) before exporting a patch - the compiler is an expensive way to find a split string.
- The multi-link ENOENT is now narrower than the 06:4x note had it. Measured with shell redirects on the live board: `stat` succeeds and `open` answers ENOENT for the same name (`grep`, `egrep`, `rm`, `unlink`), from every absolute path (`/System/Cryptexes/OS/usr/bin/grep` too) and from a relative `openat` inside `/usr/bin`, while `login`, `launchd` and `true` (nlink 1) open fine. So name resolution succeeds and something at open time fails - the union lookup patches (baseline 0015 and 0024) are not the direct cause. The mount table says `/dev/disk2s1 on / (apfs, read-only, union)` is the SystemOS volume, its covered lower layer is hidden by `union-hide-lower` (that is why it is missing from `mount` and `getfsstat`), and `disk2s2` is the Restore/Update volume, not the OS volume. The next instrument is a kernel-side print of who returns ENOENT for an nlink>=2 open, which the ul212 kernel can carry.

## 2026-12-10 09:0x the open-only half has a mechanism, and the whole 0141 series now compiles
- Full write-up: `docs/results-2026-12-10-a-compound-open-never-reaches-the-union-retry-so-a-shared-name-answers-enoent.md`. The short of it: `open()` is the only caller that sets `NAMEI_COMPOUNDOPEN`, and with it `lookup1()` returns at `ISLASTCN` before the `lookup_error:` union retry, so a name the covering volume does not carry is handed to that volume alone and answers ENOENT - `O_EVTONONLY` and `O_SYSLINK` fail identically, `stat` of the same name works, and `openbyid_np` is EPERM for everything and useless as an instrument. `patches/k27/0142-...` (`a75a170c`) refuses a compound open below the union's top (`piano-union-nocompound=1`) and names who returned the error (`piano-union-trace=1`).
- Kernels: ul212 (`213eaa87`, the re-anchored restart series) built green and `k27-patch-presence.py` said `total 72: OK=72` - the first time since Dec 1 that the restart/halt/watchdog patches are provably in a buildable tree. ul214 (`a75a170c` = ul212 + 0142) says `total 73: OK=73`, compiling in `mac-lan:~/Codex/kbuild-135g` (outer `~/Codex/ul214.log`, inner `build-kernel.log`, driver `~/Codex/ul214-build.sh`).
- Kexts: the whole native set was rebuilt against ul212's recipe dir (`~/Codex/ul213-kexts.sh`, log `~/Codex/ul213-kexts.log`, 07:05-07:20) - `out/native-kexts/PianoKeyboard/PianoKeyboard.o` now carries `piano-keyboard-hall-poll`, `piano-keyboard-irq-quiet` and the `mouse=` counter, so the pointer-cadence fix is on the image rather than only in the tree. Two gates that stop the kext chain cold and how to pass them: `check-args-defaults.py` needs `piano-keyboard-blank` anchored at PianoKeyboard.cpp:234 (fixed as `04a76127`), and `K27_KEXT_HEADERS_SHA256` must come from `build-kernel.py --hash-kext-headers` (53c18612...), not `--hash-tree`, which digests the whole directory and is refused.
- Host routes to this board, restated because the old ones were aimed at nothing: the ssh key on the Windows machine is `retained/backups/usb-dev-key/dev2` (not `~/.ssh/piano-board`), the USB gadget's link-local pair answers (`169.254.170.32` this boot, Windows side `169.254.142.124`), and the Wi-Fi lease is dead while `ifconfig en0` still reads `status: active` - so `192.168.31.98` timed out for the whole round. Ask `tooling/native/board-address.ps1` instead of hard-coding, and `piano-shell.ps1` (COM6) answers whatever the network state is.
- The board's own `base64`, `grep`, `shasum` are among the ENOENT names, so `win-push-file.py` stages bytes fine but its decode step reports a wrong hash: decode with `openssl base64 -d -A -in <staged> -out <file>` and verify with `openssl dgst -sha256`. `curl`, `tar`, `openssl` themselves run (single-linked).
- `who` on this boot is empty: nobody is logged in, which is the same ENOENT line as the blank widgets and the invisible white controls, not a separate input problem.
- Build Mac's git layout, because it has already cost two relaunched builds: there `origin` is `lenzhang/UniXNU-xiaomipad8pro` and `fork` is `xifan-xifan/...`, and `~/Codex/tip-main` is a *detached* worktree, so `git merge --ff-only origin/main` silently builds the old head. Update it with `git fetch fork && git checkout --detach fork/main`.
- Queued, in order, all unattended: `~/Codex/ul214-kc.sh` (kernel cache from kbuild-135g's `mach...noctf` plus the rebuilt kexts) -> `~/Codex/ul214-esp.sh` (base `ul206-net188`, adds only the two `piano-union-*` args) -> `tooling/native/esp-write-round.ps1 -ESP ul214-unionfix.img -Expect <sha> -Tag ul214 -FromAbl -ViaFastboot` with `-Board` taken from `board-address.ps1` -> `slot-rearm.ps1` for boot_a's slot-successful bit while the board is in ABL anyway. Grades: `/usr/bin/grep` opens and execs, `stat -f %Su /dev/console` reads `piano`, launchd stops printing `Missing executable`, then `~/Codex/pt-drag-sample.sh` against a 20 s finger drag for the pointer cadence and both axes.
- Acceptance is still recorded as zero: no cold-boot triple, no Android->macOS->Android round, no write-and-reboot read, no hard-reset self-heal, no pointer round with real finger reports.

## 2026-12-10 08:5x ul216 is on the tablet with the 0142 refusal, it changed nothing, and the refusal was aimed at the wrong member
- ul216-unionfix.img (`3a40afb0...`) written 08:11 through the spent-retry door (`burn-retries-to-abl.ps1` cycle 1 at 08:10:56 gave the fastboot door), `erase esp` plus the 273 MiB span, and it booted the 07:45 kernel. `esp-write-round.ps1 -FromAbl -ViaFastboot` still ended FAIL-4 because it re-resolves the board address with `board-address.ps1`, which printed nothing; the address was 169.254.145.116 this boot and the read-back grading has to be done by hand.
- Grades on that boot: `grep`, `stat`, `rm`, `egrep`, `uptime` all 127; `sed`, `tail`, `printf`, `cp` run. No `lookup grep`-style trace line at all (313,156 trace lines, every one `error=0`), and no `vnop_open` note for these names, so the ENOENT is answered inside the combined open. A hardlinked pair written to Data opens fine there, so `nlink>1` alone is not the term. Full write-up: `docs/results-2026-12-10-the-0142-refusal-missed-the-covering-member-because-it-is-its-own-top.md`.
- `patches/k27/0143-*.patch` (this entry's commit) refuses the combined open on either side of a union, because the covering member that carries `MNT_UNION` at `/` is its own `virt_union_top` and so was never refused, and it names the first 40 refusals. ul217 = ul216's line plus that patch: `~/Codex/ul217-build.sh` (kbuild-135i) then kc, esp, and the door again.
- Slot bookkeeping: `slot-rearm.ps1` found `slot-successful:a no` and `slot-retry-count:a 6` (the ESP write plus `--set-active=a` restored the budget), wrote bit 54 of boot_a in both GPT copies, and its maint-session exited 3 - read the state again before trusting it (`slot-rearm.ps1 -CheckOnly`).
- Both resident console captures (PIDs 175560, 149460) were stopped: two owners of COM5 left `resident/com-1210-0752.log` at 0 bytes while data flowed. A plain `capture-com.ps1 -OutFile logs/ul216-uniontrace.log -Seconds 200` is what produced the evidence above; start exactly one owner after the next boot.

## 2026-12-10 09:2x ul217 refused nothing, because the open paths never ask the wrapper that holds the refusal; 0144 wires all three
- ul217 (`48c677be...`, kernel 08:50, 0143 printf present in the image) written 09:04:46 through the console door - `reset fastboot` on COM5 answered in 10 s, so the restart series in ul216 opened that door for good - and booted. `grep`/`stat`/`rm` still 127, `ioreg` 0, and `logs/ul217-com.log` has 12,396 union trace lines and zero `compound refused`.
- Cause, from the tree: `vn_open_auth` (vfs_vnops.c:488), `vn_open_auth_do_create` (:221) and the namei loop (:615) each call `vnode_compound_open_available()` directly, and only `vfs_subr.c:8064` calls `namei_compound_available()`, which is where 0142 put the refusal. So `VNOP_COMPOUND_OPEN` at :548 answered ENOENT and `goto bad` skipped the note at :721 - no retry trace, no open note, exactly what was measured twice.
- 0144 (45ca2ee1) routes those three sites through `namei_compound_available(dvp, ndp)`. ul218 = ul217 line + 0144, building on `mac-lan:~/Codex/kbuild-135j`; the grade needs `compound refused dir=/usr/bin` on the console plus grep/stat/rm answering with output.
- Write-up: `docs/results-2026-12-10-the-three-open-paths-ask-the-filesystem-directly-so-0142-s-refusal-was-never-consulted.md`.

## 2026-12-10 09:5x the folded file-id space was the term: with `k27-volgrp-ids=0` grep opens and Finder and Dock are running
- ul219-volgrp0.img (`4c93d7cd...`) = ul216's kernel cache (`kc-ul215.bin`, 07:45) + one line argument `k27-volgrp-ids=0`, written 09:45 through the console door, `live args: MATCH`. Same kernel as the boot that measured `grep rc=127`.
- Grades: `grep`/`stat`/`rm`/`ioreg`/`sed` all exec (rc 2/0/64/0/0), `grep -c . /etc/hosts` prints 9, and `ps` shows WindowServer 158, loginwindow 161, **Dock 1257, Finder 1263** - the first real GUI session on this line. Write-up: `docs/results-2026-12-10-k27-volgrp-ids-0-opens-the-multi-linked-names-the-folded-id-space-was-the-term.md`.
- Consequence for the tree: 0142/0143 are downstream noise and 0144 was withdrawn (02244fb7). The daily line has to state `k27-volgrp-ids=0` because the compiled default is 3; the governed default row in `tooling/k27/args-governed-defaults.txt` and `docs/k27-userland-args.md` still describe 3 and need a decision, not a silent flip.
- Still to grade before that decision is safe: app launch and bookmarks without the fold (0083's reason for existing), Spotlight/mds, the auto-login user, then the pointer round the owner reported (both touch axes and the cover, `machdep.piano_keyboard_pointer` and `machdep.native_gop_cursor`), then the acceptance list (3 cold boots, 2 Android->macOS->Android rounds, write/read-back, hard reset).
- `tooling/native/board-address.ps1` was asking the board `ifconfig en1 | grep inet`, and grep is one of the names that could not exec - that is why every round lost its address. Fixed in 02244fb7 and re-checked: it now answers 169.254.51.50 / 169.254.x per boot.

## 2026-12-10 10:2x the pointer lag has a counter behind it: the direct route closed on its way out and 17,653 frames were copied by CPU
- `ul219-volgrp0` runs the desktop but flips the DPU about eleven times a second, all of them copies (`hits=2`,
  `dpu-off=17653`, `native_gop_gpu_presenter offered=0`, latch mean 6.3 ms). GPU fences are not what is slow on that path:
  the copies waited 2.1 ms mean and none timed out.
- Cause and fix in `docs/results-2026-12-10-an-underron...` (see the short name: `...underrun-on-the-way-back...`): an
  underrun seen while the handoff back to the boot framebuffer latched was promoted to the never-reopen verdict.
  63ea8f80 keeps that verdict for what the panel itself says, lets a timing miss reopen after the cool-down, and prints the
  term that closed the route and the term that keeps it closed. Host side green, and the old header fails six of the new checks.
- Still open on this line, in order: `ul220-directreopen` on the panel (hits climbing, flips/s up); why `bad 8` (producer
  verdict 0) spoke on the second direct base; the `k27-volgrp-ids=0` decision; the pointer cadence with a hand on the cover;
  `slot-rearm` maint-session exit=3; the acceptance list, whose counters are all still zero.

## 2026-12-11 01:2x the reopen gate landed on the panel: 57.7 flips/s instead of 9.8, and no CPU copy for three minutes
- `ul221-directflip` (`8eecc206...`, base `ul206-net188`, `kc-ul220.bin` `63edba25...`, same ADT and arguments as ul220) boots,
  logs in at the login window with 123456, and shows Finder, Safari's privacy report, the calendar and weather widgets and the Dock.
  Console: `direct route reopened after 1 hold(s), 5027 ms` - ul220 never reopened, because term 4 read `slots.shown`.
- Counters, 10 s apart: `hits 145 -> 147`, `flips 3308 -> 3891` (57.7/s, against 9.8/s on ul220), `copies=0`, `cursor_forced=0`,
  `refused=1`. The panel itself runs 127 Hz (`frame` +254 in 2 s), so the old 10/s was the boot path, not the link.
- Pointer lane graded without a hand on the glass: `win-hid-input.py move` sent 200 reports and `native_gop_cursor moves` rose 200
  with 0 copies, so the pointer glyph path is 1:1 and was never the lag; what the owner saw was the 10 Hz boot path around it.
- Still gating, in the order the counters put them: `dpu-plan` 2528 (no note printed, so the answering site is not the two that
  `92908704` instrumented), then `bad 8` (producer verdict 0) six closes in four minutes, each costing the 5 s cool-down.
- ABL: `slot-successful:a no` + `retry-count 0` parked the board in fastboot and closed the RAM-image door (every
  `fastboot boot` read Load Error, as documented 2026-12-06). Wrote the ESP with `esp-write-round.ps1 -ViaFastboot -FromAbl`,
  which re-armed retry to 6. `-FromAbl` skips the pre marker, so the cross-boot read-back is still owed for ul221.

## 2026-12-11 01:3x the maintenance shell needs three and a half minutes, and slot A still owes its successful bit
- Second boot on `ul221-directflip` is clean too (login window, `hits 54 -> 55`, `copies=0`, `cursor_forced=0`), and the board
  answers `123456` at the login window, so the daily line is now two boots deep with no park.
- A debt with a cost: `slot-successful:a no` while `slot-retry-count:a` fell 6 -> 5, so macOS spends one retry a boot and ABL
  parks in fastboot at zero. Every `fastboot flash esp` re-arms it to 6, which is why the ESP round masked it; the un-run
  acceptance item "a plain restart self-heals" needs `slot-success-crc` to have run.
- `tooling/persist/maint-session.py` now waits 420 s for the maintenance shell (was 180, `PIANO_MAINT_SHELL_WAIT` to shorten):
  `fastboot boot` was issued 01:22:14 and port 2323 answered at 01:24:47 on this unit, so the old wait gave up while the shell
  was still coming up - that is the `maint-session exit=3` that ul216 also hit, not a broken image.
- To grade when the retry budget is spent: ABL refuses every `fastboot boot` with Load Error (docs 2026-12-06), so a round that
  has the door open writes with `esp-write-round.ps1 -ViaFastboot -FromAbl` (erase + flash the span, and the flash re-arms
  retry to 6). `-FromAbl` skips the pre marker, which is why ul221 still owes the cross-boot read-back.
- Not yet explained: the maintenance image's `piano-maint fastboot` left the board in macOS rather than ABL, so `maint-exit`
  stopped at "not back in ABL fastboot" after 120 s. Reproduce before leaning on it.

## 2026-12-11 02:1x ul222 is quiet, the pre marker crossed a boot, and the direct base still takes almost nothing
- `ul222-quietconsole.img` (`3dfae6e2...`) = ul221 with `piano-union-trace=1` dropped, written 01:53:17 through the fastboot door, `live args: MATCH`, and its build record copied back beside the image so the touch-flip gate reads the set instead of refusing it.
- First graded cross-boot Data read-back on this line: `ul222-pre.txt` written 01:53:07 (`5858ce23...`), same md5 read at 01:55:15. Two boots of ul221 before it, plus this one, all reached the login window and then the desktop.
- The quiet console says nothing about the refusals: 0 union trace lines, and no swap-shape, crossbar, RGB-scaler, closed or still-closed note, while `dpu-plan` sat at 14 and `dpu-off` at 3,573 with `hits` 3 and `fallbacks` 3,886. The route has not been closed on this boot (`toBoot` 8, no hold), so `dpu-off` is the state test in front of `requestDirect()` or the display not asking at all - `fallbacks` against `hits` says it is barely asking.
- Content animation without a hand on the glass (`caffeinate -u -t 30`, then `kill -9 Dock`): 11 offers, 11 flips, 0 copies, 0 GPU-presenter frames, `hits` unmoved, `PianoA830 GPU SLP submitted=0` through the window. The panel runs 120 Hz live and the DPU flipped 1,712 times in one idle 60 s window, so frames that arrive are zero-copy; the shortage is in how often WindowServer hands one over, with 105 fence waits of 3 ms or more logged by `NativeGopDisplay: late boost`.
- Bookkeeping correction: the retry budget falls one per macOS boot (6-5-4-3) and `erase esp` + `flash esp` does *not* refill it (post 4 this round); the refill seen on ul221 was `--set-active=a`. `slot-rearm.ps1` is running for `slot-success-crc` with the 420 s maintenance shell wait.
- Full write-up: `docs/results-2026-12-11-a-quiet-console-still-names-no-plan-refusal-and-the-marker-crossed-a-boot-for-the-first-time.md`.

## 2026-12-11 02:3x slot A is marked successful, a plain restart self-heals into a GUI session, and the maintenance host was the fault all along
- `slot-rearm.ps1` hard-coded `PIANO_MAINT_HOST = 192.168.88.2` (the reference machine) while this unit's prepared image bakes 10.80.216.86, so `maint-session` spent its whole wait on an address that never belonged to this board: that, not the 180 s shell timeout, is the `exit=3` that ul216/ul221/ul222 all hit. Fixed in 56be44b0 to read `identity.device_ip` from `out/persistent/maint/prepared.json` the way `esp-write-round.ps1` already does.
- With the live maintenance shell attached (`maint-attach`), `slot-success-crc` wrote bit 54 of `boot_a` in both GPT copies after backing up both, `sgdisk -v` clean, read-back equal to the computed table. `slot-successful:a` now reads **yes** with `slot-retry-count:a 3`.
- Reproduced the odd exit: `piano-maint fastboot` from the maintenance image brought the board back into **macOS** (boot 02:18:12), not ABL fastboot, so `maint-exit` stopped at not back in ABL fastboot for the second time.
- First graded self-heal: `/sbin/shutdown -r now` from ssh, nothing touched by hand, macOS again 3.5 min later, and this time the session is there without a password - `/dev/console` owned by uid 501, WindowServer 158, loginwindow 161, Dock 1162, Finder 1189, Safari 1155, chronod 1244, no SecurityAgent. The auto-login line holds through a restart.
- The `check` step then stopped the session on real bookkeeping: `out/persistent/installed.json` still names `ul220-directreopen.img` (28bc62fc), because the `-ViaFastboot` write path never publishes the ledger, and `check` requires the ledger to agree with the ESP it just read (3dfae6e2). Owed: publish the ledger from the round that writes through fastboot, or run one ESP write through `esp-final`.
- On the panel, ul222's counters say the display asks and the DPU answers off: `fallbacks` 1,207 against `dpu-off` 1,162, `hits` 6, no console note, and the reason is invisible by design - `note()` truncates at 480 bytes and the `state` word sits past that in `summary()`'s line. ul223 names the Off term per call and prints `direct: asks N, off cfg/state/smmu/closed ...` on its own short line.

## 2026-12-11 02:4x ul223 names the off term: 1,878 asks, 197 closed-route refusals, state ready and SMMU on - and the retry count stopped bleeding
- `ul223-offterms.img` (`ca2fb08b...`, kc `kc-ul223.bin` `fe44a4a8...`) built with `~/Codex/ul223-kext.sh` + `ul223-kc.sh` + `ul223-esp.sh`, host tests green, written 02:31 and booted with `live args: MATCH`.
- First `PianoDpu: direct:` line: `asks 1878, off cfg 0 state 0 smmu 0 closed 197 (state ready, smmu 1, failed 0, holds 0)`. The DPU answers almost everything; the 197 are the two `bad 8` holds and their 5 s cool-downs, both visible in the same capture. The frame shortage is on the producer side, with `copies=0` and flips at 15-27/s.
- `slot-retry-count:a` stayed 3 across the ul223 write and boot with `slot-successful:a yes`: the successful bit holds, so the park that closed every round this week is gone. Second reproduction of `piano-maint fastboot` landing in macOS instead of ABL.
- Ledger gap closed: the fastboot ESP path never published `out/persistent/installed.json`, which is what stopped `maint-session check` at 02:14 (ledger on ul220, panel on ul222). `tooling/k273/publish-esp-ledger.py` publishes it from the build record after hashing the image; `esp-write-round.ps1` calls it, and it is byte-safe on a non-UTF-8 locale (the first Windows run died in `read_text()` under gbk).
- Full write-up: `docs/results-2026-12-11-the-direct-route-answers-off-197-times-and-takes-the-base-the-rest.md`.

## 2026-12-11 03:1x the producer verdict stops closing the direct route: hits 2 -> 505, off 1082 -> 48, latch mean 3866 -> 1046 us
- `ul224-keeprace.img` (`b4a5c039...`, kc `kc-ul224.bin` `905b4e5c...`) built from `ce51d2a3` with `~/Codex/ul220-kext.sh` (host tests all passed) + `ul224-kc.sh` + `ul224-esp.sh`, written 03:03:51 through the fastboot door, retried 3 and successful yes on both sides of the write.
- `requestDirect()` keeps a latched base whose backing and seed are still ours when the producer verdict reads 0 after the flush (`directProducerRaces`), instead of holding; four of those used to close the route for the rest of the boot, which is what put a 120 Hz panel on the boot path. Two minutes after boot the same counters read `asks 1439, off cfg 0 state 0 smmu 0 closed 48 (state ready, smmu 1, failed 0, holds 0, kept producer races 124)` with `hits` 505 against `fallbacks` 676, and 103 flips in the last 60 s.
- Still two closes in that boot, both `a shadow handoff that did not latch` (`DpuFlip.h:1474`), each costing the 5000 ms cool-down: that is where the remaining `closed 48` lives, and it is the next thing to grade with its own evidence.
- Bookkeeping: `esp-write-round.ps1` was passing the image, not the build record, to `publish-esp-ledger.py`, so the ledger stayed on the previous ESP; fixed in `97eea945` and `installed.json` now names ul224.
- Cold legs `ul224-cold1..3` (`-Mode console`) are running in a chain in `logs/ul224-cold-chain.log`, each one a marker write, a console `reset`, and a read-back.
- Full write-up: `docs/results-2026-12-11-the-producer-verdict-no-longer-closes-the-direct-route-and-the-direct-hits-go-from-2-to-505.md`.

## 2026-12-11 04:2x three cold legs pass, two Android<->macOS rounds are graded, and the 13 frames/s has a stack behind it
- Cold trio on ul224 in `logs/ul224-cold-chain.log`: `ul224-cold1/2/3` all PASS - a marker written on the desktop, a console `reset` (the boot itself calls it `reset-reason: previous boot invalid (unknown reset cause)`), the board back on its own with the marker md5 identical and the boot epoch advanced (1796929834->857, 1796930080->105, 1796930328->360) into a logged-in session. That grades the cold-boot triple, three more cross-boot read-backs, and the hard-reset self-heal as defined here (a hard reset with no userspace teardown).
- Two Android<->macOS rounds on this install set, all four legs `target check exit code 0 PASS`: macOS -> Android (boot_a stock `7c444a2d`, adb marker `50090765...` on /data) -> macOS (boot_a selector `a3dd49b0`, `ul224-sw0.txt` read back byte-identical) -> Android (`ul224-sw1-android` intact, `88ae739b...` written) -> macOS (`ul224-sw2-macos.txt` intact `fa09c4ad...`, `markers-checked=1 mismatches=0`). The ESP and userdata were never touched; boot_a is back to the selector, so the board boots macOS by default as before.
- The cadence question now has a stack: `sample WindowServer 6 2 -file ...` during a running WebKit animation (the file must be passed with `-file`; a bare path is a usage error, which is why the first attempt wrote nothing) gives `CA::OGL::ImagingNode::render`, `CA::OGL::render_layers`, `CA::OGL::LayerNode::apply` as the heaviest leaves - CoreAnimation's software renderer on about one core, matching `gpu presenter offered=0 gpu_frames=0`. The console says why that is allowed: `PianoA830: Metal accelerator AGXAccelerator on NativeAdrenoGpu (MetalPluginName NativeAdrenoMetal, CGL publication off (piano-gpu-gl=0))`, and `machdep.piano_adreno_display_lease: 0` with every term at 0, so the zero-copy GPU-to-display lease has never proved either. Capture: `logs/ws-samples/ws-anim2.txt`.
- Two instrument traps found the same way: Safari opened with `-g` never animates (WebKit throttles `requestAnimationFrame` in a background window, so the sampler would have profiled an idle WindowServer), and `ps %cpu` is a lifetime average, which is why the WebContent process read 0.0 % while its window was moving.
- Tooling fixed and pushed: the console sender gave up on COM5 at 30 s while the resident capture releases it only between 20-30 s read segments, and `switch-round` ignored its exit code - so ul224's first Android leg typed nothing at all and still reported "did not reach ABL fastboot" (`40db53f1`); the retry passed first time. Also `9a0e78e6` (grade `piano-halt: console-restart` as the reset it is, checked against all three real trigger files) and `c338c509` (a cold round refuses to trigger until its own capture owns the port).
- Full write-ups: `docs/results-2026-12-11-the-producer-verdict-no-longer-closes-the-direct-route-and-the-direct-hits-go-from-2-to-505.md` and `docs/results-2026-12-11-a-light-page-holds-13-flips-a-second-with-windowserver-on-one-core-and-the-net-went-silent-at-15-min.md`.

## 2026-12-11 05:4x the compositor is Metal after all, the copied frames are the cost, and the lease proof is not the term
- Full write-up: `docs/results-2026-12-11-the-compositor-is-metal-the-frames-are-lost-to-copies-and-the-lease-proof-toggle-changes-nothing.md`. Three readings from one boot, no rebuild: the sample's tree reaches `CompositorMetal::CompositeLayersToDestination`, so the software-compositor reading in `TASK.md` is wrong and the `CA::OGL::render` weight is the display render rasterising on CPU inside an accelerated compositor; over three 25 s animation stages the panel took 30-44 frames/s of which about 85 % were copied, and `dpu-fence` tracked the copies while `machdep.piano_adreno_display_lease=1` moved the lease term from 239 to 6 and the frame rate not at all; boot-wide `dpu-fence` is 11,954 against 1,452 maps, which puts the refusal at `package/PianoDpu/DpuFlip.h:1702` and not at the post-flush producer verdict.
- The instrument to distrust: `st.copyUs += r.copyUs ? r.copyUs : 39000` (`DpuFlip.h:1117`, `:1159`), so the log line's "copies at 31495 us mean" and "CPU time saved" are part assumed. New tooling: `tooling/native/assets/anim-page.html` (the animation used for the stages, and the page a damage probe would reuse).
- Also graded this morning, separate lane: the alpha/backdrop/sprite family reaches the panel (glass03, all 12), group alpha is exact at 204 for .8 where 2026-12-06 read nothing, and mask-image is not applied at all. Committed as `2ba3c493`.
- Next: name which of `NativeAdrenoDisplayLease::effective()`'s four conditions refuses a flip, once per kind, on a live desktop; then choose between re-acquiring for the request in front of the flip and comparing the request's own producer to the current fence. Board left as it was: proof back at 0, no image changed, ESP and userdata untouched.

## 2026-12-11 06:1x the panel's own record: 8.5 new surfaces a second, and 67 ms of every 83 is spent before the flip is asked for
- Full write-up: `docs/results-2026-12-11-the-panel-takes-a-new-surface-8-5-times-a-second-and-two-thirds-of-every-frame-is-spent-before-the-flip-is-asked-for.md`. What unblocked it: `piano-frametime`'s Makefile pinned `SDK = macosx27.3`, this Xcode (27.2 / 27B52) has 27.2, so `make` failed and left a December 3 product in `out/` - a binary older than the DPU flip ring, which is the whole reason the probe had been answering `capture invalid` with no panel line. The default is now `macosx27.3` when present and `macosx` otherwise.
- Quiet 60 s: `machdep.piano_dpu_flip_ring` total unmoved at 20993 - the idle desktop never touches the panel. 60 s of a Metal frame source: **474 new surfaces, 7.896 Hz, p50 83.336 ms, 0 off-grid**, and `cadence 57` puts `arrive p50 67171 us` against `work p50 10500` (clean 8500, latch 7000). The panel is exact; the frames are not arriving.
- Two morning readings retired: the presentation is lossless, not copied (`flips=24584 lossless=21519 copies=4` - a lease or `dpu-fence` refusal is a refusal of the direct route, not a copy), and the GPU climbs when asked (`mhz=734` mid-window, `mhz=160` idle).
- The lease A/B with the new `cur-` terms, 60 s a stage, same source: drain `+640 hits / +644 ring-not-drained`; owner `+828 hits / 0 lease refusals / +2717 acquired / +4071 cur-retiring`. Requests reaching the DPU per 60 s: 1944 drain, 1414 owner. The owner proof wins the offer and loses the frame when the client asks to write into the leased surface (`NativeAdrenoVm.cpp:833`, `:1173` answer `kIOReturnBusy`), so churn costs frames.
- Unexplained, both measured twice: the client display link fires 30.5 times a second on a 120 Hz panel, and every submitted frame returns `presentedTime` 0 (`zero_presented_time: 1828` of 1828). Mid-window WindowServer is at 1.9 % of a core while presenting 8.5/s, so the 67 ms is a wait, not CPU starvation; on a quiet desktop Finder holds 98.8 % of a core and logs nothing in 20 s.
- Blocked on an instrument, not on the tablet: `/private/var/piano-bin` holds six names, so `sample` writes nothing - the two stack attempts this morning produced empty files. Next round starts by putting `sample`/`spindump` on the Data volume.
- Board left as found: proof back at 0, no image written, ESP and userdata untouched. Probe binaries on the board: `/Users/Shared/piano-frametime` (the ring build).

## 2026-12-11 06:2x the driver answers for 35 us of the 83, and the tick we stop while nothing moves is the next suspect
- Full write-up: `docs/results-2026-12-11-nothing-in-the-driver-is-late-so-the-30-hz-the-clients-see-is-the-tick-we-stop-when-nothing-moves.md`. Three things it settles: `sample` does run on this board as root (the 06:1x entry's claim was wrong and is corrected there); the periodic `NativeGopDisplay` report shows `swaps from submit to programmed mean 35 us`, `0 copy wakeups over 20 ms`, `0 VBL ticks over 20 ms late` and no fence-wait line at all in those windows, so the 67 ms is not in this driver; and a 12 s sample of WindowServer caught `com.apple.coreanimation.display.primary` in `mach_msg2_trap` for 1858 of 1861 samples with `vsync_callback` executing three times in twelve seconds, once behind the same mutex as `-[NBCommandBuffer waitUntilScheduled]`.
- The candidate in our own code: `unsigned vbl = fDamageMode ? 2 : 1` (`NativeGopDisplay.cpp:1701`) arms `fVblIdleStop` by default, and the tick then cancels itself and disarms the vsync source while the queue is idle (`:2669`) - the report line says so: `stops while nothing moves (native-gop-display-vbl=2)`. A client display link paced by a vsync stream that halts between frames is the shape of the 30.5 Hz both probe stages measured on a 120 Hz panel.
- `ul228-vblrun` (`917051ae1faa161c`) is the one-word A/B: same base `ul206-net188`, same `kc-ul227.bin`, same kexts, `--arg native-gop-display-vbl=1` (keeps the dark-panel stop, drops the idle stop). Written 06:21 `-ViaFastboot` with no hand on the tablet: `live args: MATCH`, marker `9a075715432a106e` read back, panel live 120 Hz on every timing word, `q.png` from a flip, ledger published `ul227-fencewhy.img -> ul228-vblrun.img`, slot a retry 5.
- Grading it on two numbers only, against 30.5 Hz and 7.896 Hz from this morning: the frame source's display-link cadence, and the panel's new-surface cadence.

## 2026-12-11 06:3x the tick really was the 30 Hz cap, and freeing it collapses presentation to 3 surfaces a second (results file: docs/results-2026-12-11-the-stopped-tick-really-was-the-30-hz-cap-and-freeing-it-collapses-presentation-to-three-a-second.md)
- Scored as pre-registered, same kernel/kexts/base, one word `native-gop-display-vbl=1`: the client display link goes 30.5 -> **119.93 Hz** (7197 callbacks, 7196 frames in 60 s), so the idle-stopped tick is confirmed as the cap; and the panel goes 7.896 -> **2.974 Hz** new surfaces (p50 241.671 ms, max 4133 ms), with `flips` and `clean: shown` not moving at all (2184 -> 2184) across a 35 s window holding a 30 s frame source. Composed frames stop becoming presentations.
- So `fVblIdleStop` is not a switch to flip: the tick and the present path are coupled through `gopcompose::vblIdleStops(...)` (`NativeGopDisplay.cpp:3114`) and the damage logic. The missing frames live in that coupling, and the two endpoints to watch are the client cadence (120 wanted) and `clean: shown` (must climb with it).
- Both flashes unattended, no hand on the tablet: ul228-vblrun written 06:21 (`live args: MATCH`, marker `9a075715432a106e`, panel live 120 Hz), then **restored** to `ul227-fencewhy` (`210b9d4275cbc29e`) at 06:28 for the same grade (`live args: MATCH`, `q.png` 8.7 MB off a flip). `installed.json` names ul227-fencewhy again.

## 2026-12-11 07:1x the tail past 1024 bytes is decoration, and that voids two of today's A/Bs
- 43 of the 56 ADT-tail words of the image now installed reach no driver: `kern.bootargs` stops at 1016 bytes and the absent words are a contiguous suffix (`piano-dpu=2`, `piano-dpu-flip=4`, `native-gop-display-flip-lossless=1`, `piano-touch-flip=2`, `piano-audio=9`, `native-gop-display-hz=120` - all values the drivers already default to, which is why nothing failed). `ul229-defer0`'s `native-gop-display-defer=0` and `ul228-vblrun`'s `native-gop-display-vbl=1` were both in that suffix, so today's two boot-argument A/Bs graded an image against itself; `docs/results-2026-12-11-the-stopped-tick-...` is void for that reason, not for its numbers. Full write-up: `docs/results-2026-12-11-the-boot-argument-tail-past-byte-1024-reaches-no-driver-and-forty-two-recorded-words-have-been-living-in-it.md`.
- Gate fixed and pushed: `tooling/k273/live-args-match.py` grades the record's whole tail against the live arguments, prints `TRUNCATED` with every word that reached no driver, and exits 3 when a word in the record's own `arg_edits.add` is missing. Verified on both records of this boot (ul229 exits 3, ul227 exits 0).
- What the 25 ms is, from the driver's own counters on the installed set (not from an argument): one 10 s period = 219 swaps, programmed in 1.8-4.2 ms, then held a mean of 25.4 ms before completion because defer=2 waits for the copy serial, in a period with `0 copies mean 0 us` and 3472 flips against 3 copies. The app's display link reads 22.18 Hz, i.e. the completion rate; `m120-throughput.md:167`'s page rule pays it twice. Write-up: `docs/results-2026-12-11-the-present-round-trip-is-45-ms-and-25-of-those-milliseconds-are-a-swap-waiting-for-a-copy-thread-that-never-copies.md`.
- Console over ssh works (`log show --predicate "sender == \"NativeGopDisplay\""`), so a round no longer needs COM5 to read driver reports. The resident capture has been stuck since 06:37 (`logs/usb-console/resident/com-1211-0637.log`, 0 bytes) and needs restarting before the next round that wants serial.
- Board left on `ul229-defer0` (`ea921a45…`), which is the installed set with a different seed and one inert word; `installed.json` names it. Restoring `ul227-fencewhy` is the next write.

## 2026-12-11 07:2x the present is 10 ms of map + 6.5 ms of latch + 4 ms of fence, and the map is redone on every flip
- The probe was extended to print the ring's `workUs` (`tooling/native/piano-frametime`, host tests pass, `82ad9da2`), built on the Mac, and run from `/Users/Shared/piano-frametime-work`: `work mean/p50/p95/max 10.026/10.325/11.353/12.114 ms` per flip, 860 flips, every latch woken by vsync (`work_irqs` 860), latch mean 6.496 ms, link 22.36 Hz (p50 57.248 ms), 3 backing surfaces in the run.
- The clean is exonerated (`machdep.piano_dpu_clean_skip` is 1, which history measured at 0.95 us per shown flip), and the driver's report reads `surface maps: 0 prepared read-only` - so the 10 ms is re-mapping the same three client surfaces, 860 times. Fix: reuse the mapping per surface; graded on `work_ms` p50 and the link cadence.
- `log show --predicate "sender == \"NativeGopDisplay\""` over ssh is the working console reader; the resident COM5 capture has been stuck at 0 bytes since 06:37 and still needs a restart.
- Board: `ul227-fencewhy` (`210b9d42…`), restored at 07:08 with `live args: MATCH` under the new gate, `installed.json` republished, marker `e7af074fd1b4690e` read back.

## 2026-12-11 07:5x the 10 ms has a per-page cost in it: one posted TLB store per page, and the clip verdict was read off the wrong sysctl
- The morning's "the ADT tail reaches no driver" is corrected: `kern.bootargs` is clipped at 1024 by design, `kern.piano_bootargs` (1895 bytes on this boot) carries all 42 beyond-clip words, and `piano-dpu-snapshot=1` plus `native-gop-display-120=1` - both tail words - visibly took effect. Full write-up with the reproduce commands: `docs/results-2026-12-11-the-words-beyond-the-legacy-clip-do-reach-the-kexts-and-yesterdays-verdict-read-the-wrong-sysctl.md`. The gate (`live-args-match.py` + `esp-write-round.ps1`) now grades the merged line; the ul228/ul229 A/Bs are no longer void, though both pairs deserve a re-run.
- The only per-page cost in the flip path is the invalidation: `smmu::invalidateLeaves` writes one 64-bit command per page, so a 6672-page window pays ~6672 posted stores, which is the same order as the measured `work p50 10.325 ms`. `piano-dpu-tlbi` (default bank-wide, `=0` per-page) replaces it with one `TLBIALL` for a window of 64 pages or more, and the map now times its three terms apart (`clean: map-us pte/walk/tlbi`, `direct-us wire/check`) so the next round reads the split off `machdep.piano_dpu_snapshot`.
- Two process holes, both closed on the round scripts rather than in the shared builder: `ul220-kext.sh` reported `rc=0` after a red `dpu_flip_host` and staged ul231's ESP out of ul230's objects (DpuFlip.o still stamped 07:22), so `~/Codex/ul231-kext.sh` deletes DpuFlip.o first and refuses to continue unless the fresh object carries the new note; and `git checkout main` on `mac-lan:~/Codex/tip-main` lands on a 2221-commit-old local branch, not the fork - the build tree is a detached `fork/main`, and the two `firmware/diagnostic/*.patch` edits that branch holds are copied to `~/Codex/diag-backup-1211/`.
- Board: `ul227-fencewhy` still installed and ssh-live; ul231-tlbi builds now.

## 2026-12-11 08:2x ul231-tlbi on the tablet: a map is 1.04 ms, an invalidation is 8.7 us, and 9.8 ms of a flip is the pixel clean
- Wrote `ul231-tlbi` unattended (marker read back, `live args: MATCH` with the merged line at 1895 chars, ledger published), ran 90 s of `piano-frametime`, and the new counters answered in one round: `map-us pte 172 us / walk 1.7 us / tlbi 8.7 us` per map, `direct-us wire 1.04 ms` per map, `direct-us check 9.8 ms` per direct flip. Panel new-surface 9.554 to 10.299 Hz; ring `work p50` 10.325 to 10.346 ms - so the bank-wide TLBI is kept because it is strictly fewer stores, but the milliseconds live in `KernelHw::surfaceDirectClean` (`DpuFlip.cpp:581-592`: 6672 `pmap_cache_attributes()` calls per flip, then the whole-frame clean, then a barrier). Numbers and the next two steps: `docs/results-2026-12-11-a-direct-flip-spends-9-8-ms-in-the-pixel-clean-and-9-us-in-the-invalidation.md`.
- Half of the shown flips (1105 of 2111) still return to the boot framebuffer, which is the other half of why the panel only sees ~10 new surfaces a second.
- Two process fixes worth keeping: a round needs the `.json` record next to the `.img` (the touch-flip gate refuses without it, FAIL-0c), and the snapshot gained a line, so `esp-write-round.ps1` reads `head -45` - at 30 the clean section was cut and every number in it invisible.
- Board: `ul231-tlbi.img` (`34f75773...`) installed, desktop up, `installed.json` names it. Nothing waits on a hand.

## 2026-12-11 08:3x the 10 ms is the pixel clean, measured: 10.5 ms of DC CVAP against a 1.0 ms wire and an 8 us invalidation
- `ul232-attronce` on the tablet (marker read back, `live args: MATCH`, ledger published) and one 90 s probe: per direct flip the wire is 1.01 ms, the attribute proof 299 us per wiring, the fence 2.4 us, and `direct-us clean` 10.5 ms. Panel 10.527 Hz, work p50 10.339 ms. Numbers, and the reason once-per-wiring caching cannot pay while every frame is a new IOSurface: `docs/results-2026-12-11-the-pixel-clean-of-a-direct-flip-is-the-whole-10-ms-and-the-attributes-were-proved-once-per-wiring-anyway.md`.
- Next round is an argument only, same binary: `--arg piano-dpu-direct-clean=0` (the knob and the split timers are already installed), graded on `direct-us clean`, `work_ms` p50, panel Hz, `gop-shot` pixels and the fault/underrun counters.
- This boot parked at the login panel and it was not autologin: `WindowServer-2026-12-11-081651.ips` is an EXC_BAD_ACCESS at 51 s in `tu_cs_alloc` under `CmdPushDescriptorSetKHR` in the metal2vulkan recorder, and the seed has no SecurityAgent, so a parked loginwindow has no unattended way in. `autoLoginUser=piano` plus `kcpassword` are right (`dscl -authonly piano 123456` = 0) and `shutdown -r now` recovered to a logged-in desktop by itself. The bridge crash is now its own daily-blocker item.
- `sysadminctl -autologin set` answers `SACSetAutoLoginPassword error:22` on this build, so the plist route is the one that works here.

## 2026-12-11 09:4x the 10 ms had two accounts: the epoch's opening clean was the 10 ms, and the panel is at 14.259 Hz now

- `ul234-initverify` (`266e39dc12d83dc2...`, kc `kc-ul234.bin` `514ff73694e0b108`, `DpuFlip.o` `fc68accfb21fabf5`) written unattended
  at 09:18: pre marker `3c8339a0a0f00461...` read back, `live args: MATCH` with the merged line at 1895 chars, boot_b untouched,
  ledger published (`logs/ul234-flash.log`). No new word on the tail: `piano-dpu-clean-init` defaults to the new path, and `=0` or
  `machdep.piano_dpu_clean_skip=0` reproduces the old boot.
- Why three rounds chased the wrong term: the probe's `flip-thread work` is fed only at `DpuFlip.h:1166`, the mapped zero-copy path,
  while `direct-us wire/attr/clean` belong to `flipDirect`. Turning the direct clean off could not move that histogram, so
  `docs/results-2026-12-11-the-pixel-clean-of-a-direct-flip-is-the-whole-10-ms-...` is superseded - its measurements stand, its
  attribution did not.
- The change: `CleanEpoch::prepare` takes `verifyFirst`, and an epoch whose pages are all write-combined opens on the proof alone
  (counted as `clean: ... verified N`); a window that does not prove out still takes the whole-backing clean, then the subrange
  clean. The three rigs that grade the clean-first path pass `verifyFirst=false`; the slice rig now expects the proof;
  `dpu_flip_host` gained `testEpochOpensOnTheProof`. All PianoDpu host tests green on the mac.
- Graded on the tablet, same 90 s probe and load: panel `14.259 Hz` (1284 flips, 0 lost) against `ul232` 10.527 and `ul233` 10.348;
  interval p50/p95/p99/max `75.003/91.668/100.002/158.335 ms` against `75.001/191.666/408.340/825.012`; `clean: pixel-us` did not
  move during the run; `init 0 verified 416 skip 1478`; the summary reads `0 cleans` and `1442 ms of flip work`.
- Pixels checked rather than assumed: `/Users/Shared/v234.png` after the probe shows the desktop, Dock, Finder, Safari tabs and the
  calendar plate with no ghosting, and the boot reported no fault, no underrun, `failed 0 alias-failed 0 without 0`.
- Next, in order: gate `surfaceDirectClean`'s pixel pass on the per-wiring proof (7.3 ms per wiring against 228 us of proof); then
  `presentedTime` (the HOLD experiment `3fcf74f4`), the `tu_cs_alloc` WindowServer crash that parks a boot at the login panel, and
  the hand list (both touch axes and the touchpad, pointer cadence, audio, full-screen video).


## Late morning of 2026-12-11: the proofs carry both cleans, and the axis record was the wrong line's

- What landed. `flipDirect` takes its whole-frame clean from the per-wiring proof (`DpuFlip.h:1798` onward, `DirectProof` at
  `DpuFlip.h:375`, counted as `direct: ... clean skipped N`), and `NativeGopDisplay`'s swap rule became the writable
  `machdep.native_gop_display_defer` because that driver reads `PE_parse_boot_argn` and never saw a tail word (which is what
  made `ul235` inert). All PianoDpu host rigs green, including `testDirectProofSparesThePixels`.
- Graded in one boot with the new median rule: installed (`direct_prove=1 defer=2`) 28.20 Hz at the display link and 26.90 Hz
  shown at the glass; both off 27.59 Hz and 21.49 Hz. The panel moved 25 %, the client link did not, so the pace is upstream.
- Cadence measurement protocol: `daily-checks.ps1` repeats the cadence leg and grades the median of the runs, and calls out a
  spread above a quarter of the median; `E:\project\ab-cadence.ps1` does the same around runtime knobs, which is how the GPU
  arms are being graded.
- Availability bug found by the round itself: with `slot-retry-count:a: 0` the maintenance image answers `Load Error`, and
  `esp-write-round.ps1` opened the door only after the write. Fixed; the next round booted the maintenance image with the
  budget back at 7.
- Touch axis, hand-verified on `ul237-flip0` and recorded in `logs/touch-axis-ul237-flip0.json`. The reason the reversed Y
  shipped four times is now concrete: the gate compared against a verdict taken on the v13.1 line, whose panel Y base differs
  from this native line.
- Next, in order: the GPU frequency/fence arms above and whichever default they justify; then the touch list to the iPadOS
  bar (gestures into apps, the freeze path, palm rejection, press-to-pixel latency); then the 4K HDR colour path, whose first
  step is a baseline while the clip plays with the DSPP state read beside it.

## 2026-12-11 12:0x the display link runs at 119.8 Hz when the desktop leaves itself alone

- Full write-up: `docs/results-2026-12-11-the-display-link-runs-at-119-8-hz-once-the-desktop-stops-re-laying-itself-out-and-the-gpu-arms-buy-nothing.md`. Three things it settles: the morning's 26.9 Hz was the desktop recomposing, not a driver pace (a quiet desktop reads 119.6-119.8 Hz on the link while the panel itself never left 121 Hz); the three GPU arms graded with the same-boot median all tie or lose (`logs/gpu-ab.log`), and `piano_cpufreq_skin_policy=0` buys 9%, so GPU clocks, the fence and the skin envelope stay as shipped; and the recomposition has a name - `sample` puts 44/44 Finder samples in a Dock-datagram callback relaying out the icon view, whose `CryptexApplicationsNode` lookup fails with ENOENT on `/System/Volumes/Data/System/Volumes` at ~62/s, 23 of the 44 samples inside the error path's own `PaddedBacktrace` + regex parsing. A real Mac has the same ENOENT, so the retry is the anomaly.
- Changed: cross-boot markers moved from `/Users/piano/Desktop` to `/Users/piano/Piano-marks` in the ten round scripts and `hard-reset-writer.sh` (each write `mkdir -p` first). The board's 285 desktop files were archived to `logs/desktop-board-20261211/desktop-20261211.tar` and moved off the icon view.
- Corrected: `irq_storm=1` in `machdep.piano_touch_native` is the `piano-touch-irq-storm` switch (`PianoTouch.cpp:2109` prints `gArgs.irqStorm`), not a fault bit - the earlier "irq_storm=1 with irq_events=0" reading meant nothing. Touch this boot decoded zero frames, which needs the boot log.
- Next, in order: measure `shown` during Bilibili fullscreen playback and the fullscreen transition on this healthy boot (that is the lag the owner feels); then the widget host (`pgrep -x WidgetRenderer` is 0 while `NotificationCenter` 1292 runs, same subsystem as the 11-29 cross-fade loop, and the owner's blank calendar/weather and invisible white controls); then touch from the boot log.
- Tools on the board worth remembering: `/usr/bin/sample`, `/usr/bin/fs_usage` (pid is positional), `/bin/ps -M <pid>` for per-thread CPU. No `spindump`.

## 13:44 the three cold boots are on the record and the tablet is on HyperOS

m1211c3 passed, so cold boots 3/3 are complete on ul237 (m1211c1 clean, m1211c2 PARK + self-recovered, m1211c3 clean); the opt-0 PARK
rate is 1 in 3 and its root cause is still open. Then the tablet was switched back to Android with the PC-side boot_a leg and passed:
HyperOS OS3.0.309.0.WPYCNXM on slot _a in 23 s, and the Android marker written at 03:53 read back intact through the macOS detour, the
four ESP writes and the three cold boots (logs/switch-rounds/1211-134323-to-android-ul237-sw1-android.md). Nothing on the macOS side was
removed - boot_a holds the stock Android image, the ESP still carries ul237-flip0, and -To macos puts the ul145 selector boot_a back.
Still open from before the switch: mask-image on the installed line (blocked on a gop-shot that only sees the boot framebuffer), the
100 ms gap in the fullscreen transition, the widget content host, and the Finder relayout.

## 02:50 the PARK that was never a park

Corrects the note above and the one before it: the opt-0 line is what launchd prints for every orderly restart, and this
board's console loses its USB function before PSCI SYSTEM_RESET, so PE_halt_restart can never reach it. All three 2026-12-11
cold boots (m1211c1 13:06, m1211c2 13:12, m1211c3 13:33) show CLOSED COM5, port-missing, then a fresh boot banner ~20 s later;
the genuine park (ul113acc-cold1) kept COM5 open all night and printed 14k lines behind the same opt-0 line. So the PARK rate
of 1 in 3 - and the 1 in 2 before it - was the harness, and the launchd opt-0 root cause is off the list.
Changed: tooling/native/restart-evidence.ps1 reads the capture's own port-loss and next-boot markers positionally after the
ask (states RESETTING and RESTARTED, under RESET/BITTEN/CONSOLE-RESET), and cold-boot-round.ps1 measures the capture in bytes
for the park wait instead of counting lines out of a 3000-line window that a replayed boot log saturates. Both test rigs are
green, including fixtures quoted from the real captures; write-up in
docs/results-2026-12-12-the-opt-0-line-is-not-a-park-the-console-dies-before-psci-system-reset.md.
Consequence for acceptance: m1211c2 never did its read-back because the round ended on the false park, so the three cold boots
on ul237 are two graded clean plus one restart that was mislabelled. Re-running three cold rounds with the fixed grader is the
next leg; then mask-image, the 100 ms fullscreen gap, the widget content host, and the Finder relayout.

## 03:15 the primitives are cleared, the cold doors are four deep, and the widget answer is subtler

Restart grader: the opt-0 PARK was a harness artefact (the CDC-ACM console dies before PSCI SYSTEM_RESET, so PE_halt_restart
can never reach it); states RESETTING/RESTARTED added, park wait measured in bytes, real captures re-graded, both rigs green
(60f884ae, docs/results-2026-12-12-the-opt-0-line-is-not-a-park-...). The shell door was typing /sbin/shutdown at the kernel
monitor on COM5; it uses the user-pipe root shell now (c444f36c) and passed as m1212c4. Cold rounds tonight: c1 shutdown,
c2 detached, c4 shell, c5 shutdown all PASS with read-back; c3 died on that broken door.

Shot path: a settled page hands the panel back to the boot framebuffer, which is why every ladder leg reported unreadable.
Pages now keep painting (#live) and the legs mark the machine user-active and retry to source=flip, with exit 4 when the
panel was never live (f49aab3b, e8a5107d). Result: all 15 ink primitives and all 12 bilibili control mechanisms reach the
panel, mask-image included (ink 8448 with the gradient fade). The invisible-control cause is therefore not the paint path;
next is the control layer over the hardware video plane via overlay-controls-check.ps1.

Widget: CalendarWidgetExtension runs at login and the calendar plate really does show this month (out/shots/plate-alive-wide.png),
but ink cannot separate rendered content from the cached snapshot (4323 alive vs 4285 dead, mean plate diff 0.93/255), and the
neighbouring plate is an empty rect with a 处理完 label - that is the host to identify next. -Fix was killing a live chain
(pkill -x chronod dropped calendar=1 to 0 for good), now guarded (8cf22079). Write-up:
docs/results-2026-12-12-every-ink-primitive-reaches-the-panel-and-the-quiet-page-was-hiding-them.md.

## 2026-12-12 04:05 - the panel can now be photographed while it is presenting

Two beliefs fell before the build. `out/shots/ink-ref-mac.png` and `out/shots/icon-ref-mac.png` are the same two probe pages
rendered by WebKit on the reference Mac (tooling/native/mac-ink-reference.swift, 5dbe9bd9), and they score the same cells the
board scores - the composite bilibili icon is max 204 / ink 586 on both - so the paint path is the same software, and
`/System/Library/PrivateFrameworks/WidgetRenderer.framework/WidgetRenderer` is on the board at the Mac's own path, which
retires 2026-12-11's missing-renderer note. What is left of the invisible controls is not paint: with a clip playing, both
control bars and their glyphs reach the panel (red 16112, green 16960 sampled px), and only an MSE page cannot be
photographed, refusing 60 shots in a row because `scanoutRead` asked for an unchanged generation across a 27 MB read.

f79ce07f separates quiet from unchanged in `DpuFlip.cpp:scanoutRead`, adds `machdep.native_gop_display_shot_motion` (the shot
is on by default, so no boot argument is needed), and reports such a frame as `source=torn`; `gop-shot --motion`,
`overlay-controls-check.ps1 -Motion`, `control-on-panel-check.ps1 -Motion` and `widget-host-check.ps1 -Motion` use it, and
`gop-shot` refuses to run in motion mode against an older driver instead of returning nothing. Host tests green on mac-lan:
the gop-shot CLI suite plus every NativeGopDisplay host test, including the shot model.

ul238-motion.img (13c577fcfff48cdcb0431300e40fea9e8f44bb3c3e56d40eaae7501f88c637ba, kc-ul238.bin 74aaad1d..., ul237 base,
same arguments) went through the android door unattended: flag armed 225, HyperOS OS3.0.309.0.WPYCNXM up on adb at 03:56:22,
`adb reboot bootloader` and into ABL at 03:56:32. Two notes for the next round: `esp-write-round.ps1` refused it at 03:56:35
because the build record (`ul238-motion.json`) stayed on mac-lan, so the touch-flip gate could not see `piano-touch-flip=0` -
copy the json back with the image; and `kernel-writer-door` and `console-reset-door` have been reported MISSING on every
image since at least ul229, so those two carrier expectations are stale rather than a regression. The write itself is the
slow part: the ESP streams over the user pipe in 256 KiB jobs, about 12 per cent in seven minutes.


## 2026-12-12 05:40 - the motion rounds could not read a page; five tool fixes later, two of them could

Read `docs/results-2026-12-12-the-panel-checks-could-read-the-page-all-along-they-were-not-waiting-for-it.md`
before trusting any `control-on-panel` or `overlay-controls` result older than this entry: `-E` had never fired, so
no round had the page's own rectangles, and the harness log was being written by two offsets at once.

Fixed, pushed, verified on ul241: eval as a timer (2ef1e874), one writer per log file (d42f2752), `allzero=` in the
`gop-shot` status line and the tools that refuse such a frame (88ce3953, cd526600), the layout pass polls instead of
sleeping (41bc4643), and `overlay-controls-check -Motion` runs under 5.1 at all (cd526600). Its `-Mse` leg now
reports PASS on the live panel: bars 16112 / 16960 solid px, glyphs 23310 / 22201, and 23277 / 22159 over the same
bytes served through MediaSource.

Still open, in order: the white-on-translucent question needs a capture-vs-glass comparison rather than another
capture measurement; the desktop's second widget plate is an empty shell carrying a 处理完 label with
`WeatherWidget` alive (a timeline/content question after `-Fix` took seservice 0 to 1); the 100 ms window in
`NativeGopDisplay.cpp`; `k27-volgrp-ids` middle setting; three cold-boot rounds with the fixed grader; and the
`slot-retry-count:a` limit, which `slot-success-crc` exists to settle and which needs a trip to ABL.


## 2026-12-12 06:05 - the unit is parked at ABL and the next turn starts there

State as measured, not inferred: after the two cold-boot attempts the board stopped answering ssh on the gadget address,
`board-address.ps1` shows en1 `status: active` with no inet, and the console tail carries an ABL prompt
(`printf "` with terminal escapes), so the machine is in the ABL user-pipe shell rather than macOS. `fastboot devices`
without `-s` and `fastboot getvar` both hung past 75 s and neither listed a device, so the fastboot interface is not up -
the door that answers is the serial user pipe on COM5.

This is the documented shape, not a new failure: `burn-retries-to-abl.ps1` records that `slot-successful:a` is `no` on
this unit, so every native macOS boot spends one `slot-retry-count:a` (7 to 6 measured across one boot after
`--set-active=a`), and at zero ABL gives up on slot A and waits for a host. Two rounds plus today's boots is enough to
spend it, and `cold-boot-round.ps1 -Mode shell` was the wrong trigger from a running macOS (that mode types into the
ABL shell), which is what put a line at a prompt that was not expecting one.

Next turn, in this order, all of it unattended:
1. `out\pt33\platform-tools\fastboot.exe -s 7ccdd855 getvar current-slot` with `-s` given and a short timeout - the
   serial is mandatory in every tool here, and a bare `fastboot devices` hang is not evidence about the door.
2. If it answers: `--set-active=a` (re-arms the retry budget, the documented remedy in `Refresh-Slot`) and
   `fastboot reboot`; then read `slot-retry-count:a` / `slot-unbootable:a` before and after, which is the number the
   switch acceptance has been missing.
3. If it does not answer: drive the user pipe on COM5 with `capture-com.ps1` resident plus its `.send` box, ask ABL for
   the same three variables, and restart from there.
4. Re-run the cold-boot round with `-Mode detached` or `-Mode shutdown` - never `shell` from a booted machine - and
   then the three rounds the acceptance needs.


## 2026-12-12 06:15 - the board came back by itself, booted, and then had no way to be reached

The ABL park released on its own: `uptime`-equivalent evidence from the console plus `kern.boottime 1797026365`
(05:59:25) and `piano-dpu-snapshot=1` in the boot arguments show the intended set running, GPU idle in SLP, load normal.
Cold-boot round `ul241-cold3` (mode `shutdown`) then got its marker written - MD5 2a697f561954548bad7d19f12fdc9740 at
06:02:50 - and the board rebooted and came back. What it could not do is answer:

    PianoWifi: level 3: FAILED at step -300 (the DDR floor was not applied), power-down confirmed
    PianoWifi: restart 1 (a level failed) did not bring Wi-Fi back: pass 2 ended at level 3 (it failed)
    PianoDwc3: net: link up, en1 up; to the Mac 90 frames 16289 bytes (79 NTBs), from the Mac 214 frames 14906 bytes

so the Wi-Fi ladder never lit the radio, and the gadget link is up on both sides but has no working IPv4 pair: the Mac
side is APIPA 169.254.142.124, ARP for the last known board address 169.254.175.161 went Incomplete then Unreachable,
and two pings timed out. The boot is therefore good and the *round* is unfinished for a transport reason, which is not
the same result and should not be recorded as a cold-boot pass or as a cold-boot failure of the set.

COM5 on this boot is the driver monitor, not a shell: macOS commands come back `unknown command ... (help lists them)`,
and `help` shows `log`, `live on|off`, `echo on|off`, `usb`, `usb cold [sim M]`, `spmi`, `ioreg [depth]` with the rest
lost under interleaved driver lines. The `root@Xiaomi-Pad-8-Pro ~ #` shell prompt from `pianousb-shell` was on the same
console at 06:00 (ul241-cold2-com.log), so a shell is reachable - through a verb of that monitor or another port.

Next, in this order, all unattended:
1. `live off`, then `help`, and read the whole verb list without spam; look for the verb that opens the shell.
2. Through the shell: `ifconfig -a` (which interface the gadget owns and whether it self-assigned), and the Wi-Fi ladder
   state; `ipconfig`/`ifconfig ... autoconf` on the gadget interface, and let the Wi-Fi ladder finish its passes.
3. If the gadget keeps no address, `usb` for controller and channel state, then `usb cold` as the documented
   `piano-usb-cold` recovery, and re-check ARP from the Mac side.
4. Only then re-run `cold-boot-round.ps1 -Mode shutdown` (that mode did reboot the board; `detached` reported
   NOT-STARTED because the `launchctl submit` reply is unreadable, and `shell` is for a board already sitting in ABL).
   The marker from ul241-cold3 is still on disk and can be re-verified by the next round instead of rewritten.

## 2026-12-12 06:30 the retry budget had one boot left, and the rounds' address came from the neighbour table

`slot-retry-count:a` read **1** with `slot-successful:a = no`: every macOS boot since the switch leg landed was spending a
retry of Android slot A, and at 0 ABL refuses the slot and waits in fastboot - the park shape. One unattended
`slot-rearm.ps1` pass refilled the budget with `--set-active=a` (1 -> 7) and wrote bit 54 of boot_a in both LUN 4 GPT
copies: 9 bytes computed to differ (entry 13's attributes plus the two CRCs, protective MBR untouched), three writes each
read back equal, `sgdisk -v` "No problems found", final `boot_a attributes 0x7f000000000000: bit 54 set`, rollback
`maint-session.py rollback slot-success-crc`. No image written; board back in macOS 06:30:33. Write-up:
`docs/results-2026-12-12-the-retry-budget-was-one-boot-from-refusing-the-slot-and-every-macos-boot-was-spending-it.md`.

Acceptance queue (3 cold boots, then two Android<->macOS rounds) runs as queue2: cold1 PASS 06:44:45
(`logs/ul242-cold1.log:43`, marker `f5e35eda...` read back, healthy console). Two tooling faults ate the first two
attempts, both fixed and pushed: the root-pipe helper opened COM6 with no marker handshake (d80e61c5), and a capture
killed by `Stop-Process` left `.busy` naming a dead pid, so the resident capture kept the ports by its own staleness rule
(6ba2080b adds the neighbour-table route - MAC `02-50-49-41-4E-*`, no port handover at all).

`gop-flip-sampler` now samples `machdep.piano_dpu_idle_state`'s cumulative `frames=` beside the driver's flips
(f1e47102): that is the DPU's own shown-frame count, so the transition gap can be measured against what the panel
presented instead of the harness's display link. Still open, unchanged from the last handoff: capture-vs-glass for
white-on-translucent, the GPU copy pool (`pool=0/0M`), and the idle shift stuck at `refused` under direct scanout.

## 2026-12-12 07:16 the acceptance legs finally ran clean: 3 cold boots, 2 full Android<->macOS round trips

Table in `docs/results-2026-12-12-three-cold-boots-and-two-android-macos-rounds-passed-and-the-retry-budget-stayed-put.md`.
Short version: cold1/2/3 PASS (shell, detached, shutdown) with the markers read back; android/macos/android/macos all PASS
with HyperOS `OS3.0.309.0.WPYCNXM` on `_a` and `sys.boot_completed=1`; the three cold markers unchanged after both round
trips; `slot a` retry 6 -> 6 across two macOS boots (the drain is gone). Person-required items unchanged: hard-reset
recovery, the in-tablet menu, touch polarity, white-on-translucent controls.

## 2026-12-12 07:30 silent transition probe: what does not work, so the next attempt starts from here

The DPU counter question (`machdep.piano_dpu_idle_state frames=` on a static desktop reads `frames=0` while
`native_gop_cursor` reads `flips=1037 swaps=130`) is still open: on an idle desktop that counter does not move, so whether
it is an idle-refresh counter or a general presented-frame counter can only be settled during motion.
`/tmp/gop-flip-sampler` (the f1e47102 build, selftest passes on the unit) is the instrument.

Tried at 07:26 without the owner present and without sound: `nohup` will not start the sampler over ssh
(`nohup: can't detach from console: No such process`), so the sampler needs its own ssh session held open (or `ssh -f` from
the host) while the harness runs in another. And `piano-fs-loop -w file:///Users/Shared/video-overlay-repro.html?pause=9000
-n 6 -p 6000 -d 60 -o ...` came back `fs: done toggles=6 entered=0 exited=0` with `gpu=?` and `pos=-1.00`: without `-F` the
harness never asks the page for its fullscreen state, and without `-P` there is no bucket scope, so nothing was measured.
`fullscreen-leg.ps1:293` is the invocation to copy (`-n N -p MS -d SEC -P -F`, plus `-C fx,fy` when element fullscreen is
what is being graded). Silent is possible: the harness's own audio is `-s` (opt in), the repro page's `<video>` is
`muted`, and its `new Audio` only appears with the `audio=` query parameter - so a page URL without `audio=` and no `-s`
plays nothing, which is what quiet hours need.

## 2026-12-12 07:37 `piano-touch-flip=0` never reached PianoTouch: it sits at 1062 of a 1101-byte ADT tail whose clip is 1023

`kern.bootargs` answers 1016 bytes ending at `piano-thermal=1`, and `grep -c 'touch-flip|dpu-snapshot|restart-failover'` over
it answers 0 - the three ADT arguments past the clip are inert, so this unit runs **flip=auto** (panel-detected), which is
exactly the shape of the 上下反了 reports. `touch-presence-check.ps1` now prints `flip=0 (at 1062 of 1101, kext clip 1023)
effective=auto`, so a round catches the difference between an ADT that looks pinned and a driver that is not pinned.
Write-up: `docs/results-2026-12-12-the-flip-and-the-snapshot-args-sit-past-the-1023-byte-clip-so-they-never-reached-a-kext.md`.
The same edit is where `piano-dpu-flip-ring=1` has to go, and `tooling/native/gop-flip-ring/` is ready for it. Next: one ADT
edit that (a) moves the load-bearing args inside the clip and (b) adds the flip pin the owner accepts plus the flip ring,
then the ESP write with marker read-back.

## 2026-12-12 07:48 correction to the 07:37 note: k27 0066 merges the ADT tail into a 4096-byte buffer, so nothing was past a clip

The driver's own lines say `flip 0 (none)` / `orientation: flip X 0, Y 0 (piano-touch-flip; panel BOE by gpio100)`, and
`flip ring: piano-dpu-flip-ring=1: machdep.piano_dpu_flip_ring registered (8192 records of 32 bytes)` - the flip is pinned and
the ring is already live on the installed set. `kern.bootargs` answers 1024 because userland wants a fixed buffer
(`piano_bootargs_policy.h:129`), which is what misled the morning reading. Write-up:
`docs/results-2026-12-12-the-arguments-past-1023-do-reach-the-kexts-the-morning-reading-was-wrong.md`. If the owner's finger says Y is
reversed, the fix is `piano-touch-flip=2` in the same property and it takes effect. First ring numbers: `latch_us` p50 5.1 ms
/ p99 8.3 ms, latch lands in the same hardware frame (mean frame delta 0.07); an idle desktop presents ~11/s, so the paused-clip
transition run measured background rather than a stall - redo it with the clip playing and separate log files.


## 2026-12-12 08:30 the crash class, and the session that heals itself (results file: docs/results-2026-12-12-the-windowserver-crashes-all-land-on-the-metal-encode-thread.md)

- All ten parseable WindowServer crashes (11-25 to 12-12, one a day) are `EXC_BAD_ACCESS` on `native-metal-encode`, always in Turnip's command stream: `tu_cs_add_entries` <- `tu_CmdExecuteCommands` (12-10, 12-12), `tu_cs_alloc` <- `tu_emit_input_attachments` / `CmdPushDescriptorSet` (12-09, 12-11), `_platform_memmove` <- `metal2vulkan_runtime::copied` (12-08 x4, 11-25). Fault addresses (`0x7d20708ed8`, `0x8030b250f8`, `0x84f7424f18`, ...) sit in no region at all, so it is a bad object pointer, not a short mapping. `NativeAdrenoMetal` and `libvulkan_freedreno.dylib` (uuid `76578a4d`) are upstream pinned inputs and neither source tree is on either host - the crash is an upstream item, not a patch we can write here.
- What the crash cost was ours: after it, `stat -f %Su /dev/console` is `root`, Dock and Finder are gone, and the panel sits on the password field. `launchctl kickstart -k system/com.apple.loginwindow` restarts loginwindow (`setAtLoginwindow to 1`) but never attempts auto-login - measured 08:17-08:27 - while auto-login does run at boot. So `tooling/userland/piano-session-heal/` reboots instead, 60 s of missed session-gate reads past a 240 s grace, 3 per boot, 300 s apart, `/var/log/piano-session-heal.log` and `/var/run/piano-session-heal.state`, plus a `status` verb for the host. Recorded in `configs/userland.toml`; live on the unit now (job `system/com.unixnu.piano-session-heal`).
- End-to-end unattended: kill WindowServer 08:17:22, `heal` logged 08:23:36, down 08:24:24, `console=piano` with Finder 1176 at 08:25:07. The unit is 169.254.54.170 after that boot, found through the neighbour table by `find-tablet.py`.
- For the owner: `/etc/kcpassword` is 12 bytes, so the login password is 11 characters and `123456` is not it. Changing it with `dscl` while the old one is unknown leaves the login keychain locked, so do it with the current password in hand (it is recoverable from `kcpassword`) rather than by resetting.

## 2026-12-12 08:55 fullscreen cadence, panel side (results file: docs/results-2026-12-12-the-flip-ring-says-fullscreen-presents-about-sixteen-a-second-and-the-transition-buckets-burst.md)

- Fullscreen held presents 15.5-16.5/s on the DPU flip ring (p50 58 ms, p95 133 ms, max 200 ms), idle desktop 15.7/s, windowed held 9-10.8/s, and the client's display link says 120/s throughout with 140/83 swings bracketing each toggle. The AppKit spans are complete (`enter 1201 ms frames 144 of 144`); the per-100 ms buckets are the complaint: `31 33 10 24 21 1 22 6 26 24 19 23 1 29 25 24 21 21 0 30`.
- 12-04's at-the-glass counter called the same pipeline 70-80 Hz (`8.3 8.3 14.1 19.2` repeating). Four times apart is not one measurement, so the next step before touching `NativeGopDisplay`/`PianoDpu` is `piano-frametime` over the same leg, with the ring dumped alongside; a copy-path present is counter-blind and would look exactly like 16/s.
- Both WindowServer crashes today (07:42, 08:30) happened inside these legs, same `tu_cs_add_entries` signature - fullscreen toggling is a reliable route to that crash, and the session heal made the 08:30 one cost ninety seconds.
- Legs write under `/Users/Shared/p7` and `/Users/Shared/p9` now (`fs.log`, `fs.out`, `ring.txt`, `clock.txt`): `/private/tmp` does not survive the self-heal reboot, which is how the 08:27 leg was lost. `launchctl submit` needs a `piano`-owned output dir or it exits 78 `EX_CONFIG`, and it respawns the harness, so remove the job before the leg ends. `-E @media.js` came back `(nil) error=A JavaScript exception occurred`, so clip playback is still unproven: use `piano-frametime` or a `-s` leg.
## 2026-12-12 09:55 frame info was never off, and the Metal client stops before the GPU

Item 1 of the 09:20 entry is void: `native-gop-display-frame-info` defaults to 1 in `start_hardware` (`NativeGopDisplay.cpp:2240`)
and the board logs `frame info: mode 1 phase 500 us send 1` with 4285 latches reported. The probe, started as a `gui/501`
LaunchAgent (`/Users/Shared/probe-ft4.sh` -> `p14`, and `p16` for the ring window), gets 27 of 28 ticks into
`-[CAMetalLayer nextDrawable]` and 36 of 38 samples of `metal2vulkan-queue-wait-0` in `dw_wait_fence_locked_free`, with the GPU at
`GPU SLP 30s` - while the flip ring records 1,840 new-surface flips over the same 30 s and `gop-shot` cannot find a still frame.
Also: `tooling/metal/build-turnip-a830.sh` builds Turnip and the AdrenoMetal bundle from source (`mac-lan:~/Codex/UniXNU-turnip`,
patch series `tooling/metal/turnip-a830/mesa/0001..0019`), so the 08:30 "not patchable from here" is withdrawn. Next round:
`ul237-flip0` (`3ededa7b...`) to bracket the client stall against the motion-snapshot line. Full write-up:
`docs/results-2026-12-12-frame-info-is-already-on-the-panel-keeps-presenting-while-the-metal-client-starves-and-turnip-is-ours-to-patch.md`.

## 2026-12-12 10:15 installed set is now ul243-vbl, and the 33 Hz client link survived the one boot argument aimed at it

`ul243-vbl.img` `fb76ec629e56bf127d05755060ed34391b756fc7f40e5f55d8007081beec45ec` (`ul237-flip0` record +
`--arg native-gop-display-vbl=1`), written 10:05, first boot `1797041130`, `live args: MATCH`, and the word is in
`kern.piano_bootargs`. The probe over one boot: 1981 submitted, 1981 GPU completions, 0 errors, 1982 link callbacks, link-target
33.02 Hz, panel latches 23.24 Hz, `zero_presented_time` 1981 of 1981 - against the ul237 baseline of 32.49 / 23.19 / 1950. The board is
left here, not on ul241-motion. Do not spend another round on `vbl`; the open item is the per-present presentation timestamp in
`NativeGopDisplay`'s swap-completion path (frame info already knows each latch), graded on `display_link_target.cadence_hz`,
`panel.latches.cadence_hz` and `counts.zero_presented_time` in one probe run. Write-up as above.

## 2026-12-12 10:40 next round is already committed: `native-gop-relbuf-direct=1`

WindowServer's `relbuf info notification enable failed: 0xe00002c7` on every boot, with the driver's `gop-relbufinfo=1: inactive` next
to it, and the term behind the refusal is the direct route. `GopRelbufInfo.h` + `tests/gop_relbuf_info_host.cpp` (8 checks, 0 failures,
`-Wall -Wextra` clean on the Mac) make the gate testable and the boot arg asks for the pair; default 0 keeps today's behaviour. Build
the collection on `mac-lan:~/Codex/upstream-tip`, write a round of the daily base (`ul243-vbl` record, seed `b2583ea517732505`, store
`linux_data` LBA 117735999) with `--arg native-gop-relbuf-direct=1`, and grade `counts.zero_presented_time`,
`display_link_target.cadence_hz`, `panel.latches.cadence_hz` against 1981 / 33.02 / 23.24. Write-up:
`docs/results-2026-12-12-windowserver-asks-for-the-release-buffer-callback-on-every-boot-and-is-refused.md`.

## 2026-12-12 11:00 installed set is `ul244-relbuf` (`03e44c34...`), and it is the first set whose drawables carry a presentation time

Round: `~/Codex/ul244-relbuf-all.sh` on `mac-lan:~/Codex/tip-main` (checked out to `05f30aa0` first; the tree builds from `tip-main`,
not `upstream-tip`), scp to `out/persistent`, `esp-write-round.ps1 -Tag ul245-relbuf`. Board address after this boot is
`169.254.12.242`. Probe grade against the ul243 baseline: 1981 -> 2250 submissions, 33.02 -> 37.53 Hz client link, 23.24 -> 28.61 Hz
panel latches, `zero_presented_time` 1981/1981 -> 540/2250. Two practical notes: `git fetch` in `tip-main` needs the `fork` remote URL
(the `origin` there is lenzhang), and `scp` of the 1 GiB image reset once mid-transfer - the round's `-Expect` gate is what caught it,
so never drop it. Next: the frame-info phase sweep as a no-rebuild round (`--arg native-gop-display-frame-info-phase-us=...` on this
record), then the fullscreen legs and the owner's Bilibili in/out before `native-gop-relbuf-direct` is folded into the default line.

## 2026-12-12 11:20 grading rule after the phase sweep: never one run, and never across GPU bands

`machdep.native_gop_frame_info_phase_us` is writable at run time, so a phase round needs no flash - but the sweep was void: the same
phase read 28.61 Hz latches at 10:47 and 6.82 Hz at 11:05, and three consecutive runs spread 40% on latches while `submitted` and
`zero_presented_time` stayed within 6%. `piano_gpu_state` went `cap=14 cap_mhz=1100 bind=top` -> `cap=13 cap_mhz=1050 bind=skinband`
during the morning's load. Harness scripts `/Users/Shared/phase.sh` and `/Users/Shared/spread.sh` are on the unit; `spread.sh` already
prints `piano_gpu_state` after each run - keep that, and let the unit sit idle a few minutes (or compare only same-`cap_mhz` runs).
Write-up as above.

## 2026-12-12 afternoon, one round of the loop: three images, five flashes, and the pacer narrowed to the swap report

The harness changed first, because a band that cannot say what constrained it is not a measurement:
`tooling/native/presentation-band/presentation-band.py` now pairs every run with its own `machdep.piano_gpu_state`, prints the vote and
the ceiling, and bands a run by **the frequency it voted when the ceiling did not bind** (`why=demand` in
docs/drivers/gpu-dvfs-thermal.md:346), so an idle run allowed 1050 and one allowed 1100 compare, while a run that ran up to its ceiling
does not. `presentation-band.sh` is on the unit at `/Users/Shared/presentation-band.sh`, and the fetched directories live under
`.shots/ft/`: `control-set`, `control-idle-band`, `relbuf-on-band`, `relbuf-idle-band`, `relbuf-warm-band`, `defer0-idle-band`,
`control-daily-band`, `control-back-band`.

Three images, all from `mac-lan:~/Codex/tip-main` (head `f79ce07f`, kexts of `05f30aa0`), all written through
`esp-write-round.ps1`, all `live args: MATCH`:

| image | what differs | round | outcome |
| --- | --- | --- | --- |
| `ul245-control.img` `258c212e…` | the release-buffer argument absent, same kexts | ul246, ul248, ul250 | the installed set; unreal 100.0% in every run, link 32.4-38.7 Hz |
| `ul244-relbuf.img` `03e44c34…` | `native-gop-relbuf-direct=1` | ul247-relbuf-back | 45% of drawables stamped, link 21-26 Hz - refused for the daily set |
| `ul246-defer0.img` `38a33055…` | `native-gop-display-defer=0`, same kernel cache, nothing recompiled | ul249-defer0 | matched the control to 1% on submissions and link - not the pacer |

Two things are now established rather than suspected. Publishing the release-buffer callback buys presentation times and costs a third
of the client link (100.0% against 50-72% unstampable, seven treatment runs below five control runs on every cadence), and the flip
path is not where the ~37 Hz goes: during a probe window the panel advanced 7223 frames in 60 s (120.4 Hz) while `flips` rose 1619 and
`to-boot` 673, which is 38.2 flip requests a second against 37.7 submissions - one request per submission, nothing refused, zero
underruns, 89 empty panel slots a second. On a desktop with no probe at all `flips` advanced by one in a minute.

The board is on `ul245-control.img`, boot `1797051529` 12:58:49, USB address in `logs/.board-address` (it changes every boot;
`tooling/native/find-tablet.py` resolves it). `ioreg -rc NativeGopDisplay` answers 0 `SupportRelbufInfoCb` and
`kern.piano_bootargs` carries no `native-gop-display-defer`, so the unit is back on the graded behaviour with today's diagnostics in
the kexts. Still owed, in order, are in `TASK.md`: the `--size` leg that separates a per-byte cost from a fixed swap-to-report round
trip, the 11.2/s of `toBoot` requests, a band leg inside `daily-checks.ps1`, and the four items that need a person at the panel.

Since that hand-off: the three-knob sweep found nothing (`piano_dpu_clean_skip`, `native_gop_fence_deadline`, `native_gop_fence_watch`,
all restored to 1), `gpu_presenter offered=0` turned out to be the correct state under flip mode rather than a failed handshake, and
`native_gop_frame_info_send` was tested at 0 with no cadence change and is back at 1. Data in `.shots/ft/{noskip,nofenceirq,legacyfence,send0}-band`;
the write-up is sections 5-7 of today's third-vsync result file. The next probe change is a `nextDrawable` return stamp so the app's
45 ms park is measured rather than inferred, and the board is still on `ul245-control.img` with no flash needed for it.

The park is measured now, and it is the whole story on the app side: median 22-24 ms for a drawable, 0.3-0.6 ms to encode
(`.shots/ft/park-band`, schema-3 probe `ed4d55f4` now installed at `/Users/Shared/piano-frametime`, schema-2 kept as
`piano-frametime-schema2`). The driver completes a flip at the latch, so the 2.4-2.9 vsync floor is WindowServer's, not ours; the two
notification levers that touch it both cost cadence. Remaining in `TASK.md`: the 11.2/s `toBoot` leg, a band leg inside
`daily-checks.ps1`, and the four items that need a person at the panel. No flash is needed for any of them.

Also since the last hand-off: the cadence gate exists (`tooling/native/presentation-band-check.ps1`, called by `daily-checks.ps1`
leg 12, `-NoBand` to skip), and it reads `band PASS: link 33.8, 27.5 Hz, park p50 24.6 ms` on the installed set - but only when the
probe window is visible, so close any fullscreen app before trusting a run. The glass reports measured clean today: the calendar's
numbers are on the panel and the fullscreen fixture's bars and glyphs pass; the live bilibili bar and the four owner-present items are
what is left, plus the 11.2/s `toBoot` leg.

## Since that hand-off (same day, later)

The live capture works: `tooling/native/screen-live-shot.ps1` is committed and passed 6 of 6 frames, and the reason it had
been silent is a `com.apple.quarantine` xattr on the plist `defaults` writes, which launchd refuses with
"Bootstrap failed: 5: Input/output error". `screencapture` and `gop-shot` agree that the widgets and the dock are composited
correctly, so the owner's "widgets show nothing" is now a glass-versus-scan-out question, not a rendering one. The pointer
trail is not in the scanned surface either: a 300-move sweep left that surface byte-identical (`diff=0`) while
`machdep.native_gop_cursor` counted every move, so the trail is made at the DPU's cursor stage. New tools:
`tooling/native/cursor-ghost-probe.ps1`, and `piano-pointer hover` for a button-free pass over the dock. The eleven
"App 后台活动" banners stacked on the right of the desktop are mine, from one agent label per frame; the capture now uses one
label, but the posted alerts stayed posted and clearing them is open. See
docs/results-2026-12-12-the-live-capture-works-again-and-the-pointer-trail-is-not-in-the-scan-out-surface.md.

## And later the same day: the boot framebuffer of a running desktop is black

`gop-shot` with the cursor plane switched off reports `source=boot` and a 3200x2136 black frame containing only the pointer
glyph, while a second earlier `screencapture` and the `source=flip` still both show the full desktop. The flip-mode cursor
fallback composes into that buffer and asks for it back (23 such copies this boot), so every one of them is a black panel
on the glass - the most likely cause of the reported flicker, cycling frames and wrong dock icons. The obvious fix
(`planJob`: no base, no composition) went red in `test_gop_cursor_path.py`, whose refused cursor swap does carry a base,
so it was reverted (0557d924, ac914f16) and the open question is what `job.base` and `haveBase` actually are in the real
fallback: docs/results-2026-12-12-the-boot-framebuffer-of-a-running-desktop-is-black-with-one-cursor-in-it.md.

## Root cause of the black frame, and the fix that is now on main

`composeRow` reads layer 0 through `readBaseSpan(..., base)`, and `Job.base` is documented "nullptr: black": with no base the
row keeps whatever the row buffer held last, so a whole composition of a cursor-only job is one flat colour with the glyph
blended onto it - the black 3200x2136 frame with one arrow in it. In flip mode the same plan also asked the boot framebuffer
back, which is how a pointer move could put that on the glass. `a1bbd191` returns an empty plan for it (the flipped surface
stays up) and adds the host case the pipeline could not build, a cursor job whose layer 0 is nullptr.

Gate: `HOST_TESTS_ONLY=1 tooling/k27/build-native-gop-display.sh` in a tree holding `package`, `tooling` and `data` - that is
how the NativeGopDisplay host tests are meant to run, and running the `tests/test_*.py` files on their own in a tree without
the generated `out/native-kexts/PianoDpu/gen/PanelTables.h` makes `test_gop_initial_start.py` fail for reasons that have
nothing to do with the change. All of them pass on a1bbd191. The driver still has to be compiled for the panel and booted:
`tooling/ci/build-kexts.sh` is the entry that sets `K27_RECIPE_DIR`, `K27_KERNEL` and `KC_BASE`, and until that image is on
the board this fix is host-verified only.

## 2026-12-12 16:20 installed set is `ul247-nobase` (`eb18c8f6...`), the black frame is gone, and the dock complaint is not ours

Written 15:57 by `esp-write-round.ps1 -Tag ul247 -FromAbl -ViaFastboot` (the 1 GiB image does not fit the 768 MiB download buffer, so
`fastboot boot` of it fails outright: `esp-span.py` trims it to the 273 MiB ESP span and fastboot writes that). First boot
`1797062302`, `live args: MATCH`, `mode: live 120 Hz`, and a scan-out still answers `source=flip ... allzero=0` where `ul245-control`
answered `source=boot` with a black desktop. Board address after this boot is `169.254.38.117`.

Three instruments were demoted while grading the owner's dock complaint, and each one had been read as a witness before: `gop-shot`
returns a still however much is moving; the DPU cursor plane is in neither capture path, so a clean memory diff cannot clear a
pointer trail; and `piano-pointer hover` moves WindowServer's cursor without making the dock repaint, on top of taking points while
callers have been passing pixels. Write-up:
`docs/results-2026-12-12-the-panel-shows-exactly-what-windowserver-composed-so-the-dock-icon-error-is-not-ours.md`. The striped
联系人 tile is in WindowServer's composition, 0 pixels from the scan-out - the next leg is the icon IconServices hands the Dock.

## 2026-12-12 16:55 bilibili still kills WindowServer, the heal rebooted the unit, and a spent retry budget parked it in ABL

`fullscreen-leg` on the local page: 8 toggles, `sound: PASS`, and the choppiness finally measured - 85/85 frames in 708 ms with one
100 ms bucket showing nothing at all. The same leg aimed at a real bilibili video never got a beat: the console went to `root` with
no Finder, `piano-session-heal` rebooted at `up=2458s` with nobody asked, and the unit then sat in ABL because
`slot-retry-count:a` had reached 0. `--set-active=a` opened it again and the board is back (`console=piano`, heals 0). Two things are
now owed rather than assumed: `door-loop.ps1` has to be resident for the unattended claim to hold across a heal, and the WindowServer
crash under real web content is the daily-use blocker, not the pacer. Write-up:
`docs/results-2026-12-12-the-fullscreen-churn-holds-on-our-page-and-fails-on-bilibili-and-the-heal-reboots.md`.

## 2026-12-12 17:05 the encode-thread crash has a concrete suspect inside our own tree

Read all 25 WindowServer reports on the unit. Since 12-08 every one names `native-metal-encode`; four fault in freedreno's
`tu_cs_alloc`, the newest with `tu_emit_input_attachments` as its caller, reached from a Metal `endEncoding` lowered into the next
Vulkan `CmdBeginRenderPass`. The fault addresses come in two bands, and the seven unaligned ones sit at 0.50-0.56 TB - a base
address used as a pointer, with the pool concurrently reporting `owned-unmapped=2215M` against `owned-mapped=12M`. The mapping state
machine is ours (`NativeAdrenoMemory.cpp` 231, 239, 248-251, 1195-1198, 1309); `AdrenoMetal` is pinned. Write-up with the test that
would confirm it:
`docs/results-2026-12-12-the-windowserver-crashes-have-two-address-families-and-one-points-at-the-pools-unmapped-backing.md`.

## 2026-12-12 17:40 the pointer is sheared by the cursor plane, and the plane is now readable

Two halves of the owner'"'"'s dock complaint separated on a running board. The striped 联系人 tile is the shipped artwork: the board'"'"'s
`iconForFile:` output and the same tool run on the owner'"'"'s MacBook differ in 1 of 16384 pixels. The fragments are the pointer itself -
a phone photo of them is the arrow'"'"'s leading edge repeated as four parallel diagonal bands, which is one image fetched at the wrong row
pitch. The CPU composition of the same surface, read out of the scan-out with `machdep.native-gop-display-cursor-plane=0`, is one clean
21x36 arrow twice over at the two places the pointer was parked, so the composition is not the source. Nothing on the board said what the
plane had been given: `overlayOf`'"'"'s cursor line is out of the log store before `log show` can read it, and `machdep.native_gop_cursor`
printed counters only. It now prints `glyph=x,y WxH pitch=P at X,Y falls=a,b,c,d` first, with `GopCompose.h`'"'"'s `GlyphFall` naming which
term refused the words; 24041 host checks pass on the Mac. Write-up:
`docs/results-2026-12-12-the-pointer-our-composition-draws-is-one-clean-arrow-so-the-fragments-belong-to-the-cursor-plane.md`. Next is a
build that carries the probe, then the pitch read against the shear measured off the glass.

## 2026-12-12 18:05 the cursor quad is the whole 128x128 surface, because macOS 27 returns zero words

Two probe images flashed unattended (`ul251-probe` `976a6256...`, `ul252-words` `0146807a...`, both graded `source=flip ... allzero=0`,
`live args: MATCH`); the installed set is now `ul252-words.img`. `machdep.native_gop_cursor` answers
`glyph=0,0 128x128 pitch=512 falls=0,1258,0,0 words=0,0,0,0,0,0`: `getImageOriginAndExtents` gives six zero words, so the plane has been
drawn from the whole cursor surface on every job of every boot, not from a glyph rectangle. The surface is not the source of the
fragments - a 300-point sweep with the plane off leaves 267 lit pixels in one cluster, one clean arrow, and the page list and pitch are
both right - so what remains is the plane'"'"'s own read of those pages: the `pixelsChanged`-gated D-cache clean, or
`DpuCursorPlan.h`'"'"'s `kCursorFormat`/`kCursorUnpack` against BGRA8888. Write-up:
`docs/results-2026-12-12-macos-27-answers-the-cursor-origin-and-extents-with-zeros-so-the-plane-draws-the-whole-surface.md`.

## 2026-12-12 19:25 the cursor job's own counters, DMA4's words beside the frame's, and one shared version word

`ul254-probe` (`87290e96`) measured the cursor job for the first time: its own D-cache clean (calls, failures, microseconds, bytes), the
plane's words next to the frame pipe's in `machdep.piano_dpu_snapshot`, and `machdep.native_gop_cursor_probe` so the candidates are
switched from the host instead of one image per guess. Its boot then showed what the same commit had broken: the cursor request and the
flip it carries read one version word, so raising the cursor's constant refused the frame of every cursor job - 3191 jobs refused with
`frame`, DMA4 never shown, 3192 frames copied. Fixed by giving the cursor its own word (`a2594d0a`, `329a5a39`); the installed set is now
`ul255-probe2.img` (`8a08221f...`) and reads `shown=1 swaps=3 refused=1 flips=4176 lossless=4168 copies=1 clean=4164/0`.

Two answers from the new numbers. The glyph's clean runs on every job and is cheap (4403 cleans, 0 failures, 89 ms, 278 MB), so the
`clean 129` that looked like a skipped clean was a counter taken in the wrong place - the remaining cache-side question is whether
WindowServer paints the cursor with the GPU, which a CPU clean cannot reach. And DMA4 is *not* cold where it matters: `UBWC_STATIC`
0xc0000101, `FETCH_CONFIG` 0x87 and `QOS_CTRL` 1 are identical on both pipes, so the cold-prefetch/cold-QoS explanation is dead and probe
bit 4 cannot change anything. Write-up:
`docs/results-2026-12-12-the-cursor-job-counts-its-own-clean-and-dma4s-words-turn-out-to-be-the-frames.md`.

Owed, in order: the probe sweep read off the glass (bit 3 the three 0x100/0x110/0x120 words, bits 1/2 the stride, bit 6 the glyph's own
opaque box, bit 0 the alpha-enable bit), plus a bit that zeroes the cursor pipe's `UBWC_STATIC` - the frame's surfaces really are
compressed while the cursor's is linear, and both pipes carry the same static word; then `door-loop.ps1` resident, which is what the
unattended claim is short of; then the WindowServer family-A crash under real web content.

## 2026-12-12 19:30 the door is resident, and it knows the passes that own the board

`tooling/native/door-loop.ps1` is running (`pid 47264`, budget 720 min, queue `logs\door-pending.txt` empty, so an arrival just boots the
installed set again). Two things had to be true before it could be left alone. It recognised one holder only - `chain-after-write.ps1` -
so a round started by hand was invisible to it and its own `reset fastboot` would have met an unqueued door: the holder set is now
`Get-DoorHolders` (17 passes, including `esp-write-round.ps1`) behind the pure `Select-DoorHold`, graded by `-SelfTest`, which went from
13 to 24 decisions. And `-Rollback` pointed at `ul113-budget.img`, stale by two months of sets, which is exactly the image a rollback went
after on 2026-12-05 for a set the writer never touched; the door now reads the installed leaf out of `out\persistent\installed.json`
*before* it writes, and trades back for that, with `-Rollback` demoted to an optional pin (`Select-DoorRollback`, also graded). `8ec45075`.

Page order is off the pointer's suspect list too: `listPages` (DpuFlip.cpp:296) walks the descriptor by offset and emits `pa + i*4096`, and
the cursor window goes through that same collector as the frame's, so the plane is not being handed the glyph's 16 pages in a shuffled
order. What the sweep on the glass still has to separate is the three 0x100/0x110/0x120 words, the stride's meaning for a packed 32-bit
format, the whole-surface quad, and whether the cursor's pixels arrive by the GPU (a CPU clean cannot reach those).

## 2026-12-12 20:20 the dock complaint belongs to the plane, and the plane is blended with a stage constant

`dock-hover-shot.ps1` parks the pointer off the dock, slides it along the dock row and parks it again, shooting the scan-out each
time: 128 pixels of difference (a 4x32 sliver) on the way in, none on the way back. WindowServer composes the same dock with the
pointer on it or off it, so the garbling is the plane and only the glass can judge it - the composition claim in
`docs/results-2026-12-12-the-panel-shows-exactly-what-windowserver-composed-so-the-dock-icon-error-is-not-ours.md` holds for the
static Contacts tile and does not cover the moving pointer. Write-up with both dumps:
`docs/results-2026-12-12-the-dock-garbling-is-not-in-the-composition-and-the-cursor-stage-blends-with-a-constant.md`.

The glass has one candidate now. `cursorStage` has always written the cursor's mixer stage with `kCursorBlend` 0x40000600, whose
foreground select (bits 9:8) is 2 - the stage constant - and the constant is full scale (`0x03ff0000`), so the quad lands opaque
whatever the glyph carries in alpha; that is how one 128x128 surface shows three earlier drawings of the arrow. The new pipe dump
closed the other candidate on the spot: DMA4 already carries the frame pipe's alpha triple word for word (`a-start 0 a-size 0f
a-extract 0` on both), so probe bits 7 and 8 are available but off the shortlist. Probe bit 9 asks the stage for select 1 (the
pixels' own alpha) and nothing else. `1eabf004`, built as `ul257-blendalpha.img`
(`3359452e5cb5e63dddea800894f2101f8608be3888fbaeef8c716b4db45bbd20`), installed 20:12; host tests green on the head, the plane
itself to be read off the glass with `cursor-blend-ab.ps1` (alternates 0 and 512 while the pointer slides along the dock).
`ul256-alphatriple` was built and never installed; nothing depends on it.

The WindowServer family-A test the last section owed is instrumented: `NativeAdrenoViewOutstanding` (pure, graded in
`test_memory.cpp`), views counted where they are handed out, and a buffer released while a view is still held counted as `late` on
the p0b line, which now ends `views=N late=N`. `7675c24a`, `81695f30`. To run just that suite on the Mac:
`python3 package/PianoA830/adreno830/tests/run-host-tests.py --unixnu package/PianoA830 test_memory` - the kits are in this repo,
not under a nested `UniXNU` checkout, and the runner's default is wrong for this layout.

## 2026-12-12 (evening) the cursor's default is the plane's own alpha, and Android is reached by the flag

The dock complaint is the cursor plane: `kCursorBlend` 0x40000600 takes the stage's foreground from the stage constant, which is full
scale, so the whole 128x128 quad lands opaque and the glyph's transparent margin - which keeps older drawings of the arrow - covers
the icons. `ededcf9b` makes the plane's own alpha the default (0x40000500) and `kPianoDpuCursorProbeBlendConst` (bit 10, 1024) puts
the constant back for a live comparison; `cursor-blend-abc.ps1` now cycles A=0 default, B=1024 constant, C=128 default plus the C3
triple. The A/B ran twice with nobody at the panel, so the default moved on the register argument and ordinary use is the judge:
if the pointer comes out wrong, `sysctl -w machdep.native_gop_cursor_probe=1024` is the live undo, no rebuild.

The view counter that hunts the WindowServer wild-address family is readable after all: `sysctl machdep.piano_gpu_paged`, row 0, which
ends `views=N late=N` once the image carries `7675c24a`. ul257 does not carry it, so the p0b line read tonight ended at `imports`.
`04e6382f` counts the split BOs too, because `retainCpuView` hands out `multi_` for those and the `descriptor_` count could never
fire - large BOs are exactly the ones `allocateParts` builds a `multi_` for. Both are in the build as `ul258` (head `ededcf9b`) and
the next one after it; until then the count stays 0 rather than lying.

The owner asked for the tablet back on HyperOS, and `--set-active` + `fastboot reboot` did not give it: ABL boots the ESP entry. The
flag does - `sysctl -w machdep.piano_bootflag=1` from macOS, then an ordinary restart - with the full evidence and the door-loop
reasoning in `docs/results-2026-12-12-the-esp-default-entry-wins-over-the-active-slot-so-only-the-boot-flag-lands-in-hyperos.md`.
Board state at 21:05: HyperOS `OS3.0.309.0.WPYCNXM`, `sys.boot_completed=1`, ABL retry 3, no queue, door stopped, nothing on the wire
from us.

## 2026-12-12 (night) pad1 is Android-only, and its macOS space is released

`7ccdd855` went back to stock: slot A's boot triplet is the untouched set from `retained/backups/android-set` (which is byte for byte
the 2026-11-16 dump's slot B), it boots `OS3.0.309.0.WPYCNXM` on slot `_a`, and `esp` + `linux_data` + `linux_rootfs` are erased, so
nothing of macOS boots or lives on that unit any more. `erase userdata` turned out to be a lie (section 2 of
`docs/results-2026-12-12-erase-userdata-answers-okay-and-leaves-the-data-intact-so-the-head-has-to-be-written.md`): it answered OKAY in
0.18 s and `/data` carried on with its 2026-09-06 filesystem, so the wipe had to be done by writing 64 MiB of zeros over the head and
letting the next boot rebuild `/data`. Evidence that it did: adbd never came back, while the old system had it answering inside a
minute. The owner still has to walk the setup wizard.

Going back is deliberate, not improvised: the macOS triplet for this unit is `out/persistent/teardown-rollback-macoset` with verified
hashes, and the ESP sets are on the PC. The 85 GiB the three partitions hold is *claimed*, not Android's - and the claim goes back with a
GPT write: this unit's own factory pair is verified on the PC (`out/rollback-3.0.309-gpt/stock-gpt-head.bin` `9c096761...`,
`stock-gpt-tail.bin` `f8b53b45...`; the stock `userdata` is 461.27 GiB, the installed table shrank it by the 85 GiB). The plan, its
read-back checks and its rollback are `docs/results-2026-12-12-pad1-stock-gpt-pair-is-on-this-machine-after-all-and-the-85-gib-restore-plan.md`;
it waits for the owner's one confirmation, and the second unit's untouched GPT now exists as the same-SKU reference it was waiting for.

A line to keep in mind for the second unit: the geometry, the seed and the ESP position are the unit's own, and `door-loop` stays stopped
while a unit is meant to be Android's, because with an empty queue its decision on any arrival is the reboot that boots macOS.

## 2026-12-12 22:4x the second unit read itself: 24 GiB, 1 TB, its own stock table

`9bcdfed5` went through ABL fastboot and a RAM boot of its own prepared maintenance image and came back with nothing written to it.
Full write-up: `docs/results-2026-12-12-the-second-unit-measured-24-gib-1-tb-and-a-stock-table-of-its-own.md`. It is the 24 GB/1 TB class,
carries the same `OS3.0.309.0.WPYCNXM` build as pad1, and its GPT is stock - no `esp`, no `linux_*`, no `macos_*` - which makes it the
untouched-SKU reference pad1 never had; both GPT copies are captured and read back (`936956be...` head, `15c06de5...` tail).
Its `boot_a` (`7c444a2d`) and `vendor_boot_a` (`7f766f1d`) match pad1's stock digests, but its `init_boot_a` is the stock package's
`156400bb`, not pad1's `56197797`: the two units are not each other's rollback.

Two things the unit taught about the host, not about the unit. The per-unit maintenance identity works (this serial gets
`10.80.254.214`/`.213`, and the host address arrived by DHCP on the NCM adapter, so `maint-link-ip.ps1` had nothing to do), while inbound
traffic to the host is blocked: the tablet's `wget` never reached `http.server` on `10.80.254.213:8000` although ping and TCP/2323 worked,
so `tablet.sh` went in as 600-character base64 chunks over the telnet shell (1500-character chunks stall the line) and the tablet confirmed
its digest. The same block is why `tablet.sh send` could not copy the boot images: an inbound allow rule for the maintenance /30, which needs
elevation, is now a prerequisite for the install session rather than a convenience.

Open, in order: the unit has not enumerated on USB since the RAM image's `reboot` (four minutes, nothing written, so a power cycle is safe);
then the byte-level backup of its own `boot_a`/`init_boot_a`; then the owner's sizes and his word on the 29 GB of Android data that a
`userdata` resize cannot keep; then the CSOT `42-02-0a` panel bytes, which the tree does not carry and which this unit could not identify.

## 2026-12-13 disk relocation and cleanup (done)
- out/, retained/, logs/ (504.1 GB) now live at F:\piano-data\{out,retained,logs}; the repo paths are junctions, so every future write through them lands on F. E free 57.7 -> 559.3 GB. robocopy summaries: 0 content loss; the out phase's 92 "failures" are dangling llvm20-debs symlinks from the dead k27-independent-20261120 experiment (targets copied as real files).
- Deleted: the 2.68 GB corrupt apple dmg partial and 4 command-accident junk files at the repo root. Stopped the stale resident capture-com.ps1 supervisor (it kept recreating logs\usb-console\resident on E every 30 min); restart command is in TASK.md's 2026-12-13 section.
- Incident: all 21 tracked root files (.gitignore, TASK.md, HANDOFF.md, board.toml, feeds.toml, ...) were briefly deleted from the working tree by an unidentified actor; fully restored via git restore with zero diff to HEAD (no uncommitted changes existed, nothing lost). See TASK.md's 2026-12-13 section for the full record and the pending prune menu (needs owner go).

## 2026-12-14 pad2 GPT tables built from the unit's own stock pins; the write plan's gpt stage is no longer missing

- build-gpt-pad2.py now reads the backup entry array's place from the backup header's own entries_lba. pad2's
  3.0.309->4.0.5.0 OTA moved it two blocks earlier than the standard place (LBA 257780729 = blocks-7, LastUsable
  blocks-8, the standard place zeroed, the block at blocks-6 kept); the array is CRC-cross-checked against the
  primary where the tail bin cannot hold it, and the new backup copy is normalized back to the standard place
  (entries_lba blocks-5) with the primary copy staying byte-strict. The relocation has a synthesized regression
  case in test-pad2-layout.py (it runs wherever the reference bins exist) and was proven on the unit's own bins.
- The builder ran on pad2's pinned stock bins (out/persistent/9bcdfed5/gpt-compat, pins 3efc6be9.../6966ce22...):
  new-primary.bin d7fe64b7... (LBA 0-5) and new-backup.bin 7596c15e... (LBA 257780731-257780735), 1842 differing
  bytes all inside the whitelist, both copies parse back to exactly the profile's table. gpt.json +
  gpt-head.bin/gpt-tail.bin were converted into out/persistent/9bcdfed5 (install-pad2.sh's build-stage convention);
  validate_gpt_update_pad2 re-derives the same bytes on the tablet from the NAS backups.
- WRITE-PLAN regenerated (private/piano-9bcdfed5/write-plan-final, profile out/profiles/9bcdfed5.json):
  gpt BUILT, store/esp/shared/boot_a READY unchanged (esp 38b4d061..., shared 88285754..., boot_a a3dd49b0...),
  rootfs EMPTY (the pool-only entry needs no root). write-plan --check passes against the profile.
- Host reds: the JSON reads in test-pad2-layout.py/unit_profile.py/layout_pad2.py/write-plan-pad2.py now specify
  utf-8 (the gbk default crashed test-pad2-layout.py on this host before it ran a single test). test-pad2-layout.py:
  24 OK, 12 skipped (no reference bins locally). test-install-pad2.py and test-install-preflight-invariants.py stay
  red on Windows - they drive bash/fcntl/mtools, Linux-maintenance-environment only; pre-existing, untouched.
- The owner's question answered and recorded: the macOS side stays 256 GiB split as the boot chain requires
  (24 pool + 32 root + 197 shared) because the Data volume's capacity is the seed's logical size; a single
  self-managed container would need a larger seed (unproven, refused). shared_data can grow from the reserved
  tail if the owner wants more macOS space (store LBA and ESP stay put).
- Next, in order: maint-boot -> gpt (backup region first, then primary, each read back, sgdisk -v) -> android
  (ABL userdata size check; the first Android boot reformats the shrunk userdata) -> system (store-fresh,
  shared-format, boot-a, esp - boot-a before esp) -> verify -> first-boot acceptance. The owner authorized the
  writes (the unit carries no data); no further confirmation is needed for these stages.

### pad2 gpt stage DONE on the device (2026-12-14 ~05:0x, session log .tmp/session-gpt-20261214.txt)

- Session `--serial 9bcdfed5 --profile out/profiles/9bcdfed5.json map backup gpt check maint-exit` (PIANO_BACKUP_DIR=F:/piano-data/backups) exited 0.
  The first dry run failed ("partition linux_data: not one that tablet.sh map reports"): without --serial the session used the repo-level
  out/persistent, whose pad1-era installed.json/state resolved an old 27.3 ESP record (store on linux_data). --serial 9bcdfed5 selects the
  per-unit OUT (out/persistent/9bcdfed5) and the dry run then planned clean. Lesson: always pass --serial for pad2 sessions.
- map: live GPT = known stock (old, pins 3efc6be9/6966ce22). backup: the existing NAS set persistent-boot-20261214-033741-wkpidujh re-verified
  idempotently (ESP region a7c744c1..., manifest+SHA256SUMS match). gpt: gpt-tail.bin 7596c15e... written at LBA 257780731 FIRST (read back ok),
  then gpt-head.bin d7fe64b7... at LBA 0 (read back ok); sgdisk -v "No problems found"; kernel remapped.
- check: GPT = gpt.json new tables; boot_a/boot_b/vendor_boot_a/init_boot_a unchanged; ESP region unchanged; the five partitions are exactly the
  table's (userdata sda34 3632128+33554432, esp sda35 37187584+524288, macos_data sda36 37711872+6557696, linux_rootfs sda37 44269568+8388608,
  shared_data sda38 52658176+51658752), all disjoint. maint-exit returned the tablet to ABL fastboot; host read
  `partition-size:userdata = 0x2000000000` (exactly 128 GiB, no ~8 GiB shortfall) and `current-slot: a`.
- Note: pad2's boot images changed with the 3.0.309->4.0.5.0 OTA: boot_a is now 4881ea58... ("unknown contents" to the tooling's known set,
  unchanged by this session), boot_b 7c444a2d... (the old 12-12 boot_a value). The 12-12 baseline line "boot_a 7c444a2d" is pre-OTA history.
- android stage started: `fastboot reboot` sent ~05:1x. Android boots once and reformats the shrunk userdata (by design, INSTALL.md); then it
  must come back to fastboot (adb reboot bootloader when USB debugging allows) for the system stage (store-fresh/shared-format/boot-a/esp).

### pad2 android stage: the old f2fs mounted on the shrunk partition (no auto-reformat on this board); wiped with the verified 12-12 head-zero route (2026-12-14 ~05:1x)

- After the gpt stage + `fastboot reboot`, Android (OS4.0.5.0.XPYCNXM, slot _a) came up far enough for adb, but
  `sys.boot_completed` stayed empty (>7 min) and /data was mounted rw as the OLD f2fs: stat -f /data = 254148089 blocks
  x 4096 = 969.5 GiB (the stock geometry), df reported 97G used / 872G free, while ABL reads partition-size:userdata =
  0x2000000000 (128 GiB, the new table). The kernel mounted the stale superblock despite the size mismatch, so init's
  mount-failed -> reformat trigger never fired: INSTALL.md's "Android reformats it at its next boot (by design)" does NOT
  hold on this board without help. pad1 hit the same wall (docs/results-2026-12-12-erase-userdata-answers-okay-...):
  `fastboot erase userdata` there was a fake OKAY (a single UNMAP), and the fix that worked was flashing 64 MiB of zeros
  over the head of userdata.
- The owner had authorized the wipe ("平板上已经没数据了，随便刷"). Applied the verified route: `adb reboot bootloader`,
  `fastboot flash userdata <64 MiB zeros>` ("Sending 'userdata' (65536 KB) OKAY / Writing 'userdata' OKAY"),
  `fastboot reboot`. The 97G "used" figure lives on the inconsistent stale fs; the owner's word stands that nothing on
  the unit matters. /data/data and /data/media listings were permission errors (drwxrwx--x), not empty dirs.
- Expected signature per the 12-12 doc: a fresh system shows NO adbd for five minutes (the old fs carried the developer
  options that made adb answer authorized), PnP enumerates the pad, and the setup wizard comes up (owner walks it when
  convenient). Definitive proof (df /data ~119 GiB on the fresh 128 GiB f2fs, or the sda34 superblock geometry) comes
  with the next adb-able boot or the next maintenance session.
- Next: the system stage (maint-boot -> store-fresh -> shared-format -> boot-a -> esp -> check) needs the tablet in ABL
  fastboot; a fresh Android has no adb, so entering fastboot is one physical button combo (owner, when awake) - everything
  else (images, records, plan) is READY and staged.

- Signature confirmed 2026-12-14 ~05:31 (five minutes after the wipe reboot): `adb devices` empty (no adbd - the fresh
  system carries no developer options; the stale fs had), `fastboot devices` empty, PnP enumerates "Xiaomi Pad 8 Pro" OK.
  That is the 12-12 fresh-system signature: the head-zero killed the stale f2fs and Android rebuilt userdata as a fresh
  filesystem on the 128 GiB partition; the setup wizard is up for the owner. Definitive size proof (df /data ~119 GiB)
  pending the next adb-able boot or the next maintenance session (peek sda34's f2fs superblock geometry).

### pad2 system stage: fully staged and dry-run validated; one physical step left (2026-12-14 ~05:5x)

- The whole system-stage session dry-runs clean (exit 0): `maint-boot map backup store-fresh shared-format boot-a esp check
  maint-exit`. Green checks: store header valid + bound to LBA 37715775 + seed 7e9bd39b (6291456 pages); shared-pad2.img is a
  non-journaled HFSX volume of the partition size (51658752 blocks); ul145-selector-sealed.img is partition-sized, starts with
  ANDROID!, sha a3dd49b0 matches its record; the pair rule passes (selector DarwinBoot bound 13312 MiB >= the ESP's 13310 MiB
  RAM window); GPT = the new tables, sgdisk clean, ESP region matches the backup set.
- Prep done: copied boot-v145-sealed.json + ul145-selector-sealed.img into the per-unit OUT (out/persistent/9bcdfed5/) - the
  session resolves --boot-image and boot-v*.json against OUT, exactly like the ESP record. Fixed a dry-run-only crash in
  store_fresh (maint-session.py): the read-back message sliced a None `got` during a dry run (TypeError); now None-safe, real-run
  behaviour unchanged.
- state['abl'] already matches ABL_EXPECT (unlocked, slot a, slot-successful:a yes, retry-count 6, boot_a 0x6000000). Still, the
  real run must open with a fresh `abl-check` (read-only fastboot getvar) to confirm the LIVE slot state before maint-boot - the
  pad1 12-10 park was a stale/unset slot-success bit, and a dry run cannot see the live value.
- Real-run command (once the tablet is in ABL fastboot), with PIANO_BACKUP_DIR=F:\piano-data\backups:
  (1) `maint-session.py --serial 9bcdfed5 --profile out/profiles/9bcdfed5.json abl-check`
  (2) `maint-session.py --serial 9bcdfed5 --profile out/profiles/9bcdfed5.json --esp esp-pad2-tripleos.img --boot-image
  ul145-selector-sealed.img --store-header out/persistent/9bcdfed5/k273-store-header.bin --shared-image
  private/piano-9bcdfed5/shared-pad2.img maint-boot map backup store-fresh shared-format boot-a esp check maint-exit`
- Blocked only on: the tablet must be in ABL fastboot. The fresh Android has no adb (no developer options on a wiped /data), so
  this is one physical button combo (power off, then hold power+volume-down). Owner action when awake; everything else is READY.
- After the system stage: first macOS boot (attended) -> verify stage -> the acceptance rounds (three cold boots, two
  Android<->macOS round trips, write-then-reboot persistence, normal + hard-reset recovery, single-frame + continuous playback).

### 2026-12-14 owner redirects pad2's layout: Android takes the disk, macOS ~256 GiB at the tail — and a hard no-wipe constraint

- Owner (at work): "macos 256G，剩下全给安卓；安卓放在头部，macos放在尾部" + the constraint: do NOT reset /data — a wipe
  clears the developer options and drops USB debugging (adb), stranding the unattended install. Verified on the unit before
  planning: /data is a fresh 128 GiB f2fs, 14G used, development_settings_enabled=1, adb_enabled=1, adb attached. The plan
  preserves all of it: repartitioning moves GPT boundaries only; it never formats userdata.
- layout_pad2: USERDATA_GIB_MAX 128 -> 1024 (the old "one eighth capped at 128" ceiling refused an owner who wants Android
  to hold the disk; it now bounds only an explicit spec, the default policy is unchanged for <=1TB units). test-pad2-layout
  refusal case 130 -> 1025; test_sku_storage + test-pad2-layout read JSON/headers as utf-8 (the gbk default crashed them on
  this host). Suites green: pad2-layout 24 ok/12 skip, sku_storage 15 ok/1 skip, detect-unit 25 ok/1 skip.
- New table computed + GPT rebuilt from the unit's own stock pins: userdata #34 3632128-190016511 (711.00 GiB), esp #35
  190017536 (2 GiB), macos_data #36 (25.02 GiB, pool 24 seed-locked), linux_rootfs #37 (32 GiB), shared_data #38 (197.48
  GiB), reserved tail 525307 blocks (2 GiB — the builder floor before the backup GPT, the only "rest" not given to Android).
  macOS side 256.49 GiB at the tail. new-primary.bin be9860be..., new-backup.bin e754042e... (1842 whitelisted diff bytes,
  parse-back clean). Profile out/profiles/9bcdfed5.json + private layout-spec synced; stock_gpt pins + userdata_blocks intact.
- THE CATCH (stated to the owner): growing the partition does not grow the filesystem. After the GPT write /data is still the
  128 GiB f2fs inside a 711 GiB partition — Android shows 128G until the f2fs is grown to fill it. That grow (resize.f2fs,
  data-preserving, from the maintenance image where /data is unmounted) is the delicate step and is NOT yet verified on this
  unit (tooling presence + the inlinecrypt/dm-62 layer). It will not be attempted blind.
- Remaining, in order, nothing written to the tablet this session (it still boots its 128G Android, data intact): rebuild the
  pool ESP for the tail LBAs (store 190545727, esp 190017536); device GPT write (the live 128G table is neither stock nor the
  new gpt.json, so the gpt step needs the stock rollback first); verify then run the f2fs grow; system stage (store-fresh,
  shared-format, boot-a, esp) at the new tail; regenerate the write-plan.

### 2026-12-14 pad2 repartitioned to the owner's layout — 711 GiB Android at the head, macOS ~256 GiB at the tail — written and verified; data and USB debugging intact

- Owner layout (2026-12-14): Android at the head takes the rest of the disk, macOS ~256 GiB at the tail, and do NOT wipe /data
  (a wipe drops the developer options and with them USB debugging/adb). GPT written through the maintenance session and verified:
  the live 128 GiB table was rolled back to stock first (the gpt step refuses a live table that is neither stock nor the new one),
  then the new tables were written — backup copy first (gpt-tail.bin e754042e... at LBA 257780731, read back ok), then primary
  (gpt-head.bin be9860be... at LBA 0, read back ok); sgdisk -v "No problems found" with a 2.0 GiB free tail; kernel remapped.
- New extents confirmed by the kernel: userdata sda34 3632128+186384384 (711.0 GiB), esp sda35 190017536+524288, macos_data
  sda36 190541824+6557696, linux_rootfs sda37 197099520+8388608, shared_data sda38 205488128+51767296; all disjoint.
- maint-exit -> ABL fastboot -> `fastboot reboot` -> Android boots clean (sys.boot_completed=1, OS4.0.5.0.XPYCNXM, slot _a).
  /data is the untouched 128 GiB f2fs (dm-62, 14G used / 114G free — identical to before the write); adb_enabled=1 and
  development_settings_enabled=1 both still 1 and adb is attached. Nothing was erased — the owner's data and USB debugging survived.
- NOT done: /data still reports 128 GiB because the partition's f2fs has not been grown into the new 711 GiB extent yet. That grow
  (resize.f2fs, lossless — it rewrites only filesystem metadata, never the owner's data blocks) is the next step and needs the
  maintenance image again (/data unmounted). It is deliberately not rushed unattended: verify the tooling and fs health first.
- Still ahead after the grow: rebuild the pool ESP for the tail LBAs (store 190545727, esp 190017536), the system stage
  (store-fresh, shared-format, boot-a selector, esp), regenerate the write-plan, then the acceptance rounds.

### 2026-12-14 pad2 /data grow investigated — BLOCKED by encryption + no root + no maint f2fs tools; decision surfaced to the owner

- Device returned to Android and re-verified after the maintenance trip: sys.boot_completed=1, /data = the untouched 128 GiB f2fs
  (dm-62, 14G used / 114G free), adb_enabled=1, development_settings_enabled=1, adb attached. Partition layout is the new one
  (userdata sda34 = 711 GiB, confirmed in /proc/partitions: 745537536 KiB); nothing was written to /data.
- The grow (128 GiB f2fs -> fill the 711 GiB partition, lossless) is blocked on every available path:
  * maintenance RAM image: NO f2fs tools at all (resize.f2fs / dump.f2fs / f2fs_io / mkfs.f2fs all absent), and the /data
    filesystem is hardware-inline-encrypted — sda34's first kilobytes read as ciphertext from maintenance (no f2fs superblock
    magic at 0x400), so even a tool could not read it there. dmsetup shows no mapper devices in maintenance (the dm-62/inlinecrypt
    stack is an Android-runtime artifact).
  * Android: online grow (F2FS_IOC_RESIZE_FS) needs root; the unit is stock (adb shell = shell user), and rooting would touch the
    boot images the owner requires stay OTA-clean ("方案不要影响后续AB槽升级安卓系统").
  * wipe + reformat at 711 GiB would destroy the 14G and drop USB debugging (adb) — the exact thing the owner forbade.
- So Android's usable /data stays 128 GiB (the partition is 711 GiB; ~583 GiB sits unused inside it) unless the owner relaxes a
  constraint. Decision surfaced: (A) accept /data=128 GiB, (B) allow rooting to resize (cost: A/B OTA), (C) allow a one-time wipe
  (cost: 14G + USB debugging), (D) other. Awaiting the owner.
- macOS side (next, independent of the /data decision): the pool ESP must be rebuilt for the tail LBAs (esp 190017536, store
  190545727 — the built esp-pad2-tripleos.img still pins the old middle-of-disk 37187584/37715775), then the system stage
  (store-fresh, shared-format, boot-a selector, esp), then the attended first macOS boot.
