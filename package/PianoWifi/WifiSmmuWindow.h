// SPDX-License-Identifier: BSD-2-Clause-Patent
// PianoWifi level 5, the 32-bit question (docs/drivers/wifi.md section 10.11): a translating context bank for the endpoint's
// stream (0x1401) whose window is a 32-bit address space mapping level 4's DMA window in 2 MiB blocks, so that every address the
// chip is given fits 32 bits. Levels 3 and 4 give the stream a *bypass* bank, where a bus address is a physical address — and
// piano's XNU memory is all above 4 GiB, so a bypassing stream can never produce a 32-bit address. The chip's own driver gives it
// 36-bit addresses for the firmware's regions but 32-bit ones for the rings of the data path, which is why this exists before
// level 6 needs it, and why level 5 can measure it early (piano-wifi-iova=1).
//
// Reused by copying, with attribution (UPSTREAM has the sha256 of each; neither package is modified):
//   package/PianoDpu/DpuSmmu.h — the context bank register offsets and their fields, the VMSAv8-64 descriptor helpers (block,
//     table, leaf attributes for stage 1 and stage 2), the "non-cacheable walks, attribute 0 Normal non-cacheable" choice (our
//     window is reached write-combined, as level 4's is, so nothing keeps caches and the device coherent), the TLBIALL/TLBSYNC/
//     TLBSTATUS sequence with non-zero written values (Qualcomm's trapped SMMU MMIO) and bounded waits.
//   package/PianoUsbHost/SmmuIdentity.h — the plan/apply split for a stream that has no translating bank of its own: a free
//     stream-match group (or the stream's own exact entry, redirected in place), a free context bank found from one below the top,
//     the whole bank programmed before the one store that switches the stream to it.
// Ours: the 32-bit input space (T0SZ 32, the walk starts at level 1, 4 entries of 1 GiB), the two-page table, the window's 2 MiB
// blocks over one contiguous physical range, and the read-write leaf attributes the firmware's regions need, in blocks of 2 MiB over one contiguous range or (buildPages) as
//   4 KiB leaves over the pages the allocator actually gave us - piano's desktop wires its arenas out of single pages, after
//   which no contiguous run of 16 MiB is left anywhere in the kernel's free memory (docs/results-2026-12-08-acm-fastsim-is-on-
//   the-installed-line-and-the-64-mib-window-is-what-kills-the-join.md).
//
// Portable: Read(offset from the SMMU base), Write(offset, value), Expired() bounds every wait; the owner cleans the table out of
// the caches before the SMMU may walk it. Host tests: tests/qmi_host.cpp (the plan's choices, the table's descriptors, the walk of
// every window address, the apply order and its read-backs).
#pragma once
#include <stdint.h>
#include "WifiHw.h"

namespace pianowifi {

struct DmaPhysicalRun {
  uint64_t base = 0;
  uint64_t bytes = 0;

