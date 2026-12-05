# 2026-12-06 - the ABL door closes on a timer reset, and everything behind it reads `Load Error`

The guard's own bite at 00:29 (`piano-reset-after=1200 piano-reset-to=bootloader`, the inherited argument that
results-2026-12-06-a-console-reset... named) handed the board to ABL fastboot and then every image, RAM or partition,
was refused:

```
host$ fastboot -s 7ccdd855 boot out\inputs\v110\release\boot\boot-ram-maintenance.img
Sending 'boot.img' (48028 KB)                      OKAY [  1.243s]
Booting                                            FAILED (remote: 'Failed to load/authenticate boot image: Load Error')
host$ fastboot -s 7ccdd855 continue
Resuming boot                                      FAILED (remote: 'Failed to load image from partition: Load Error')
```

That is the closed door described in results-2026-11-28-ul8-audio-level-8-and-the-retry-recovery and
results-2026-12-04-the-adt-generated-from-the-stock-config: with `slot-retry-count:a` at 0 the ABL refuses everything,
and the maintenance image cannot be booted to do anything about it. The unit read `slot-retry-count:a: 0`,
`slot-successful:a: no`, `slot-unbootable:a: no`; one `fastboot --set-active=a` (A/B metadata only, no partition
content) put the budget at 7 and the boot that followed it worked. `esp-write-round.ps1` now checks the counter before
it reboots and opens the door itself.

## The ESP is a named raw partition in ABL, and fastboot will not carry 1 GiB of it

`fastboot getvar all` on this ABL lists `partition-type:esp:raw`, `partition-size:esp: 0x40000000` and
`max-download-size:805306368`, so an ESP can be written without the maintenance image - but not with the 1 GiB image
file, because fastboot re-encodes what does not fit:

```
host$ fastboot flash esp out\persistent\ul129-dailytimer.img          # 1073741824 B
Sending sparse 'esp' 1/1 (196069 KB)               OKAY [  4.951s]
Writing 'esp'                                      OKAY [  0.172s]        # a sparse stream, not the ESP
host$ fastboot flash:raw esp out\persistent\ul129-espspan.img        # 265797632 B
creating boot image - 265799680 bytes                                     # + a 2048 B boot image header
host$ fastboot erase esp
Erasing 'esp'                                      OKAY [  0.133s]
host$ fastboot flash esp out\persistent\ul129-espspan.img
Sending 'esp' (259568 KB)                          OKAY [  6.639s]
Writing 'esp'                                      OKAY [  0.223s]        # raw, headerless, and it boots
```

The whole used region of both ul127-noinject and ul129-dailytimer ends at 265797632 bytes (253.5 MiB) and the remaining
783 MiB of the image is zeros, so the span fits the buffer; after `erase esp` the tail is already zero, which is what the
image holds there anyway. `tooling/k273/esp-span.py` computes the span, refuses a span over the buffer, and prints its
hash; `esp-write-round.ps1 -ViaFastboot` erases and writes it.

## What the boot after that proves

```
sysctl -n kern.bootargs | grep -c piano-reset-after   ->  0
python3 tooling/k273/live-args-match.py out/persistent/ul129-dailytimer.json logs/ul129-live-args.txt
  record entry macos: 726 chars; live kern.bootargs: 1014 chars
  MATCH: the board is running the arguments this record built
  (against the record it replaced: DIFFER at character 630, exactly where piano-reset-after=1200 used to sit)
shasum -a 256 /Users/piano/Desktop/ul127acc-dataproof.txt
  2b1d7463f7df4858e710529b2fa213133033785253755a79ee292da58ddf4211   # written before the write, read after it
launchctl print system/com.unixnu.piano-sshd -> state = running, runs = 1, pid = 280
```

The daily line has no restart timer, so this is the first install set that can be left alone. The Data marker survived a
real partition write plus a PMIC-level reset, which is the stronger of the two Data witnesses we have. `boot_a` was not
touched this round.

## Still ungraded on this set

Three cold boots, a normal restart, a hard reset in the middle of writes, two Android round trips, the touch axis with a
finger, the audio legs, the bilibili fullscreen switch and the transparent controls. None of them ran yet: the round went
into the door and the write path instead.
