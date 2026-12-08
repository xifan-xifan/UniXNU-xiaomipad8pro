# 2026-12-08 · XNU's allocator has no contiguous run left for the radio, so the window is pages now

## What the unit said

ul173-dma16.img (`6243f9a79f9433f0…`, `piano-wifi-dma=16`) on the 09:01 boot, `logs/usb-console/ul173-first-com.log`:

```
vm_page_bootstrap: 3290808 free pages, 116552 wired pages
NativeRamBlock: RAM window 0x8c0004000..0xbffe04000 (13310 MiB) in DRAM 0x8c0000000..0xc00000000; max_mem 13310 MiB
PianoCamera: dma: frame buffer 16777216 bytes at 0x8ef800000 (cpu 0xfffffffaa4000000); the window's tables follow
vm_page_find_contiguous(num=4096,low=16777215): found 0 pages at 0xffffffff000...scanned 3294013 pages...  yielded 3205 times...
  dumped run 0 times...  stole 0 pages...  stole 0 compressed pages
vm_page_find_contiguous: zone_gc called... wired count is 744098
PianoWifi: dma: no 16 MiB contiguous below 2^36
```

Four of those in this boot, and the same shape at 64 MiB (ul170/171) and 32 MiB (ul172). The kernel has 3.29M free pages of a
13310 MiB window and cannot find 4096 of them next to each other; it walks all 3294013 of them, yields for `zone_gc`, and gives up.
The same boot's PianoCamera *does* win a 16 MiB run, because it asks while the machine is still empty; PianoWifi's level 4 asks after
PianoVideo (717 MiB wired), PianoA830 (1.18 GiB of GPU buffer objects) and the desktop have taken single pages all over the range.
PianoVideo reached the same conclusion for its own 3 MB UC region and maps it as 770 pages through a table (`dma: UC region 3153920
bytes in 770 pages`), and NativeUfs was already reduced to 1 MiB and 128 KiB bounce buffers.

So neither the halving ladder (ul172/173: 32 and 16 MiB, both refused) nor a longer wait (`piano-wifi-delay=90`, ul170) is the answer.
There is no size worth asking for that this machine can produce at level 4.

## The fix, and why contiguity was never needed

`piano-wifi-iova=1` — which the installed line has carried since ul163 — gives stream 0x1401 a translating context bank, so every
address the chip is given is an address of the 32-bit window at `0x20000000` and a bus address is *not* a physical address. What
level 4 needs is a set of pages the SMMU can point at, not a run. The three-level table (T0SZ 32 with a 4 KiB granule starts at
level 1, so L1 → L2 → L3) is the one PianoVideo's V3 has been using all along; `plan()` already requires the bank to support 4 KiB
pages (`kIdr2Ptfs4k`).

- `package/PianoWifi/WifiSmmuWindow.h`: `pagesTablePages()` (level 1, level 2, one level-3 page per 2 MiB block), `buildPages()`
  (leaves from a caller's `pagePaAt(i)`, refusing a hole, a non-page, or an address past the 36 bits the bank is told about), and
  `translate()` walking to a 4 KiB leaf when the window was built that way. The blocks path is untouched and still builds a
  `Window` with `table == nullptr`.
- `package/PianoWifi/PianoWifi.cpp`: `dmaWindowPages()` (a scattered `IOBufferMemoryDescriptor`, zeroed and cleaned to the point of
  coherency, one write-combined mapping — `IOMemoryMap` lays a descriptor's segments side by side, so the arena's view is unchanged)
  and `dmaWindow()` routing there when `gArgs.iova`; `iovaWindow()` sizes its table from the window and builds it from
  `getPhysicalSegment`, with its per-block self-check reading the same page list.
- `WifiDmaWindow.h` now includes `<stdint.h>`: the kernel build has no `<cstdint>`, which is why the ladder's header never compiled
  (host tests passed it, the kext build refused it).

Host: `dma_window_host: PASS`, `iova_pages_host: PASS` (table shape over pages 32 KiB apart and descending, every page of a 24 MiB
window translating to its own address, refusals, a window moved to another L2 quarter, and the blocks mode unchanged). The ladder
stays tested because `piano-wifi-iova=0` still asks for a run.

## To be run

`built, to be run:` the collection with this PianoWifi, then `ul174` as `tooling/k273/build-k273-esp.py --base
out/persistent/ul173-dma16.json --kc <the new collection>` and `tooling/native/esp-write-round.ps1 -ViaFastboot`. One line decides
this file: level 4 either prints `dma: 16 MiB in 4096 pages of 4 KiB ... this window's 32-bit ones` followed by
`iova: window 0x20000000 + 16 MiB -> ... as leaves of 4 KiB`, or it does not, and then `machdep.piano_wifi_tx_stats` stays zero all
the same. Wi-Fi is graded on `tx_stats` leaving zero and `en0` becoming active, not on the two lines above.
