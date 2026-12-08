// SPDX-License-Identifier: BSD-2-Clause-Patent
// Host test of WifiDmaWindow.h: the halving ladder's shape (the asked size first, then halves, the floor last, whole 2 MiB
// blocks, nothing growing, the caller's bound honoured) and its tie to the two window sizes the driver actually asks for.
// The failure it is written against is on the unit: 64 MiB of contiguous memory below 2^36 does not exist once the desktop has
// wired its arenas, and one ask with no retry leaves the radio dead (docs/results-2026-12-08-acm-fastsim-is-on-the-installed-
// line-and-the-64-mib-window-is-what-kills-the-join.md).
//   c++ -std=c++20 -Wall -Wextra -Werror -I.. dma_window_host.cpp -o /tmp/dma_window_host && /tmp/dma_window_host
#include <cstdio>
#include "WifiDmaWindow.h"
#include "WifiHw.h"

using namespace pianowifi;
static int failures;
#define CHECK(x)                                                            \
  do {                                                                      \
    if (!(x)) {                                                             \
      ++failures;                                                           \
      std::printf("dma_window_host: FAILED %s (line %d)\n", #x, __LINE__);  \
    }                                                                       \
  } while (0)

static unsigned asks(uint32_t asked, uint32_t *out) { return dmaWindowLadder(asked, out, kDmaTriesMax); }

// Every entry is a legal piano-wifi-dma value: whole 2 MiB blocks, within the reader's 12..96 clamp, and never growing.
static void expectLegal(uint32_t asked)
{
  uint32_t s[kDmaTriesMax] = {};
  const unsigned n = asks(asked, s);
  CHECK(n > 0 && n <= kDmaTriesMax);
  CHECK(s[0] == (asked < kDmaWindowFloorMib ? kDmaWindowFloorMib : (asked & ~1u)));
  for (unsigned i = 0; i < n; ++i) {
    CHECK(s[i] >= kDmaWindowFloorMib && s[i] <= 96);
    CHECK((s[i] & 1u) == 0);
    if (i) CHECK(s[i] < s[i - 1]);
  }
  // Halving ends at the floor, so the ladder's last entry is the floor whenever the first one was above it.
  if (s[0] > kDmaWindowFloorMib) CHECK(s[n - 1] == kDmaWindowFloorMib);
}

int main()
{
  uint32_t s[kDmaTriesMax] = {};

  // The two sizes the driver defaults to: level 5 and above asks 64 (kDmaWindowBytesL5), below it 24 (kDmaWindowBytes).
  CHECK(kDmaWindowBytesL5 == (64u << 20) && kDmaWindowBytes == (24u << 20));
  CHECK(asks(64, s) == 4);
  CHECK(s[0] == 64 && s[1] == 32 && s[2] == 16 && s[3] == 12);
  CHECK(asks(24, s) == 2);
  CHECK(s[0] == 24 && s[1] == 12);
  CHECK(asks(96, s) == 4);
  CHECK(s[0] == 96 && s[1] == 48 && s[2] == 24 && s[3] == 12);
  CHECK(asks(32, s) == 3);
  CHECK(s[0] == 32 && s[1] == 16 && s[2] == 12);

  // At or below the floor there is nothing left to give up, so the ladder is one ask long.
  CHECK(asks(12, s) == 1 && s[0] == 12);
  CHECK(asks(4, s) == 1 && s[0] == kDmaWindowFloorMib);
  CHECK(asks(0, s) == 1 && s[0] == kDmaWindowFloorMib);
  // An odd ask is rounded down to whole 2 MiB blocks before the ladder starts, as the argument's reader does.
  CHECK(asks(13, s) == 1 && s[0] == 12);
  CHECK(asks(26, s) == 2 && s[0] == 26 && s[1] == 12);

  // The caller's bound is honoured, and a caller that passes nothing gets nothing.
  CHECK(dmaWindowLadder(96, s, 2) == 2 && s[0] == 96 && s[1] == 48);
  CHECK(dmaWindowLadder(64, s, 1) == 1 && s[0] == 64);
  CHECK(dmaWindowLadder(64, nullptr, 4) == 0);
  CHECK(dmaWindowLadder(64, s, 0) == 0);

  expectLegal(64);
  expectLegal(24);
  expectLegal(96);
  expectLegal(14);
  expectLegal(13);
  expectLegal(12);

  std::printf("dma_window_host: %s\n", failures ? "FAILED" : "PASS");
  return failures ? 1 : 0;
}
