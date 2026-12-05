# The switcher menu rebuilt on the installed line (ul128-switcher), and the FD question closed by hash (2026-12-05, built on mac-lan, nothing flashed)

The tablet-menu acceptance rows can only go green on a set whose ESP carries the three boot-flag actions, so the installed
line got its own switcher build rather than a re-used one from the ul18/ul19 era. Built on `mac-lan:~/Codex/upstream-tip`
against the record of the set the board is actually running:

```
PIANO_UNIT_PROFILE=out/unit-profile/piano-7ccdd855-shim.json python3 tooling/k273/build-k273-esp.py \
  --base out/persistent/ul127-noinject.json --entry macos --name ul128-switcher --root-part linux_rootfs \
  --kc out/k27/kc-ul125-adcwatch-door.bin --adt out/adt/piano-k27-ul113a.adt --switcher \
  --expect-seed b2583ea517732505 --expect-store-lba 117735999 --expect-store-part linux_data
```

`out/persistent/ul128-switcher.img` 1,073,741,824 B SHA-256 `d68df6a71da5d0bdcba29fe47310eb72867c6d1f9e209203818bdd03aa88c496`:
entries `['macos', 'macos-diag', 'fastboot'] + switcher + actions`, the `macos` entry byte for byte from `ul127-noinject.img`,
store on `linux_data` LBA 117735999-124027647 bound, seed `b2583ea517732505`, dropped 0 files of the base. Its record carries
`switcher.entries = [android, android-default, macos-default]` and `bootflag_write: true`. `check-daily-args.py` PASS, and all
seven image carriers CARRIED at the same offsets as the installed image. So this is one variable: the menu, on top of the set
the board runs today.

## The FD already has the menu, and grading the wrong file is what made it look otherwise

`boot-v6-sealed.json` names the FD inside the installed `boot_a` as
`cd43d32783abd8656a71ca32c93222af1bd1aff86f3587127c6a97f4db2941f9`, which is `mac-lan:~/Downloads/XiaomiPad8Pro-Ubuntu/unixnu-research/Mu-Silicium-piano/Build/pianoPkg/DEBUG_CLANGPDB/FV/SILICIUM_UEFI.fd`
(built 11-28 02:17; also mirrored as that tree's `out/fd/piano-uefi-A-bundled.fd`). `tooling/switch/check-fd-patch.py --fd` on
that file: five PASS, including `built FD contains menu dispatch for android / android-default / macos-default`. No firmware
rebuild is needed for the tablet menu.

The same checker FAILs the three dispatch rows for the copies that happen to sit in this Windows tree
(`out/fd/piano-uefi-A-bundled.fd` `44531624219cf0a2...`, `out/persistent/piano-uefi-mac-full.fd` `3fcc84291a42275c...`,
`out/persistent/piano-uefi-mac-built.fd`), and those are older builds - 11-25, three days before the FD that is on the board.
An FD graded by name rather than by hash therefore reads as "the menu cannot be dispatched" on this machine tonight, which is
the opposite of the 11-29 result. Grade the FD named in the boot image's own record.

## What the tablet menu still needs, and what was deliberately not done

`--switcher` puts the actions in the ESP; dispatch needs a `boot_a` packed by `tooling/switch/pack-selector.py`, and the
sealed candidate of record is unchanged: `out/persistent/boot-a-combined-ul18-sealed.img` 100,663,296 B
`624535ffcbb689403b296dffe7866f5834d41364040feb0a069bc329ae6e9cd2`. An unsealed `boot_a` is not an option on this unit -
`docs/results-2026-11-28-unsealed-boota-and-the-esp-that-never-answered` records ABL bouncing it back to fastboot in about
6.4 s because the partition must carry a vbmeta struct.

Nothing was flashed. Writing `ul128-switcher.img` to the ESP changes the installed set, and the `ul127acc` acceptance pass is
mid-flight, so the pair goes on as its own set with its own cold boots and switch rounds. The rollback pair stays what it is
today: macOS `boot_a` `df6d5a18f27054e6...`, Android `boot_a` `7c444a2d6aa930cd...`, and the ESP read-back that
`esp-write-round.ps1` keeps before a write. The FD inside both the installed image and the selector candidate is the same
`cd43d327`, so ABL fastboot itself is not being changed by this pair - the door back to a known-good write stays open.
