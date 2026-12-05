# 2026-12-05 - the silence came back because the running set never had the fix, and a rebuild of this line cannot pass its own store guard

Two complaints came back from the owner's bilibili session (fullscreen transitions choppy, sound gone after a few of them; the
player's white controls invisible until the pointer is on them, glass effect offered as the suspect). Neither is a code regression,
and the second one has now been measured out twice. The third thing this round found is bigger than either: the ESP rebuild that
would drop the answered display arm is refused by the tooling that writes the Data binding.

## 1. The silence: the installed set predates the fix, so the fix could not have been what walked off

`out/persistent/installed.json` is `ul113-budget.img` (written 01:58 on 2026-12-05, sha `9f0af413...`). Its payload predates the
late-stop fix (`e10d8197` here, `4343a1ae` on the build line), so `AudioLive.c` on the unit still counts late stops for the whole
boot: three transitions spread over an evening, each with healthy playback in between, and the speaker path is `OFF for this boot`
(`docs/results-2026-12-05-three-late-stops-in-an-evening-took-the-speaker-off-for-the-boot.md`). The fix is in
`out/persistent/ul122-audiolarun.img` (`c5a62359...`), graded `late-stop-run: CARRIED` by `check-image-carriers.py` and staged in
`logs/ul122c-arrival.log` for the next ABL window. Nothing here is verified on the unit: the round that would prove it
(`fullscreen-audio-round.ps1 -HealS 25`, acceptance row `a silence after a fullscreen stop does not hold for the boot`) is waiting
on the board, as is `the driver keeps feeding the speaker through the churn`.

## 2. The white controls: the page asks for 0.8 white with no glass, again

The probe re-read of the real page still says `opacity:1`, `color rgba(255,255,255,0.8)`, `fill rgb(255,255,255)`,
`backdrop-filter none` on `[class*=bpx-player-ctrl]`
(`docs/results-2026-12-04-the-page-asks-for-0-8-white-with-no-backdrop-filter-and-our-own-mute-latch-never-lets-go.md` section 1),
and Reduce Transparency reaches AppKit visual effects only (`docs/drivers/soft-metal.md` section 11). So the owner's glass guess is
answerable without the board: turning glass off cannot change what the page asks for. What is left is the coverage exponent
(`pulse-controls-check.ps1 -Ramp`, slope 2 = alpha multiplied twice) and the element-fullscreen layer order, and both need a panel.

## 3. The frame cost that is still being paid, now named at the gate

`native-gop-display-damage=0` rides in the line of `ul114-touchinject` and `ul122-audiolarun` and is in the installed entry
byte-for-byte through `ul112-damage0`; it puts every ordinary frame through the whole-frame copier instead of the dirty-region
flip. The arm answered its own question negatively, so this is speed bought for nothing. `configs/daily-boot-args.json` now lists
it as a forbidden name at `severity: cost`: `check-daily-args.py` prints `ARM` and adds `(carried cost: native-gop-display-damage=0)`
to the verdict line the writer logs, but does not refuse the record - see section 4 for why refusing it would have held the audio fix
in `ul122` as well. Any other answered arm, or a daily knob a rebuild dropped, still exits non-zero.
`tooling/native/flip-rate-ab.ps1` (the flip-versus-copier verdict for a churn) is built and is not wired to the table yet.

## 4. The blocker: no rebuild of this line passes `check_store_size`

Asked the packer for exactly this change - `--base out/persistent/ul113-budget.json --entry macos --root-part linux_rootfs
--adt ... --kc ... --arg piano-touch-inject=1 --drop-arg native-gop-display-damage --expect-store-lba 117735999
--expect-store-part linux_data` - and it refused before touching a byte:

    a Data store on linux_data needs data-store-lba=117998394 (its window for this 25769803776-byte seed), not 117735999

`common.k273_store_first` is `DATA_LAST + 1 - RESERVE_BLOCKS - store_blocks`, with `DATA_LAST = 124552186` and
`RESERVE_BLOCKS = 1024 * 256` in *both* trees (this HEAD and the build tree at `1f475012`), and `installed.json` records the seed's
`store_blocks = 6291649`, which gives 117998394. Every set from `ul112-damage0` on binds 117735999 instead, which implies a window
of 6554644 blocks - and that window under the same constants gives 117735399, not 117735999 either. So the value the working line
carries is not this revision's formula for any whole-GiB seed, and the guard will either refuse every rebuild or, if it is satisfied
by the formula, move the store to a place NativeUfs has never had one.

That is not a reason to bypass the guard. The store is the thing the guard exists for, and Data read-back across a reboot is an
acceptance row still open (the owner's own report that the account password `123456` stopped being accepted is a reason to read the
store headers, not to move them). What settles it, in the same ABL window as the `ul122` write and before any rebuild:
`maint-session.py k273-store` reads both store headers, and `fastboot getvar partition-size:linux_data` pins the geometry. Until
then, no ESP rebuild of this line.

Windows cannot pack an ESP at all (`build-esp.py mtools` needs `mmd`/`mcopy`, absent), so this was tried on the build Mac, where the
inputs are: `kc-ul122-audiolarun.bin` (`1326043a...`, sha verified identical after the copy) and `piano-k27-ul113a.adt`.

