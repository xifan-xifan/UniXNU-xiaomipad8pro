# A quiet console still names no plan refusal, and the marker crossed a boot for the first time (2026-12-11)

`ul222-quietconsole.img` (`3dfae6e218f8977af0912f3761924cecdbf051edc2ef618c8b07ddc366a8c12a`) is `ul221-directflip` minus one
argument: the same kernel cache (`kc-ul220.bin`, `63edba25...`), the same ADT (`c7405be7...`), and `piano-union-trace=1` gone, so
that what the DPU says is no longer pushed out of the console ring by 484,557 union trace lines. Written 01:53:17 through the
fastboot door (erase plus the 273.3 MiB span `b0ebad50...`), `live args: MATCH` at 01:55:15.

## 1. Data persistence crossed a boot, which no earlier round on this line had graded

The round wrote `/Users/piano/Desktop/ul222-pre.txt` at 01:53:07 (`md5 5858ce23239a4cb0e918d6cc2e84f95b`), went into ABL over the
console, rewrote the ESP, and rebooted. At 01:55:15 the same path answered the same hash. Rounds that start in ABL cannot grade
this (`esp-write-round.ps1 -FromAbl` writes its marker after the boot and says so), which is why the item had stayed open through
ul216-ub221.

## 2. The console is quiet, and the two refusals still do not speak

The 420 s first-boot capture holds zero `piano-union: lookup` lines, and zero lines from the direct route: no `direct base refused
by the swap shape`, no `... by the crossbar`, no `RGB scaler refused`, and no `direct route closed` / `still closed` at all. The
counters moved anyway:

    hits=3  fallbacks=3886  dpu-off=3573  dpu-plan=14  dpu-fence=4  dpu-stale=1  dpu-indeterminate=5   (uptime 7 min, idle)

So `dpu-plan` is not being answered by the sites instrumented, and `dpu-off` is not coming from a closed route: `dpu-off` only
answers `kPianoDpuFlipOff`, and the route has never been declared closed on this boot (`toBoot` 8, all of them ordinary retires,
none a hold). What is left is the state test in front of `requestDirect()` - `state != State::ready || !smmuOn` - and the display's
own decision not to ask: `fallbacks` 3,886 against `hits` 3 says the base handoff has taken three frames in seven minutes.

## 3. A content animation, measured with no hand on the glass

`caffeinate -u -t 30` to wake the panel, then `kill -9 Dock` (the Dock comes back on its own and redraws). In 12 s: 11 offers, 11
flips, 0 CPU copies, 0 GPU-presenter frames, `hits` unmoved, and `PianoA830` reporting `GPU SLP` with `submitted=0` through the same
window. The same probe on `ul221` three hours earlier produced 28 offers of which `dpu-plan` refused 27, so neither boot shows a run
of content frames; the difference between the two is which counter absorbed the refusal, not how many frames arrived.

Idle on this boot the DPU flipped 1,712 times in one 60 s window (2,489 by minute four) at `latch mean 5.2 ms`, while
`NativeGopDisplay: late boost` counts 105 fence waits of 3,000 us or more (28 boosts begun, 120 boost requests taken, 0 refused). The
panel itself runs 120 Hz live. Frames that arrive are zero-copy; the complaint left is how few of them arrive, and the fence waits in
front of those.

## 4. The retry budget falls one every boot, and flashing the ESP does not refill it

`slot-retry-count:a` went 6 to 5 to 4 to 3 across four macOS boots with `slot-successful:a: no`, and `post slot-retry-count:a = 4`
after the `erase esp` plus `flash esp` of this round: the earlier note that "every `fastboot flash esp` re-arms it to 6" was wrong -
the re-arm seen on ul221 came from the `--set-active=a` that the round runs when the budget reads 0. At 02:00:55 `slot-rearm.ps1` was
run for `slot-success-crc` (bit 54 of `boot_a` in both GPT copies, both GPTs backed up first), with the maintenance shell now waited
for 420 s (`deb46586`); its result is in the next HANDOFF entry rather than claimed here.
