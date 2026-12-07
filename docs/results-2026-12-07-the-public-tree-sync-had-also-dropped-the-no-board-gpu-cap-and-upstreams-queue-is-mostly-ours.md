# The second thing the public-tree sync ate was the no-board GPU cap, and what upstream really still has that we do not

Measured 2026-12-07 on the desk Mac and this checkout, while trying to get a kernel collection out.

## 1. A second loss of the same class, and it was the bigger one

`4c190908` (2026-12-05 16:05, `video: keep the GPU guard working from the tsensors when the skin pair is lost, at a level the
boot names`) added five things: `noBoardLevel`/`noBoard`/`boardLost` and the clamp in `A830R3bThermal.h`, the
`gNoBoard` word and the two `adreno830_*_no_board()` entry points in `Adreno830Start.cpp`, the
`machdep.piano_gpu_noboard` sysctl and its `piano-gpu-noboard` boot argument in `board/PianoA830.cpp`, the `no-board`
cause name in `A830Bind.h`, and `tests/test_r3b_noboard.cpp`.

`e6b67916` (2026-12-07 11:00, the sync with the tree v0.2.1 was built from) reverted all four source files and kept the
test. Every line those four files gained in `4c190908` was absent at `HEAD` (2/2, 15/15, 8/8 and 23/23 by added line), and
`noBoardLevel` existed nowhere in the tree but the test and a scratch script. The consequence was not cosmetic:
`run-a830-host-tests.py` could not compile `test_r3b_noboard.cpp` (no member named `noBoardLevel`), so the Adreno830 host
suite -- the gate `tooling/k27/build-native-piano-a830.sh` runs -- was red, and every collection build died there
(`logs/ul154-kc.log`: `Error: Adreno830 host tests failed`). The PianoTouch loss recorded this morning was the same failure
mode, two weeks older.

Restored and resolved against the code that moved under it: the reference now goes through `observeBoard()` (the
gpu-thermal-latch refactor), the skin branch keeps `skinTable>=1` and `bandLevel()` (the docked-band work) rather than the
`skinTable==1`/`Docked[band-1]` of December 5, and the qualification round's `R3b LV` line reports `noboard=%u` beside its
profile and mode columns. One deliberate change of our own: `machdep.piano_gpu_state`'s hold reason 2 (`!boardUsable`) is
suppressed while the no-board guard is running (`Adreno830Start.cpp`, `!t.boardUsable && !t.boardLost`), because a board
feed that is deliberately worked around is not the reason the guard is holding.

What the guard is for, in the author's words from the restored comment (`board/PianoA830.cpp:2281`): with the knob at 0 --
the old latch -- "a stale skin feed ... pins the Adreno at its floor for the rest of the boot, which is what a stale skin
feed did on the warm-reset boots of 2026-12-05"; a level (9 = 734 MHz, Android's own bound for an unreadable skin sensor)
"keeps the GPU working from the tsensors instead and lets the die ladder run under it". That is a candidate for the
floor-level GPU behaviour seen after warm resets, so it is on the list of things the board has to re-measure, not a claimed
fix: `machdep.piano_gpu_noboard`, `machdep.piano_gpu_state`'s `why` and `noboard=` in the `R3b LV` line are the instruments.

Host gate: `tooling/k27/run-a830-host-tests.py` on the desk Mac -- see section 4 for the numbers. Args governance had to be
re-pointed at the new line numbers in `board/PianoA830.cpp` (8 rows, +13 to +15 lines), which is what that checker tells you
to do when code moves; `check-args-defaults.py` is back to `221 governed defaults checked, 0 failed`.

## 2. `--switcher` was gone from the 27.3 ESP builder

`dda76f3a` ("taking upstream package and tooling trees") dropped the `SWITCH_ACTIONS` constant, the `switcher` parameter of
`config_text`, the `--switcher` option, the record field and the menu read-back check, and left only the single
`id = "android"` action (`ANDROID_ACTION`, now behind `--android-entry`). A built ESP therefore had no
`android-default`/`macos-default` menu actions, which is the whole Android -> macOS -> Android acceptance leg. All five
pieces are restored (`tooling/k273/build-k273-esp.py:89`, `:226`, `:278`, `:779`, `:880`, `:903`), with `--switcher`
implying the HyperOS action, and `tooling/persist/test-k273-only.py` now builds twice: with `--switcher` it requires
`android`/`android-default`/`macos-default` among the menu actions and the `switcher.entries` field in the record, and
without it requires the opposite. Both cases pass on the desk Mac.

