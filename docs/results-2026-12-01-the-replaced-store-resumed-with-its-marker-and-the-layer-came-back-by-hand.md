# 2026-12-01 - the replaced store resumed with its marker, and the layer came back by hand

## What was being chased

The installed store had been left in a state the driver refused to resume, so the ESP carried a one-time switch -
`data-store-replace=0x56780d39` in the ADT tail string, which is only possible now that the builder keeps that key out of the
daily line (`afef28c5`, `tooling/k273/build-k273-esp.py`). The image was `ul53-storefix.img`
(`fdbcef117ecf3a11ec9a5b2d52020a17020983a905a6e48408a8746d6d5a40fe`, `logs/ul53-flash.log`), written to the ESP at 17:47. What
had to be proved was narrow: that a store started over on that switch keeps what the next boot writes to it.

## The switch, and the read-back that settles it

The first boot after the write reported the restart of the store - a new store for seed `b2583ea5`, generation 6, and the header
being built (see `logs/usb-console/ul53-first-com.log`). The boot that follows it is the one that matters
(`logs/usb-console/ul53-b3-com.log:334`):

    NativeRamBlock: Data store state 2 (1 blank, 2 resumed, 3 fresh, 4 failed, 7 kept), header 0,
    first LBA 117735999, 6291456 pages, direct 1, seed b2583ea5, store seed b2583ea5, flags 2,
    generation 6, present 480630

`state 2` is `resumed`, `present 480630` is the pages it found on the partition, and the marker written during the previous boot
came back unchanged: `/Users/piano/Desktop/ul53-store1.txt`, md5 `4886d2667b82969d9e45734982fcbfaa`, read over the COM6 user
pipe with `md5`. The write path is alive on the resumed store - `machdep.piano_data_io` went from
`store_wr=35689/4860063us` to `store_wr=56400/7387364us` between two reads eleven minutes apart, `errors=0`, `state=2`,
`generation=6`. The switch itself is one-shot: it names the old seed `0x56780d39`, which is no longer the store's seed, and it
is gone with the daily entry that goes back on next.

`/private/var/db/piano-wifi/profile` (48 B, root:wheel 600) survived on the new store, and Wi-Fi came up on its own: the join
was handed over 35 s after the boot and the restart after a failed level finished 45 s in, `en0` active on 192.168.31.98
(`machdep.piano_wifi_join: set (generation 1) ... source file`). So the join-profile loss recorded an hour earlier was the
missing file, not the radio.

## What a fresh store costs, and the recovery that worked

Everything the layer had installed onto Data went with the old store. The boot-seeded set was all that remained: 14 files in
`/Library/LaunchDaemons`, 17 in `/usr/local/libexec`, no `com.unixnu.piano-sshd`, and no `/var/root/.ssh/authorized_keys` -
`piano-sshd` waits for that key and nothing else starts 2222, so the ssh path every daily script uses was dead. Recovery, in the
order that worked:

1. The Mac served the last staged bundle unchanged: `out/userland/live-ul47h/userland-update.tar`, 993,280 B, sha256
   `c0797fa2154d1595b14ee703dd2f624fa0d1d9c40dc18cdbfaa39a9d74e31269`, over `python3 -m http.server 8000 --bind 192.168.31.183`
   (docs/userland.md 7.3 names the USB link; the LAN works the same and the board was already joined).
2. The board pulled both files through the COM6 user pipe with `curl`, and the sha matched byte for byte.
3. `sh apply-update.sh` replaced `/private/var/piano/userland`, and then its last step failed:
   `nohup: can't detach from console: No such process` - under `pianousb-shell` there is no console for `nohup` to detach from,
   so `install.sh --live` never started (the unit counts stayed 14/17 and `live.log` held only that error).
4. `sh /private/var/piano/userland/install.sh --live` in the foreground finished in about 15 s: 23 LaunchDaemons, 25 files in
   `/usr/local/libexec`, `com.unixnu.piano-sshd: loaded in system`, and the staged session hold
   (`com.unixnu.piano-display-hold`, loaded in `gui/501`) instead of the hand-installed copy.
5. The authorized key went back the same way (`/var/root/.ssh`, 700, `authorized_keys` 600, 95 B), `launchctl kickstart -k
   system/com.unixnu.piano-sshd` put sshd on 2222, and ssh from the host is back. The host keys are new because the store is
   new, so the host's `piano-known-hosts` had to be cleared once.

Worth carrying: `apply-update.sh` cannot be the last step of a layer update that arrives over the user pipe, and a store that is
started over is a full userland reinstall - both belong in the write plan for any future `data-store-*` switch.

## Next

The daily set goes back on (`ul47-backlight.img`, `42f09c8423620107656b9d96f9c75fd2659a1568e0ce1f4dac8666d8703464d3`) with
`tooling/native/esp-write-round.ps1 -Tag ul54`, and the acceptance chain - three cold boots, two round trips, Data read-back
after a write, normal reboot, hard reset during a write - runs against the fixed store with `overnight-suite.ps1 -Prefix ul54h`.
