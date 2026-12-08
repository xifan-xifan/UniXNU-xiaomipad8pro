// SPDX-License-Identifier: BSD-2-Clause-Patent
// Host test of the pages mode of WifiSmmuWindow.h: the size rule (pagesTablePages), the three-level table built over pages that
// are nowhere near each other (buildPages), and the walk that has to reach a leaf of 4 KiB (translate). The blocks mode is checked
// too, because both share the Window and the walk: a table built by buildWindow stays a two-level one.
// Written against the unit: XNU's allocator refuses 16 MiB of contiguous memory below 2^36 once the desktop has wired its arenas,
// so level 4 has to map the pages it can get instead (docs/results-2026-12-08-acm-fastsim-is-on-the-installed-line-and-the-64-mib-
// window-is-what-kills-the-join.md).
//   c++ -std=c++20 -Wall -Wextra -Werror -I.. iova_pages_host.cpp -o /tmp/iova_pages_host && /tmp/iova_pages_host
#include <cstdio>
#include <vector>
#include "WifiHw.h"
#include "WifiSmmuWindow.h"

using namespace pianowifi;
static int failures;
#define CHECK(x)                                                              \
  do {                                                                        \
    if (!(x)) {                                                               \
      ++failures;                                                             \
      std::printf("iova_pages_host: FAILED %s (line %d)\n", #x, __LINE__);     \
    }                                                                         \
  } while (0)

constexpr uint64_t kTablePa = 0x90000000ull;   // any 4 KiB-aligned physical address for the table

// A page list the allocator could have produced: nothing adjacent, every page below 2^36, in an order of the caller's choosing.
struct Scatter {
  std::vector<uint64_t> pa;
  uint64_t operator()(unsigned i) const { return i < pa.size() ? pa[i] : 0; }
};

static Scatter scattered(unsigned count, uint64_t stride)
{
  Scatter s;
  s.pa.reserve(count);
  for (unsigned i = 0; i < count; ++i) s.pa.push_back(0x8e0000000ull + ((count - i) * stride & 0x3fffffffull) + i * stride);
  return s;
}

// The table for NBYTES of window over SCATTERED, into storage sized for the rule's page count. The caller keeps both alive.
static bool build(std::vector<uint64_t> &storage, const Scatter &pages, uint32_t nbytes, iova::Window &w, uint32_t base = kIovaWindowBase)
{
  const unsigned tablePages = iova::pagesTablePages(nbytes, base);
  if (!tablePages) return false;
  storage.assign(size_t(tablePages) * iova::kL2Entries, 0x5a5a5a5a5a5a5a5aull);
  return iova::buildPages(w, storage.data(), kTablePa, pages, nbytes, base);
}

int main()
{
  // ---- the rule ----
  CHECK(iova::pagesTablePages(24u << 20) == 2 + 12);       // kDmaWindowBytes: 12 blocks of 2 MiB, each with a level-3 page
  CHECK(iova::pagesTablePages(64u << 20) == 2 + 32);       // kDmaWindowBytesL5
  CHECK(iova::pagesTablePages(16u << 20) == 2 + 8);        // the size piano-wifi-dma=16 asks for on this unit
  CHECK(iova::pagesTablePages(0) == 0);                    // nothing to map
  CHECK(iova::pagesTablePages((24u << 20) + 4096) == 0);   // not a whole number of blocks
  CHECK(iova::pagesTablePages(24u << 20, kIovaWindowBase + 0x1000) == 0);   // a base that is not a block
  CHECK(iova::pagesTablePages(512u << 20) == 2 + 256);     // the window ends the level-2 page's entries exactly
  CHECK(iova::pagesTablePages(514u << 20) == 0);           // ... and one block past it is refused
  CHECK(iova::pagesTablePages(24u << 20, 1u << 30) == 0);  // only the first gigabyte of the input space has a level-1 entry

  // ---- the table over scattered pages ----
  const uint32_t kBytes = 24u << 20;
  Scatter pages = scattered(kBytes / 4096u, 8ull << 12);   // 32 KiB apart, and walking backwards: never adjacent
  iova::Window w;
  std::vector<uint64_t> storage;
  CHECK(build(storage, pages, kBytes, w));
  CHECK(w.blocks == 12 && w.bytes == kBytes && w.arenaPa == 0 && w.tablePages == 14);
  CHECK(w.table == storage.data() && w.l1 == storage.data() && w.l2 == storage.data() + iova::kL2Entries);
  CHECK(storage[0] == iova::tableDesc(kTablePa + 4096));                       // level 1: the one gigabyte that holds the window
  for (unsigned i = 1; i < iova::kL1Entries; ++i) CHECK(storage[i] == 0);      // no other gigabyte is mapped
  const unsigned first = kIovaWindowBase >> 21;
  for (uint32_t b = 0; b < w.blocks; ++b) {
    CHECK(storage[iova::kL2Entries + first + b] == iova::tableDesc(kTablePa + uint64_t(2 + b) * 4096));
    for (unsigned i = 0; i < iova::kL3Entries; ++i) {
      const uint64_t want = pages(b * iova::kL3Entries + i);
      CHECK(storage[size_t(2 + b) * iova::kL2Entries + i] == iova::pageDesc(want));
    }
  }
  for (unsigned i = 0; i < first; ++i) CHECK(storage[iova::kL2Entries + i] == 0);   // below the window, nothing

  // Every page of the window translates to its own physical page, wherever the allocator put it.
  for (unsigned p = 0; p < kBytes / 4096u; ++p) {
    const uint64_t at = uint64_t(kIovaWindowBase) + 4096ull * p;
    CHECK(iova::translate(w, at) == pages(p));
    CHECK(iova::translate(w, at + 0x820) == pages(p) + 0x820);   // the offset inside the page is the window's own
  }
  CHECK(iova::translate(w, kIovaWindowBase - 0x1000) == 0);        // just below the window
  CHECK(iova::translate(w, kIovaWindowBase + w.bytes) == 0);       // just above it
  CHECK(iova::translate(w, 0x10000) == 0);                        // the same 32-bit space, unmapped
  CHECK(iova::translate(w, uint64_t(kIovaWindowBase) + (1ull << 30)) == 0);   // another gigabyte
  CHECK(iova::translate(w, 0x100000000ull) == 0);                 // not a 32-bit address at all
  CHECK(iova::busOf(w, 0) == kIovaWindowBase && iova::busOf(w, w.bytes) == 0);

  // A page the driver cannot account for refuses the whole window: a hole, a page that is not one, or one the bank could not name.
  iova::Window bad;
  std::vector<uint64_t> badStorage;
  Scatter hole = pages;
  hole.pa[100] = 0;
  CHECK(!build(badStorage, hole, kBytes, bad));
  Scatter skewed = pages;
  skewed.pa[7] += 0x400;
  CHECK(!build(badStorage, skewed, kBytes, bad));
  Scatter wide = pages;
  wide.pa[9] = 0x1000000000ull;   // 2^36: past the output address the context bank is told about
  CHECK(!build(badStorage, wide, kBytes, bad));
  CHECK(iova::pagesTablePages(kBytes) == 14);                     // the size rule still holds after the refusals
  CHECK(!iova::buildPages(bad, nullptr, kTablePa, pages, kBytes, kIovaWindowBase));
  CHECK(!iova::buildPages(bad, badStorage.data(), kTablePa + 0x800, pages, kBytes, kIovaWindowBase));

  // A window that does not start where the level-2 page's free entries do still maps every page.
  iova::Window moved;
  std::vector<uint64_t> movedStorage;
  const uint32_t kBase2 = 0x30000000u;   // the second quarter of the first gigabyte: a different first entry
  CHECK(build(movedStorage, pages, kBytes, moved, kBase2));
  CHECK(moved.base == kBase2 && moved.blocks == 12);
  for (unsigned p = 0; p < kBytes / 4096u; p += 617)
    CHECK(iova::translate(moved, uint64_t(kBase2) + 4096ull * p) == pages(p));

  // ---- the blocks mode keeps the walk it had (both modes share one Window and one translate) ----
  std::vector<uint64_t> blocksTable(iova::kTablePages * iova::kL2Entries, 0);
  const uint64_t arenaPa = 0x8f0000000ull;
  iova::Window blocky;
  CHECK(iova::buildWindow(blocky, blocksTable.data(), blocksTable.data() + iova::kL2Entries, kTablePa, arenaPa, 24u << 20,
                          kIovaWindowBase));
  CHECK(blocky.table == nullptr && blocky.tablePages == 0 && blocky.arenaPa == arenaPa);
  for (uint32_t b = 0; b < blocky.blocks; ++b) {
    const uint64_t at = uint64_t(kIovaWindowBase) + uint64_t(b) * kIovaBlockBytes;
    CHECK(iova::translate(blocky, at) == arenaPa + uint64_t(b) * kIovaBlockBytes);
    CHECK(iova::translate(blocky, at + 0x1234) == arenaPa + uint64_t(b) * kIovaBlockBytes + 0x1234);
  }
  CHECK(iova::translate(blocky, kIovaWindowBase - 0x1000) == 0);
  CHECK(iova::translate(blocky, kIovaWindowBase + blocky.bytes) == 0);
  // A pages-mode address fed to a blocks-mode window (and the other way round) is unmapped, never a wrong answer.
  CHECK(iova::translate(blocky, uint64_t(kIovaWindowBase) + 0x1000) == arenaPa + 0x1000);   // one range: still right
  CHECK(iova::translate(w, uint64_t(kIovaWindowBase)) == pages(0));

  std::printf("iova_pages_host: %s\n", failures ? "FAILED" : "PASS");
  return failures ? 1 : 0;
}