  bool covers(uint64_t length, uint64_t limit) const
  {
    return length && base && bytes == length && base < limit && length <= limit - base;
  }
};

// XNU can divide a single contiguous allocation into multiple UPLs. Check
// physical adjacency across each boundary, stopping at the requested length.
template <class Segment>
inline DmaPhysicalRun dmaPhysicalRun(uint64_t length, Segment segment)
{
  DmaPhysicalRun run;
  while (run.bytes < length) {
    uint64_t available = 0;
    const uint64_t pa = segment(run.bytes, available);
    if (!pa || !available || (run.bytes && (run.bytes > UINT64_MAX - run.base || pa != run.base + run.bytes))) break;
    if (!run.bytes) run.base = pa;
    const uint64_t remaining = length - run.bytes;
    run.bytes += available < remaining ? available : remaining;
  }
  return run;
}

namespace iova {

// ---- the apps SMMU's registers (ARM IHI 0062: global space, then a page per context bank) ----
constexpr uint32_t kIdr0 = 0x020, kIdr1 = 0x024, kIdr2 = 0x028;
constexpr uint32_t kIdr0S1ts = 1u << 30, kIdr2Ptfs4k = 1u << 12;
constexpr uint32_t kTlbiAllNsNh = 0x68, kTlbGSync = 0x70, kTlbGStatus = 0x74;
constexpr uint32_t smrOffset(unsigned n) { return 0x800 + 4 * n; }
constexpr uint32_t s2crOffset(unsigned n) { return 0xc00 + 4 * n; }
constexpr uint32_t cbarOffset(unsigned n) { return 0x1000 + 4 * n; }
constexpr uint32_t cba2rOffset(unsigned n) { return 0x1800 + 4 * n; }
constexpr uint32_t kCbSctlr = 0x000, kCbTcr2 = 0x010, kCbTtbr0Lo = 0x020, kCbTtbr0Hi = 0x024, kCbTtbr1Lo = 0x028, kCbTcr = 0x030,
                   kCbContextIdr = 0x034, kCbMair0 = 0x038, kCbMair1 = 0x03c, kCbFsr = 0x058, kCbTlbiAll = 0x618,
                   kCbTlbSync = 0x7f0, kCbTlbStatus = 0x7f4;
// SCTLR: M translation on, TRE, AFE, CFRE (a fault aborts the transaction rather than stalling it), ASIDPNE. piano's SMMU keeps
// ASIDPNE at 0 (wifi-l5ib, 2026-11-12: wrote 0x1027, read 0x27): the ASID namespace is then shared between banks, so the window's
// ASID is its own bank number (as Linux's arm-smmu gives each stage-1 bank), and only the other four bits must read back.
constexpr uint32_t kSctlrM = 1u << 0;
constexpr uint32_t kSctlrAsidpne = 1u << 12;
constexpr uint32_t kSctlrWindow = 1u << 0 | 1u << 1 | 1u << 2 | 1u << 5 | kSctlrAsidpne;
constexpr uint32_t kSctlrRequired = kSctlrWindow & ~kSctlrAsidpne;
constexpr uint32_t ttbr0Hi(uint64_t tablePa, unsigned bank) { return uint32_t(tablePa >> 32) | (bank & 0xffu) << 16; }   // ASID 55:48
constexpr uint32_t kCbarStage1 = 1u << 16 | 0xfu << 12 | 3u << 8;   // stage 1 with stage 2 bypass; MemAttr, BPSHCFG
constexpr uint32_t kFsrFaults = 0xc00001feu;
// TCR (VA64): T0SZ 5:0, IRGN0 9:8, ORGN0 11:10, SH0 13:12, TG0 15:14 (0 = 4 KiB), EPD1 23. Non-cacheable non-shareable walks.
constexpr uint32_t kT0sz = 32;
constexpr uint32_t kTcrWindow = kT0sz | 1u << 23;
constexpr uint32_t tcr2Window(unsigned pasize) { return uint32_t(pasize) | 7u << 15; }   // output size, sign extension from the bus
constexpr uint32_t kMair0Nc = 0x44;   // attribute 0: Normal, inner and outer non-cacheable
inline unsigned idr2Oas(uint32_t idr2) { return (idr2 >> 4) & 0xfu; }
constexpr unsigned kPaBits[6] = {32, 36, 40, 42, 44, 48};

// ---- the descriptors ----
constexpr uint64_t kOutMask = 0x0000fffffffff000ull;
constexpr uint64_t kDescTable = 3, kDescBlock = 1;
constexpr uint64_t kAf = 1ull << 10, kXn = 1ull << 54, kPxn = 1ull << 53;
// Stage 1, attribute index 0, read-write at any privilege level, accessed, never executable.
constexpr uint64_t kLeafRw = kAf | 1ull << 6 | kXn | kPxn;
constexpr uint64_t blockDesc(uint64_t pa) { return (pa & kOutMask) | kLeafRw | kDescBlock; }
constexpr uint64_t tableDesc(uint64_t pa) { return (pa & kOutMask) | kDescTable; }

// ---- the table: one level-1 page (4 entries of 1 GiB for a 32-bit input space) and one level-2 page (512 blocks of 2 MiB) ----
constexpr unsigned kTablePages = 2, kL1Entries = 4, kL2Entries = 512;
constexpr uint64_t kTableBytes = uint64_t(kTablePages) * 4096;

// The same window over pages that are anywhere at all, for a unit whose allocator cannot produce a contiguous run: one level-3
// page of 4 KiB leaves per 2 MiB block, the three-level table PianoVideo's V3 UC region is built with (package/PianoVideo/
// VideoSmmu.h: one contiguous run of table pages over a scattered buffer). The bank has to support 4 KiB pages, which plan()
// already requires of it (kIdr2Ptfs4k).
constexpr unsigned kL3Entries = 512;                  // one level-3 page maps 2 MiB, 512 pages of 4 KiB
constexpr uint64_t kPaLimit = 1ull << 36;             // the widest output address the bank is told about
constexpr uint64_t kDescPage = 3;                     // a level-3 leaf: the same 0b11 a table entry is, one level lower
constexpr uint64_t pageDesc(uint64_t pa) { return (pa & kOutMask) | kLeafRw | kDescPage; }

struct Window {
  uint64_t tablePa = 0;        // the level-1 page (the level-2 page follows it)
  uint64_t *l1 = nullptr, *l2 = nullptr;
  uint32_t base = kIovaWindowBase, bytes = 0, blocks = 0;
  uint64_t arenaPa = 0;        // the blocks mode's one contiguous physical range; 0 in the pages mode
  // The pages mode's table: one contiguous run of tablePages 4 KiB pages at tablePa (level 1, level 2, then one level-3 page per
  // 2 MiB block), which is what translate follows one level deeper to reach a leaf. Null in the blocks mode.
  uint64_t *table = nullptr;
  unsigned tablePages = 0;
};

// The window's blocks over one contiguous physical range. False when the range or the window does not fit the rule: both 2 MiB
// aligned, the window inside the first gigabyte of the input space, and the whole range inside one level-2 page.
inline bool buildWindow(Window &w, uint64_t *l1, uint64_t *l2, uint64_t tablePa, uint64_t arenaPa, uint32_t arenaBytes,
                        uint32_t base)
{
  if (!l1 || !l2 || (tablePa & 0xfffu) || (arenaPa & (kIovaBlockBytes - 1)) || (base & (kIovaBlockBytes - 1)) || !arenaBytes)
    return false;
  const uint32_t blocks = arenaBytes / kIovaBlockBytes;
  if (!blocks || arenaBytes % kIovaBlockBytes) return false;
  const uint32_t first = base >> 21;
  if ((base >> 30) != 0 || first + blocks > kL2Entries) return false;
  for (unsigned i = 0; i < kL1Entries; ++i) l1[i] = 0;
  for (unsigned i = 0; i < kL2Entries; ++i) l2[i] = 0;
  l1[0] = tableDesc(tablePa + 4096);
  for (uint32_t i = 0; i < blocks; ++i) l2[first + i] = blockDesc(arenaPa + uint64_t(i) * kIovaBlockBytes);
  w.tablePa = tablePa;
  w.l1 = l1;
  w.l2 = l2;
  w.base = base;
  w.bytes = blocks * kIovaBlockBytes;
  w.blocks = blocks;
  w.arenaPa = arenaPa;
  return true;
}

// Pages of table a window of ARENA_BYTES needs at BASE: level 1, level 2, then one level-3 page per 2 MiB block. 0 for a size that
// is not whole blocks, a base that is not one, or a window that would run past the level-2 page's 512 entries.
constexpr unsigned pagesTablePages(uint32_t arenaBytes, uint32_t base = kIovaWindowBase)
{
  if (!arenaBytes || arenaBytes % kIovaBlockBytes) return 0;
  if ((base >> 30) != 0 || (base & (kIovaBlockBytes - 1))) return 0;
  const uint32_t blocks = arenaBytes / kIovaBlockBytes;
  const uint32_t first = base >> 21;
  return first + blocks > kL2Entries ? 0u : 2u + blocks;
}

// The table for a window whose pages the allocator scattered: PAGE_PA(i) is the physical address of the window's i-th 4 KiB page
// (0 refuses the window whole), TABLE a physically contiguous run of pagesTablePages(ARENA_BYTES) pages at TABLE_PA. The walk is
// still the one the context bank is told about (T0SZ 32 with a 4 KiB granule starts at level 1); only the last step differs, and
// every address the chip is given is still an address of the window, so nothing above this level notices which mode it is.
template <class PagePa>
inline bool buildPages(Window &w, uint64_t *table, uint64_t tablePa, const PagePa &pagePaAt, uint32_t arenaBytes, uint32_t base)
{
  const unsigned pages = pagesTablePages(arenaBytes, base);
  if (!table || (tablePa & 0xfffu) || !pages) return false;
  const unsigned count = arenaBytes / 4096u;
  for (unsigned i = 0; i < count; ++i) {
    const uint64_t pa = pagePaAt(i);
    if (!pa || (pa & 0xfffu) || pa >= kPaLimit) return false;
  }
  const uint32_t blocks = arenaBytes / kIovaBlockBytes;
  const uint32_t first = base >> 21;
  for (unsigned i = 0; i < pages * kL2Entries; ++i) table[i] = 0;
  uint64_t *l2 = table + kL2Entries, *l3 = table + 2 * kL2Entries;
  table[0] = tableDesc(tablePa + 4096);   // the window is in the first gigabyte of the input space, so level 1 has one entry
  for (uint32_t b = 0; b < blocks; ++b) {
    l2[first + b] = tableDesc(tablePa + uint64_t(2 + b) * 4096);
    for (unsigned i = 0; i < kL3Entries; ++i) l3[b * kL3Entries + i] = pageDesc(pagePaAt(b * kL3Entries + i));
  }
  w.tablePa = tablePa;
  w.l1 = table;
  w.l2 = l2;
  w.base = base;
  w.bytes = uint32_t(uint64_t(blocks) * kIovaBlockBytes);
  w.blocks = blocks;
  w.arenaPa = 0;
  w.table = table;
  w.tablePages = pages;
  return true;
}

// What the table translates an address of the window to (0 when it is not mapped): the self-check before the chip is given any
// address of it.
inline uint64_t translate(const Window &w, uint64_t iova)
{
  if (!w.l1 || !w.l2 || (iova >> 32)) return 0;
  if (w.table) {   // the pages mode: the walk goes one level further, to a leaf of 4 KiB
    const uint64_t one = w.table[(iova >> 30) & 3];
    if ((one & 3) != kDescTable) return 0;
    const uint64_t two = w.table[kL2Entries + ((iova >> 21) & 511)];
    if ((two & 3) != kDescTable) return 0;
    const uint64_t l3 = two & kOutMask;
    if (l3 < w.tablePa || l3 + 8 * uint64_t(kL3Entries) > w.tablePa + uint64_t(w.tablePages) * 4096) return 0;
    const uint64_t leaf = w.table[(l3 - w.tablePa) / 8 + ((iova >> 12) & 511)];
    if ((leaf & 3) != kDescPage || !(leaf & kAf)) return 0;
    return (leaf & kOutMask) | (iova & 0xfffu);
  }
  const uint64_t l1 = w.l1[(iova >> 30) & 3];
  if ((l1 & 3) != kDescTable) return 0;
  const uint64_t l2 = w.l2[(iova >> 21) & 511];
  if ((l2 & 3) != kDescBlock) return 0;
  return (l2 & kOutMask & ~(uint64_t(kIovaBlockBytes) - 1)) | (iova & (kIovaBlockBytes - 1));
}

// The chip's address for an offset in the window (0 when it is outside what was mapped).
inline uint64_t busOf(const Window &w, uint64_t offset)
{
  return offset < w.bytes ? uint64_t(w.base) + offset : 0;
}

// ---- the plan: a stream-match group and a context bank for the stream ----
struct Plan {
  unsigned groups = 0, banks = 0, pages = 0, slot = ~0u, bank = ~0u, pasize = 0;
  bool reuse = false;          // the stream's own exact entry is redirected in place (level 3 may have left a bypass one)
  uint32_t smr = 0, s2cr = 0, idr0 = 0, idr2 = 0, cb = 0;
  const char *error = nullptr;
};

template <class Read>
inline Plan plan(uint16_t stream, uint64_t windowBytes, Read rd)
{
  Plan p;
  p.idr0 = rd(kIdr0);
  p.idr2 = rd(kIdr2);
  const uint32_t idr1 = rd(kIdr1);
  if (!(p.idr0 & kIdr0S1ts) || !(p.idr2 & kIdr2Ptfs4k)) {
    p.error = "no stage 1 translation with 4 KiB pages";
    return p;
  }
  p.groups = p.idr0 & 0xffu;
  if (p.groups > 128) p.groups = 128;   // groups above 128 do not behave architecturally on this SMMU
  p.banks = idr1 & 0xffu;
  p.pages = 1u << (((idr1 >> 28) & 7u) + 1);
  if ((idr1 >> 31) || !p.groups || p.banks < 2 || p.banks > 128 || p.pages > 128 ||
      uint64_t(p.pages + p.banks) * 4096 > windowBytes) {
    p.error = "unsupported SMMU geometry";
    return p;
  }
  const unsigned oas = idr2Oas(p.idr2);
  if (oas < 1) {
    p.error = "the SMMU's output size is 32 bits: XNU's memory lies above 4 GiB";
    return p;
  }
  p.pasize = oas > 5 ? 5 : oas;
  uint64_t used[2] = {0, 0};
  unsigned freeSlot = ~0u, matches = 0;
  for (unsigned i = 0; i < p.groups; ++i) {
    const uint32_t smr = rd(smrOffset(i));
    if (!(smr & 0x80000000u)) {
      if (freeSlot == ~0u) freeSlot = i;
      continue;
    }
    const uint32_t s2cr = rd(s2crOffset(i)), mask = (smr >> 16) & 0x7fffu;
    if (((smr ^ stream) & 0x7fffu & ~mask) == 0) {
      ++matches;
      p.slot = i;
      p.smr = smr;
      p.s2cr = s2cr;
      continue;
    }
    if (((s2cr >> 16) & 3u) == 0) used[(s2cr & 127u) / 64] |= 1ull << ((s2cr & 127u) % 64);
  }
  if (matches > 1) {
    p.error = "the stream matches several stream-match groups";
    return p;
  }
  if (matches == 1) {
    if ((p.smr >> 16) & 0x7fffu) {
      p.error = "the stream sits in a masked stream-match group";
      return p;
    }
    p.reuse = true;
  } else if (freeSlot == ~0u) {
    p.error = "no free stream-match group";
    return p;
  } else {
    p.slot = freeSlot;
  }
  // The stream's own bank (a bypass bank level 3 gave it) counts as free; any other bank with translation on belongs to someone.
  const unsigned own = p.reuse && ((p.s2cr >> 16) & 3u) == 0 ? (p.s2cr & 255u) : ~0u;
  for (unsigned b = p.banks - 1; b-- > 0;) {
    if ((used[b / 64] >> (b % 64)) & 1u) continue;
    if ((rd((p.pages + b) * 4096 + kCbSctlr) & kSctlrM) && b != own) continue;
    p.bank = b;
    p.cb = (p.pages + b) * 4096;
    return p;
  }
  p.error = "no free context bank";
  return p;
}

// The bank programmed completely, then the one store that points the stream at it (and, for a new group, the match that makes the
// entry live). Returns nullptr on success, else what failed; nothing is left half-programmed with the stream pointing at it.
template <class Read, class Write, class Expired>
inline const char *apply(const Plan &p, uint16_t stream, uint64_t tablePa, Read rd, Write wr, Expired expired)
{
  if (p.error) return p.error;
  if (!tablePa || (tablePa & 0xfffu)) return "the table is not page aligned";
  if ((tablePa + kTableBytes - 1) >> kPaBits[p.pasize]) return "the table lies outside the SMMU's output size";
  const uint32_t cb = p.cb;
  wr(cb + kCbSctlr, 0);                      // translation off while the bank is programmed
  wr(cba2rOffset(p.bank), 1);                // 64-bit descriptors
  wr(cbarOffset(p.bank), kCbarStage1);
  wr(cb + kCbTcr2, tcr2Window(p.pasize));
  wr(cb + kCbTcr, kTcrWindow);
  wr(cb + kCbTtbr0Lo, uint32_t(tablePa));
  wr(cb + kCbTtbr0Hi, ttbr0Hi(tablePa, p.bank));
  wr(cb + kCbTtbr1Lo, 0);
  wr(cb + kCbTtbr1Lo + 4, 0);
  wr(cb + kCbContextIdr, 0);
  wr(cb + kCbMair0, kMair0Nc);
  wr(cb + kCbMair1, 0);
  wr(cb + kCbTlbiAll, 0xffffffffu);
  wr(cb + kCbTlbSync, 0xffffffffu);
  while (rd(cb + kCbTlbStatus) & 1u)
    if (expired()) return "context TLB sync timeout";
  const uint32_t fsr = rd(cb + kCbFsr);
  if (fsr & kFsrFaults) wr(cb + kCbFsr, fsr & kFsrFaults);   // stale faults cleared (write one to clear)
  wr(cb + kCbSctlr, kSctlrWindow);
  if ((rd(cb + kCbSctlr) & kSctlrRequired) != kSctlrRequired || rd(cba2rOffset(p.bank)) != 1 ||
      rd(cbarOffset(p.bank)) != kCbarStage1 || rd(cb + kCbTtbr0Lo) != uint32_t(tablePa) ||
      rd(cb + kCbTtbr0Hi) != ttbr0Hi(tablePa, p.bank) || rd(cb + kCbTcr) != kTcrWindow)
    return "context bank readback";
  wr(s2crOffset(p.slot), p.bank);            // translate through the bank
  if ((rd(s2crOffset(p.slot)) & 0x300ffu) != p.bank) return "stream context readback";
  if (!p.reuse) wr(smrOffset(p.slot), 0x80000000u | stream);
  if (rd(smrOffset(p.slot)) != (0x80000000u | stream)) return "stream match readback";
  wr(kTlbiAllNsNh, 0xffffffffu);
  wr(kTlbGSync, 0xffffffffu);
  while (rd(kTlbGStatus) & 1u)
    if (expired()) return "TLB sync timeout";
  return nullptr;
}

// The bank's fault registers, for the log after a failure that may have been a translation fault.
struct Fault {
  uint32_t fsr = 0, farLo = 0, farHi = 0, fsynr0 = 0, gfsr = 0;
};
template <class Read>
inline Fault fault(const Plan &p, Read rd)
{
  Fault f;
  if (p.error) return f;
  f.fsr = rd(p.cb + kCbFsr);
  f.farLo = rd(p.cb + 0x060);
  f.farHi = rd(p.cb + 0x064);
  f.fsynr0 = rd(p.cb + 0x068);
  f.gfsr = rd(0x048);
  return f;
}

}  // namespace iova
}  // namespace pianowifi
