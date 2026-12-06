# The selector image booted from RAM leaves no channel, so the pass the write is gated on cannot be taken unattended

`docs/write-plan-2026-12-05-ul128-switcher-and-selector-boot-a.md` section 1 item 5 gates the `boot_a` write on a write-free
R1 pass: `fastboot boot out/persistent/boot-a-combined-ul18-sealed.img`, macOS comes up on the installed store, and
`machdep.piano_bootflag` reads back at 0. This is what happened when that pass was taken, on the boot that had just
finished a fourth cold start.

    00:31:19 | image: 624535ffcbb689403b296dffe7866f5834d41364040feb0a069bc329ae6e9cd2 (matches the write plan)
    00:31:20 | marker: 56cfda0228ad8966cfc658435e0b60d3 at epoch 1796574681
    00:31:32 | fastboot: product: piano
    00:31:35 | booting from RAM (this writes nothing): Sending 'boot.img' (98304 KB) OKAY [ 2.527s] Booting OKAY [ 0.285s]
    00:43:22 | FAIL: the RAM boot landed in nothing instead of macOS after 700 s
    00:43:22 | putting the board back on the installed boot_a: no fastboot device to reboot

Nothing was written to any partition, which is what `fastboot boot` promises. What it did cost is the board: after the
hand-off there is no ssh (two hosts on the same WLAN, `192.168.31.57` and the Mac at `192.168.31.183`, both at 100 %
packet loss to `192.168.31.98`), no fastboot device at any point in the 700 s budget or after it, and the USB-UART
adapter leaves the host's port list - `open failed COM5/6/7 : 端口"COM5"不存在`, `alive: 0 port(s) open` in
`logs/usb-console/resident/com-1206-2357.log` from 00:36 onward. The board had answered in ABL seconds earlier, so the
cable, the platform tools and the serial rig are not in question: ABL said `product: piano` and took the image.

## What the three channels going quiet together does and does not say

A kernel that booted and hung would normally still hold the UART (the daily line asks for `pstore-console=0x9cb00000`) and
would normally arm the boot guard, whose 32 s bite would have returned the board to ABL well before the budget ran out.
Neither happened. A payload that powered the board down explains all three channels at once - a powered-off tablet has no
WiFi, no USB gadget, and no powered serial rig - and it explains why nothing recovered on its own for twenty minutes.
The alternative, a hang so early that neither the console driver nor the watchdog was ever armed, is compatible with the
same observations and cannot be separated from the panel without a hand.

That is the honest state of the evidence: `fastboot boot` of this image is a one-way operation from software. So the R1
gate, as written, asks for a pass that can only be taken with someone next to the tablet, and `tooling/native/selector-r1-probe.ps1`
now says so in its header (691da6fb) rather than reading like an ordinary leg.

## Before R1 is tried again

- The candidate is eleven days old. `boot-a-combined-ul18-sealed.img` is dated 2026-11-29 01:32 and its sealed payload
  predates the installed line's kernelcache (`8348b011…` on the ul127/ul141 ESP) and the store binding it guards
  (`seed=b2583ea517732505`, `linux_data` at 117735999, `generation=6`). A RAM boot of an image whose rest disagrees with
  what is on the medium is the least informative version of this test, so the next pass should be a selector packed
  against the current base (`tooling/switch/pack-selector.py android selector uefi -o …`, then the same sealing step
  that produced the ul18 candidate) rather than the 11-29 file.
- Take it with a hand on the tablet, and with the panel in view: the panel is the only channel this payload cannot take
  away, and whether it shows a selector menu, an Android boot, or nothing at all is the difference between "the selector
  runs and hands off wrong" and "the payload never ran".
- The four digests the write needs are re-checked and unchanged: `624535ff…` for the selector candidate, `d68df6a7…` for
  `ul128-switcher.img`, and the two rollback pieces `df6d5a18…` (installed macOS loader) and `7c444a2d…` (stock Android
  `boot_a`). Section 1 item 3 of the write plan holds as written; only the R1 item is unmet.
