# 2026-12-07 evening - the rest of upstream is the pull queue and the Metal lane, and only one item was takeable today

Three upstreams were read again after the v0.2.2 merge: `lenzhang/UniXNU-xiaomipad8pro`, `lenzhang/openarmboot`, and the
pinned sources in `unixnu.lock` plus the Metal bridge manifest. `upstream/main` is still `f51637c9` (tag `v0.2.2`), which this
tree already contains, and `git ls-remote` says that is also the live tip (`main` is 0 behind). The openarmboot pin `64a50606`
is their current `main` tip; their newest work is the TypixDeck, CM5 and Omarchy picker profile, another device. The unread
upstream content is therefore the pull queue, the fork activity, and the pins - and the pins were measured today in
`docs/upstream-pins-2026-12-07.md`. What follows is the queue and the Metal lane.

## The pull queue: eight pull requests, four with content not in main, one takeable

- **Adopted - pull/14 (`44d34968`, opened today): `patches/armcpu/0008-serialize-spi-ipi-configure.patch`.** Secondary cores
  configure SPIs 1008..1015 during SMP bringup and all eight share `GICD_IGROUPR[31]` and `GICD_ICFGR[63]`; an unsynchronised
  read-modify-write can clear a peer edge-trigger bit back to level, and the first software-pended IPI on that core then never
  clears at `ICC_IAR1_EL1`. The report is one core near 3M IRQs/s with both clusters pinned high and
  `PianoThermal::measureClocks()` deadlocked behind it. Its pre-image is exactly our patch chain: applying our `0001`-`0007`
  to ArmCpu at the pin yields blob `28b1f54877f4c548`, the hash in the 0008 header, and 0008 then lands the file on
  `f1f49b20938b9c0d`, its post-image - so this author builds our series, not a private one. The pull request also extends our
  own `tooling/k27/test-armcpu-idle.py` (8 threads, 200 rounds, `IGROUPR == 0x00ff0000`, `ICFGR == 0x0000aaaa`, level mask 0).
  On the desk Mac at `0879316c` `test_spi_ipi_configure_serialized` passes and 5 of 6 tests in the file pass; the sixth
  (`test_darwin_instruction_order`) needs `K27_RECIPE_DIR`, which that shell does not set. Where it can land:
  `k27-inputs.local_series` adds `patches/armcpu` only with `standalone=True`, and the tablet runs the relinked 0085-line
  kernel without the armcpu series - `machdep.armcpu_timer_stats` is absent on it, which is also why an IPI storm cannot be
  measured on this unit. So this is a queued fix with a diagnosis, not a deliverable, until the kernel route works.
- **Already ours - pull/12 (`f374ea3f`), the comma-separated `NativeSandboxGrantProcess` list.** Our equivalent is
  `patches/k27/0090-k27-native-sandbox-grant-list.patch` plus the grant-all form `0094`, and `WifiApple80211.h` carries the
  matching `kShengGrant` rule. Only their host test `tooling/k27/test-native-sandbox-grant.py` is new to us, and it is keyed
  to the file shape of their 0078 (it extracts an added file from that patch and parses its string constants), so taking it
  means rewriting it against 0090. Queued, low value next to our own 0094 evidence.
- **Superseded - pull/11 (`d68159b7`), packaging software AppleKeyStore as an opt-in kext.** v0.2.2 shipped
  `tooling/k27/build-native-apple-keystore-state.sh` and the kext-list row, and this tree has gone past it: it carries
  `PianoKeyStorePolicy.h` and `PianoKeyStoreBridge.cpp`, which their version does not, and a 238-line-newer
  `tests/test_closed_boundary.py`, the file that already models the per-user keybag answer.
- **Already in - pull/10 (`bab82394`), FairPlay 0x899 and the opt-in stack.** `tooling/k27/kext/PianoFairPlayStack.json`
  exists here and `build-native-image.sh` keeps the stack opt-in alongside SoftwareAES 0x899. Their diff against our tree is
  our own later work on `AesRequest.h` and `NativeAES.cpp`, not their content.

## The Metal lane is the one that is genuinely overdue

`docs/upstream-tracking.md` rule 3 rebases the translator at 14 days or 3,000 commits. Measured against the bridge manifest
(`tooling/metal/c179/bridge-inputs/c179.json`), today the numbers are:

| Lane | Our pin | Upstream tip | Behind | Diverged |
| --- | --- | --- | --- | --- |
| translator `steelbrain/metal2vulkan` | `624bab39` | `master`, pushed today | 10,194 | 24 |
| adapter `UniXNU/AdrenoMetal` | `c68f9a1d` | `main`, pushed 12-04 | 243 | 52 |

The bridge carries 76 patches over 82 upstream files, so this is a rebase project, not a cherry-pick. Two reasons to fund it:
the adapter log since our pin reads like our own complaint list - `Create a nonpresenting runtime instance for native scanout`
(`9ea830f`), `O(1) obs3 host_import fast-reject + last_hit cache` with unified frontend `hotDiagBits` (`046d7b7`),
`Avoid repeating pipeline cache import work` (`8288454`) and `Isolate artifacts by runtime build identity` (`7609692`) - and
three shader-cache fixes upstream merged (`8c7f950`, `4676b87`, `6e381bb`, pull requests 63 and 64) are fixes of ours that a
rebase would hand back instead of re-conflicting. `UniXNU/NativeMetal`, which we do not pin, moved on 12-06 with
`Optimize GMEM CSR, range cache clean, hazard tracking, and borrowed PM4 emit` and `Skip unmodified managed NoCopy dcache
cleans`: the parallel route, but the right reading material before any new composition work, which is what the group-alpha
question still is.

## Two corrections found while reading

- The GPU level is not the skin band. The installed image reports `lvl=2 mhz=222 cap=13 cap_mhz=1050 why=demand want=2
  bind=skinband skin_dC=419 skin_ok=1` with `raw_dC=602`: the cap is 1050 MHz and the skin band is satisfied, so the level is
  held down by the demand table (`table=docked`), not by the clamp that yesterday note blamed. The candidate fix is our own
  demand ladder in the R3b level logic, not a thermal change.
- The drift tooling needs the right host: `tooling/upstream/upstream-check.sh` needs `gh`, absent on the Windows host, and
  plain `git fetch` of these repos flakes from the desk Mac, while the GitHub `compare` endpoint answers in one call and gives
  the exact `ahead_by` and `behind_by` used above. Measure there, and re-check Monday and Thursday per rule 2.

## Queue, in the order that buys the most

1. Demand ladder: why the interactive level is 2 while the cap is 1050 MHz (owner lag, desktop and Bilibili fullscreen).
2. Translator and adapter rebase (rule 3 overdue), qualified like a driver change: out-of-process kit, then candidate, then image.
3. Kernel route: the standalone build stops at k27 0058 in `osfmk/console/serial_console.c:534`, and 0058 rewrites the private
   tree pstore block (DBGB to DBGR) that public pinned XNU does not have, so the first blocker is a missing private-tree
   feature rather than a context slip (`logs/ul157-xnu-stage.log` on the desk Mac). Until it moves, armcpu 0008 and the
   0085-and-up k27 series stay undelivered.
4. Rewrite the pull/12 grant-list test against our 0090.
5. The pin items still open from `docs/upstream-pins-2026-12-07.md`: the `GopFramebuffer` snapshot-lock and deferred-swap pair
   against our drag-time flicker, the four `ArmSmmu4K` commits next time the GPU SMMU path is touched, and `Mu-Silicium`
   re-measured before the next EDK II rebuild.
