# 2026-12-08 - the window is pages, so it can be 64 MiB, and the radio is on the air

**Installed line**: `ul175-dma64.img`, sha256 `707dc8edd1c9f470613df477c4a0cc1e7bb498a665d38dd12451001ea4b5bc8e`,
collection `fe0c3bee217a7ee1...` and kernel unchanged from ul174. The only difference from the previous install is one boot
argument: `piano-wifi-dma=64` (the base line carried `=16` from the level-4 experiment, `--arg` replaced it by name).
Written unattended by `tooling/native/esp-write-round.ps1 -ViaFastboot -Tag ul175` at 10:15, one round, no key press
(`logs/ul175-flash.log`); the first boot's console is `logs/usb-console/ul175-first-com.log`.

## What the boot says

Level 5 stopped at ul174 because the 16 MiB window was already full where the firmware's regions landed: the driver had spent
13 MiB below them, so `region 5` ended exactly at the window's end (`0x20f80000` + 512 KiB) and the next ask got
`the window has no room for what the firmware asked for` - `2 request(s), 6 region(s) of 3584 KiB asked for, 3072 KiB given`.
This boot has room, and the log turns over:

```
PianoWifi: level 3: done (L0 at Gen2 x2, the endpoint answers 17cb:110e, BAR0 2048 KiB at 0x40400000)
PianoWifi: dma: 64 MiB in 16384 pages of 4 KiB (write-combined mapping 0xfffffff737180000), the endpoint's addresses are this window's 32-bit ones
PianoWifi: iova: window 0x20000000 + 64 MiB -> 0x92a039000 in 32 blocks of 2 MiB (as leaves of 4 KiB), table at 0x929bff000; SMMU groups 127 banks 83 pages 128: free slot 10 bank 75 (output 36 bits)
PianoWifi: restart 3 (a level failed): Wi-Fi is back: the port opened 7210 ms after the restart began (pass 4) [+6637 ms, printed at once]
```

The scattered window is what made 64 MiB affordable at all: the pages mode asks for 16384 pages wherever the allocator puts
them and the only contiguous ask left is the page table, `2 + 32` pages = 136 KiB (`iova::pagesTablePages(64u << 20)`), which
this kernel can produce even though it could not produce a 16 MiB run.

## The grades that matter, on the unit

```
en0    inet 192.168.31.98/24, gateway 192.168.31.1, two autoconf inet6 addresses
ping -c 4 1.1.1.1        4 packets transmitted, 4 received, 0.0% packet loss, min 189.520 ms
https://captive.apple.com  HTTP 200, 68 bytes in 0.121 s
netstat -ibn (en0)       in 586226 -> 592412 (+6186), out 356064 -> 358069 (+2005) for that one request
machdep.piano_wifi_tx_stats  submitted=1143 completed=1143 acked=1120 not_acked=0 en0_queued=1141 en0_full=0
machdep.piano_wifi_join      set (generation 1): an SSID of 11 byte(s), WPA2-PSK with a passphrase, the access point given
```

So: the join holds, the transmit path is acknowledged by the access point (`acked=1120`), receive metadata is flowing
(`PianoWifiRxMeta: frames_interval=972 reo_frames=868 en0_drops=0 eapol_drops=0`), and the counters moved on `en0` for an
https request that went out over the radio. Wi-Fi is not "a build that compiled": it carried traffic.

## Not settled

- **Level 3 failed on the first three passes.** `FAILED at stage 300: level 3 stopped here` at passes 1, 2 and 3 (link
  training, before the DMA window is even asked for), and pass 4 reached L0 at Gen2 x2. The restart ladder (1 s, 5 s, 15 s)
  is what turns a cold PCIe link into a working one here; the cause is still unnamed. Note `slot-retry-count:a: 6` was
  already spent when this round started, so the boot before it did not stick either.
- Level 5's own budget: the ladder allows 6 restarts in a row, and this boot used 3 of them on level 3 alone.
- Everything session-shaped is still owed: the switch in both directions, the controls/backdrop/fullscreen family,
  `hard reset during a live write`, the graded authorization password, `AppleKeyStore`, the touch axis verdict.
