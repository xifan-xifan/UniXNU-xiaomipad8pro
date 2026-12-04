# Writing ul105 to the ESP on this unit: what is on the medium now, the one command, the way back

`WRITE-PLAN.md` describes the 2026-11-20 candidate layout and predates everything that was actually written. This file is the write plan for the
only persistent write still open - putting the locked candidate set `ul105-restartwdt` where the daily set now sits - and it reads the device's
own session state (`out/persistent/session/state.json`, written 12:17 by `tooling/persist/maint-session.py`) rather than a remembered layout.

## 1. What the unit holds now

    ESP, LUN 0 partition 37 at LBA 124289792 (1 GiB, 4 KiB sectors)   ul102-rootuuid.img   fbd8683f353d893f...   (state: esp_written)
    boot_a (LUN 4)                                                    selector, 624535ff... (state: boot_a_written, selector_write_sha256)
    slot-success bit 54 + the two CRCs on LUN 4                        written today        (state: slot_success_written)
    Data store linux_data, LBA 117735999-124027647, seed b2583ea5...    bound to that LBA    (state: store_new, store_replace)
    verified backups, set persistent-boot-20261204-121135-mfopty91      lun0 GPT both copies, boot_a, boot_b, vendor_boot_a,
                                                                        init_boot_a, linux_rootfs-tail-esp (1073741824 B, sha256 9b3b55b70a8d1af5..., verified True),
                                                                        linux_rootfs-store-header

`ul105-restartwdt.json` puts its ESP at the same `first_lba` 124289792 with the same 262144 blocks, so the geometry is unchanged and the FD that
takes today's ESP takes ul105's too - the `boot-a` gate in `maint-session.py` (an ESP that needs a newer FD series is refused until `boot-a`
writes that FD) is not in play, and no Android boot partition needs touching. The only differences from what is on the medium are the kernel
collection (k27 0081 to 0082, `935c0ea8...`), the ADT boot-arg tail, and ul105's own trust cache being unchanged.

`store_matches_esp: false` in the state file is the expected value for this install, not a warning: the flag is set false on purpose when the
store is on another partition (`maint-session.py:1768-1771`), and the check that then governs is the LBA-bound store, which is what
`write_esp` demands of a 27.3-only ESP through `need_bound_store` (`:2014-2016`).

## 2. The write

The tablet has to be in ABL fastboot, which today means the owner's power-button cycle; every other step is unattended:

    python tooling/persist/maint-session.py abl-check maint-boot map backup esp-final check maint-exit \
        --esp ul102-rootuuid.img --esp-final ul105-restartwdt.img

`abl-check` reads product, unlock state, current slot, slot-success and battery without writing. `maint-boot` RAM-boots the maintenance image,
`map` re-reads the partitions from the tablet, and `backup` re-reads each region it is about to write *as it is now*, so the ESP region's
`before` bytes come from this boot and not from a five-day-old copy; `esp-final` is `write_esp(--esp-final)`, dd with `conv=fsync`, then the
tablet drops its page cache and re-reads the region for its own SHA-256 against the image's. `check` then re-runs the bound-store and ESP
reads, and `maint-exit` returns the tablet to ABL so the acceptance pass starts from a cold boot rather than from the maintenance session.
The ESP region is 1 GiB, so `backup` plus `esp-final` is a few minutes of USB transfer each; nothing here asks the owner a question.

`--new-backup` is deliberately absent: today's set is current for the Android-side partitions and a new set does not retire the old one.

## 3. The way back

    python tooling/persist/maint-session.py rollback esp-final

`ROLLBACKS['esp-final']` is `ROLLBACKS['esp']` (`:2193`): the verified `linux_rootfs-tail-esp` bytes go back through the same write-and-read-back
path, which is ul102-rootuuid - the set that booted the desktop today. `boot_a` and the LUN 4 slot bits are untouched by this write, so the
selector that brought the machine up this morning stays valid, and its own rollback (from `boot_a.img` in the same set) stays available if a
later step ever needs it. Rollback order matters only when an FD series is involved, which it is not here.

## 4. What has to be green after it, and by whom

The write proves bytes on the medium; it does not boot the machine. `tooling/native/resume-and-accept.ps1` with the locked set, graded by
`tooling/native/acceptance-summary.ps1`, is the only thing allowed to call a row green, and the rows this unit still owes are the ones the
objective names: three cold boots from the written ESP, two full macOS-to-HyperOS-and-back rounds with `ro.build.version.incremental` read
back as `OS3.0.309.0.WPYCNXM` on the Android side, a file written into Data and read back after a restart, recovery from a normal restart and
from a PMIC watchdog reset, and the daily rows (refresh, touch axes and the touch being there at all, the fullscreen leg with its sound, the
new flip A/B, and the page's own bar on the panel). Until each has its own line in `logs/<tag>-acceptance.md`, it is not done.
