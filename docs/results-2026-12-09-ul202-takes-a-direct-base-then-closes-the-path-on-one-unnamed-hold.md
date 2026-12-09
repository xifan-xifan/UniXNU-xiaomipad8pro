# 2026-12-09 ul202 takes a direct base, then closes the path on one unnamed hold

## The set, and what it proved

`ul202-directcomp` (KC `71373df037943d00`, ESP `d57357fdcf80c97c`, head `213da687`) went through the Android door with
no hand at 15:07-15:19 - flag 225, launchd `shutdown -r +1`, HyperOS on adb reading `OS3.0.309.0.WPYCNXM` at 15:09:21,
`adb reboot bootloader`, ABL fastboot at 15:09:33, `phase D ... exit=0` at 15:19:53, live args a match - and answers:

    hits=1 fallbacks=4582 dpu-plan=0 dpu-indeterminate=1 dpu-off=4433      (15:22)
    hits=1 fallbacks=7942 dpu-plan=0 dpu-indeterminate=1 dpu-off=7599      (15:27)

`dpu-plan` went from 4039 on ul201 to zero: the inherited blend words were the whole of the term-5 refusal, and the
first direct base in this project's history was latched (`hits=1`). No crossbar note appeared on this boot.

## The next wall is a hold that takes the name with it

One base, then the next flip returned `kPianoDpuFlipIndeterminate` once and the client has been told `off` ever since
(4433 to 7599 in three minutes). The shape is in the code: any failed step calls `holdDirect`, which sets
`directUncertain = directFailed = true`; the retire path clears `directShown` and `directUncertain` but leaves
`directFailed`, and `requestDirect` answers `kPianoDpuFlipOff` on `state != ready || !smmuOn || directFailed` for the
rest of the boot. So one hold is a permanent stop, and nothing on the console says which of the four terms spoke -
the flush not latching, an SMMU fault, an underrun, or the producer check - because all four return the same code and
`underruns()` consumes the interrupt's bits, so they cannot simply all be read.

The hold's reason now prints once, with the flush word, the latch time, the fault and underrun words, the producer
verdict, the slot and whether a base was shown.

## The pointer round, and the same phase term on the cursor route

`cursor-plane-round.ps1 -Tag lag-c -Moves 6 -Steps 16` on this boot (`logs/lag-c-stdout.txt`, 15:24:27 to 15:25:41):

    plane_moves=168 plane_swaps=206 cursor=+193 quiet-overlay-damage=+193
    6545 swaps flipped (no copy ...), 6 copied;  refusals=direct=1,route-bonded=6
    pointer moved 168 on the panel plane, direct hits +0

The DPU cursor plane moves, the composed path still swaps per move, and the cursor route's own bonding term refused six
times - the same instantaneous line-counter comparison. Twenty readings of both counters through
`machdep.piano_dpu_snapshot` (idle and under ten CPU hogs) put the real distance at 3 to 7 lines of 2310 with the frame
counters equal every time; a single reading inside a busy round read 17 and refused.

`bondedDetail()` therefore samples the pair up to four times and keeps the closest wrapped distance, which is the only
reading of the two that cannot be inflated by the spacing between the accesses.

## Status

Host side: `build-native-piano-dpu.sh` on `mac-lan` all green (snapshot 2777 checks, vblank 31 checks, 7 objects) and
`check-args-defaults.py` 222 rows, 0 failed. Neither change has been on the panel yet.
