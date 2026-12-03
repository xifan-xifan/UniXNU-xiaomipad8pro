# 2026-12-04 01:00 the chain went green on the set that ships, and one boot parked cold3 in fastboot

Runs on the installed set `ul95-holdend` (ESP `out/persistent/ul95-holdend.img` `ecf61390...`, frontend 0021,
boot_a `df6d5a18...`), HyperOS untouched (`ro.build.version.incremental = OS3.0.309.0.WPYCNXM` read back at 00:44:50).
Summary: `logs/ul95fixacc2-acceptance.md`, chain log `logs/ul95fixacc2-suite.log`.

## The legs that the goal asks for, all on one chain

| leg | verdict | where |
|---|---|---|
| cold boot 1 (shutdown) | PASS, marker read back, boot guard healthy after 180 s | suite log 00:20:15 |
| cold boot 2 (console reset) | PASS, marker read back | suite log 00:23:39 |
| cold boot 3 (abl) | PASS after the recovery below, marker `052018d8...` read back | suite log 00:38:16 |
| HyperOS -> macOS -> HyperOS, round 1 | both target checks PASS, slot flags printed each leg | suite log 00:38:57, 00:44:12 |
| HyperOS -> macOS -> HyperOS, round 2 | both target checks PASS | suite log 00:44:51, 00:50:06 |
| PMIC hard reset during a live write | PASS, back on the same marker set | `logs/ul95fixacc2-hard1-hard.log` 00:52:01 |
| slot re-arm afterwards | PASS: bit 54 of boot_a in both GPT copies, macOS again | `logs/usb-console/slot-rearm-1204-005202.log` 01:00:34 |

`suite done, failures=0` at 01:00:34. Slot flags across the rounds stayed `unbootable=no`, retry 6-7.

## What cold3 actually hit

The `abl` leg asks ABL for `reset fastboot` over COM5. At 00:24:30 that send produced nothing, and the capture that
started one second later found no CDC-ACM port at all for ten minutes while `fastboot devices` listed the board:

    00:24:29 M wrote: MD5 (.../ul95fixacc2-cold3.txt) = 052018d8... kern.boottime 1796314862   (macOS answering ssh)
    00:24:32 capture start ... 0 port(s) open, 0 byte(s)     (and every 30 s beat up to 00:34)
    00:32:22 fastboot devices -> 7ccdd855  fastboot

`fastboot reboot` alone returned the board to fastboot twice, so ABL was refusing the boot rather than being slow.
The documented recovery is the one `cold-boot-round.ps1` uses for this state, and it worked:

    fastboot -s 7ccdd855 --set-active=a -> Setting current slot to a OKAY
    fastboot -s 7ccdd855 reboot        -> macOS up at 00:36, marker read back at 00:38:16

The slot was still flagged successful when the switcher next read it (`00:39:08 slot a: successful=yes
unbootable=no retry=6`), so this is not the exhausted-budget case of
`docs/results-2026-12-03-the-a-b-retry-budget-ran-out-mid-chain-and-only-a-host-refresh-opens-the-door.md`; it is
one boot that neither completed nor explained itself, and the only witness (the console gadget) was gone with it.
Two boots of the same set before it and six after it came up unaided.

## The owner's 现在就不闪了 at ~00:30 is not a macOS verdict

Between 00:24:30 and 00:34:46 the panel was showing the ABL fastboot screen, so the absence of flicker there says
nothing about the desktop. It stands next to the earlier report at 00:0x on the same set, which the previous file
already treats as state-dependent. The flicker stays open, and the ladder plus `panel-drag-shots` only mean
something while it is reproducing in front of somebody.
