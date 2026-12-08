// SPDX-License-Identifier: BSD-2-Clause-Patent
// The sizes dmaWindow() asks for, as a pure function so a host test can grade the ladder (tests/dma_window_host.cpp).
//
// Why this exists: the window is one physically contiguous run below 2^36, and 64 MiB of it is a request this unit answers
// only sometimes. Measured on the tablet on 2026-12-08 with about 806k pages wired (PianoVideo's arena alone wires 717 MiB),
// vm_page_find_contiguous(num=16384, low=16777215) found nothing, so level 4 ended the ladder six times in a row and the radio
// never joined - with piano-wifi-delay=90 (level 7 ninety seconds in, desktop already up) and without it (level 4 about a minute
// in), which rules out the ladder's start time as the variable. docs/results-2026-12-08-acm-fastsim-is-on-the-installed-line-and-
// the-64-mib-window-is-what-kills-the-join.md has the console lines. Asking again for less is worth more than not joining at all:
// the levels above tell their own story if the window turns out too small for the firmware's regions (WifiHw.h's
// kDmaWindowBytesL5 comment says what shares the arena).
#pragma once

#include <stdint.h>

namespace pianowifi {

// The floor piano-wifi-dma allows (its reader refuses anything below it) and the number of asks worth making before the level
// gives up: the unit has never been seen to hold a 4 MiB run it could not have had at the level's own floor.
constexpr uint32_t kDmaWindowFloorMib = 12;
constexpr unsigned kDmaTriesMax = 5;

// Sizes to ask for when ASKED_MIB does not come up, biggest first: the asked size, then half of it, down to the floor. Always
// whole 2 MiB blocks, because the window's own mapping (piano-wifi-iova) maps it in blocks of that size. Writes at most MAX
// entries into SIZES and returns how many it wrote; the first entry is the asked size, so a boot that can have what it wants
// behaves exactly as it did before this ladder existed.
inline unsigned dmaWindowLadder(uint32_t askedMib, uint32_t *sizes, unsigned max)
{
  if (!sizes || max == 0) return 0;
  uint32_t size = askedMib < kDmaWindowFloorMib ? kDmaWindowFloorMib : (askedMib & ~1u);
  unsigned n = 0;
  while (n < max && n < kDmaTriesMax) {
    sizes[n++] = size;
    if (size <= kDmaWindowFloorMib) break;
    uint32_t next = (size / 2u) & ~1u;
    if (next < kDmaWindowFloorMib) next = kDmaWindowFloorMib;
    size = next;
  }
  return n;
}

}  // namespace pianowifi