Still required before an ESP with `--switcher` can be trusted on the board: the FD has to carry
`firmware/patches/unixnu/0003` (`tooling/switch/check-fd-patch.py`) and `boot_a` has to be packed with the selector
(`tooling/switch/pack-selector.py`); the record's `switcher.needs` says so and `switcher.bootflag_write` records whether the
entry's line asks the UEFI to write the SDAM byte at all.

## 3. Upstream, item by item, against what this tree actually holds

The scan in `docs/upstream-pins-2026-12-07.md` compares each pin with its upstream branch. Pin != our code: this checkout
vendors most of those sources as `package/*` and patches others, so several of the ranked "take" items are already here, in
our own form. Checked today:

| Upstream item | Verdict today |
| --- | --- |
| `ShengUfs c1ec2b5` (do not invalidate a write's data after the command) | Already ours and stronger: `package/NativeUfs/RootCommands.h:367` invalidates only `direction == 2 && dataBytes && !dataSynced` and times it (`kUfsPerfInval`). Nothing to take. |
| `ArmCpu 7620b651`, timer PPI priority | Already ours: `patches/armcpu/0004-timer-ppi-priority.patch` writes the same 0x60 byte, derived from SM8750's virtual timer PPI 11 (INTID 27) instead of a hardcoded 0x418 word, gated by `armcpu-timer-priority`. |
| `ArmCpu 7620b651`, boot SPI-IPI configuration done once on the boot CPU | **Genuinely new.** Our series still lets each core run `spiIpiConfigure` in `initCPU`, sharing GICD IGROUPR/ICFGR words. Our `0007-masked-spi-attach.patch` already has the mask-and-wait primitive, so this is a small patch 0008. Queued for the collection after this one, not folded into a build that is already running. |
| `GopFramebuffer` snapshot lock, slot pinning, 120 Hz latch-up escape | Cross-check only. `gSnapshotLock` and `NativeSnapshotPin.h` have no counterpart here: our display kext (`package/NativeGopDisplay`: `GopTimedPresent.h`, `GopSwapTickets.h`, `GopShot*`) is a different base, so the drag-time flicker has to be read against our own swap-ticket rules. |
| `Ath12kWifi` SAE/TKIP (`2f8786b` NIST P-256/384/521, `7163fc8` station backend, `5b0778d` control payloads) | Not a cherry-pick. Upstream restructured into a userspace supplicant (`userspace/nw_supplicant_frontend.c`, `nw_crypto_ec.c` at 1180 new lines, its own build/prepare tools). Our Wi-Fi is new code with its own supplicant (`package/PianoWifi/UPSTREAM`: "new code for UniXNU-piano"; `tooling/native/piano-wifi-supplicant`, 1606 lines), and it joins the WPA2 network the board is on today. Taking SAE means adopting their supplicant wholesale and re-validating the WPA2 path -- a project, not a queue item, and it does not block anything that is broken. |
| `QcaBluetooth` LE event mask, UART-clock control bytes | Their driver. Our `package/PianoBluetooth` has no Type 0 LE event-mask path to align. |
| `ShengUfs 8f7ea0f2` multi-UPL contiguity for the Wi-Fi DMA window | Only exists to serve the Wi-Fi driver above; no effect until that port happens. |
| `ArmCpu`/`uefi-sheng`/`Mu-Silicium` pin bumps | Not taken. `AGENTS.md` forbids editing `unixnu.lock`/`feeds.toml` outside a task that asks for it, and the plan says a locked, reproducible set -- upstream R16 moves several sources as a unit, which is exactly the mid-debug churn the plan rules out. |

Net: the only thing in upstream's queue that this tree lacks and can take cheaply is the boot SPI-IPI serialization. The
other two real gaps (SAE, the display snapshot rules) need design work against our own bases, and the pin-level drift is
intentional.

## 4. Verification

- `tooling/persist/test-k273-only.py` on the desk Mac: all cases `ok` including the four new `--switcher` ones.
- `tooling/k27/run-a830-host-tests.py` on the desk Mac after the restore: recorded in `HANDOFF.md` when the run finishes
  (the four `test_sha256 gen80000_*` and `test_a830regs` are the suite's own documented KNOWN rows).
- `tooling/k27/check-args-defaults.py`: `221 governed defaults checked, 0 failed`.
- Not run on the board: the no-board cap itself (`machdep.piano_gpu_noboard` with a stale skin feed), and a warm reset after
  a long desktop session, which is the condition the guard exists for.