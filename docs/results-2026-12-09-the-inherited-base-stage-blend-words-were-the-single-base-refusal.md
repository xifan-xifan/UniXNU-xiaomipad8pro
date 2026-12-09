# 2026-12-09 the inherited base-stage blend words were the single-base refusal

## What ul201 was built to answer, and what it said

`ul201-directcomp` (KC `023a96691efc6982`, ESP `9f8ebfc31ebf9b3d`, head `ee5879e2`) went through the Android door
with no hand: the flag armed as 225, launchd `shutdown -r +1`, HyperOS on adb at 14:05:00 reading
`OS3.0.309.0.WPYCNXM`, `adb reboot bootloader`, ABL fastboot at 14:05:11, the maintenance image re-read its own span,
`slot-retry-count:a = 5` and `slot-successful:a = yes`, macOS live at 14:16 with `live args: MATCH`. The first ESP
call passed a path instead of the bare image name and left `phase D ... exit=5` in `logs/ul201-android-door.log`;
rerunning `esp-write-round.ps1 -ESP ul201-directcomp.img -FromAbl` is what wrote it.

The note it carried fired once, as designed (`logs/usb-console/resident/com-1209-1416.log:6041`):

    PianoDpu: direct base refused by the crossbar: term 5 active 1 changed 1 cursor-quiet 0
             bonded[term 0 a 0 b 0 phase 0 period 0 hsync 0 total 0]

`term 5` is `overlay::matchesSingleBase` (`DpuOverlayPlan.h`), reached after the compression term (`format=0`), the
lease (`acquired`) and the bonding term (sub-term 0). By 14:19 the driver had counted `dpu-plan=4039` refusals and
`hits=0`.

## The bonding term is not this panel's obstacle

`machdep.piano_dpu_snapshot` re-reads the registers on every call, so the two INTF counters could be sampled
without a new kernel - twelve samples at idle and eight more under ten `yes` hogs:

    frame 39641 line 490 | frame 39641 line 493      frame 44557 line 1296 | frame 44557 line 1299   (under load)
    frame 39889 line 2275 | frame 39641...            frame 45343 line 1653 | frame 45343 line 1659

Every sample agrees on the frame counter and differs on the line counter by 3 to 7 lines of 2310, at idle and under
load. The 17-line reading at 14:16 (1003 against 1020) is the outlier, and it is why the phase term was suspected:
`bondedDetail()` reads the pair once, and `kBondPhaseLines`-style thresholds are not the problem here.

## The word that refused

The same snapshot prints the live base stage, and it disagrees with the plan on the blend op and the const alpha:

    cursor LM0: stage 5 fg-src 00004140 op 00000400 alpha ffff0000    (live, read 14:16 and again 14:34)
    makePlan:   stage 5 fg-src 0x4140     op 0x100     alpha 0x03ff0000

`matchesSingleBase` compared those words raw, so an inherited crossbar could never match its own plan: ABL stages the
base src-over-dst with a 16-bit const alpha, the driver stages src with a 10-bit one, and both leave an opaque layer.
Note the driver's own cursor stage reads `op 00000600 alpha 03ff0000`, i.e. the plan's encoding, because the driver
wrote it - the divergence is only on the stage it inherited.

## Change

- `DpuOverlayPlan.h` names the inherited words (`kBootOpaqueBlend`, `kBootForegroundAlpha`) and accepts either on the
  base stage; every other stage still has to agree with the plan exactly.
- `matchesSingleBaseDetail` reports the first word that disagreed as `{which, addr, want, got}` - the same treatment
  the bonding term got yesterday - and `matchesSingleBase` is now a wrapper. `DirectPlanMiss` carries it and the
  one-shot note prints `match[which N addr 0x... want 0x... got 0x...]`.
- `tests/dpu_overlay_plan_host.cpp` builds the crossbar word by word from the plan and asserts the three cases the
  panel has shown: the plan's own words pass, ABL's words pass, and a foreign blend refuses by naming its register.

Host side: `build-native-piano-dpu.sh` on `mac-lan` - flip, overlay plan, DP scanout, slice interactions, snapshot
(2777 checks), vblank client (31 checks, 0 failures), 7 objects; `check-args-defaults.py` 222 rows, 0 failed.

## Not verified on hardware

Accepting the inherited blend words is host-side only. The next set has to show `hits>0` and, if it does not, the
note now names the word that still refuses.
