// SPDX-License-Identifier: BSD-2-Clause-Patent
// UniXNU-piano (2026-12-04): the arithmetic behind marking an A/B slot successful in the GPT (SlotGptMath.h). A synthetic table with
// 4096-byte blocks and 128-byte entries, laid out the way the SM8750's LUN 0 is laid out (primary header at LBA 1 with its array just
// after it, backup array and header at the very end), has to parse on both copies, refuse anything that is not exactly one boot_a
// beside a same-size boot_b, set the one success bit and nothing else, and leave both copies self-consistent after a reseal ? because
// the driver treats any byte difference outside those fields as its own mistake.
#include <cassert>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <vector>

#include "../SlotGptMath.h"

namespace {

constexpr uint32_t kBlock = 4096;
constexpr uint32_t kEntryCount = 128;                    // 128 entries x 128 bytes = 4 blocks
constexpr uint32_t kEntryBlocks = 4;
constexpr uint64_t kTotal = 32ull * 1024 * 1024;         // blocks on the LUN being modelled
constexpr uint64_t kPrimary = 1, kBackup = kTotal - 1;
constexpr uint64_t kFirstUsable = 2 + kEntryBlocks;      // 6
constexpr uint64_t kLastUsable = kBackup - 1 - kEntryBlocks;
constexpr uint64_t kBackupEntries = kBackup - kEntryBlocks;
constexpr unsigned kSuccessBit = 54;

void putLe32 (uint8_t *p, uint32_t v) { for (unsigned i = 0; i < 4; i++) p[i] = uint8_t (v >> (8 * i)); }
void putLe64 (uint8_t *p, uint64_t v) { for (unsigned i = 0; i < 8; i++) p[i] = uint8_t (v >> (8 * i)); }
void putLe16 (uint8_t *p, uint16_t v) { p[0] = uint8_t (v); p[1] = uint8_t (v >> 8); }

// The header's own CRC, as the writer would refresh it after touching an entry.
void seal (std::vector<uint8_t> &header)
{
  putLe32 (header.data () + 16, slotCrc32 (header.data (), 92, true));
}

void setEntry (std::vector<uint8_t> &entries, unsigned index, uint64_t first, uint64_t last, uint64_t attrs, const char *name)
{
  uint8_t *entry = entries.data () + size_t (index) * 128;
  memset (entry, 0, 128);
  entry[0] = uint8_t (index + 1);                        // a nonzero type GUID: the entry is in use
  entry[16] = uint8_t (index + 7);
  putLe64 (entry + 32, first);
  putLe64 (entry + 40, last);                            // GPT stores the last block inclusively
  putLe64 (entry + 48, attrs);
  for (unsigned i = 0; name[i]; i++) putLe16 (entry + 56 + 2 * i, uint8_t (name[i]));
}

struct Table {
  std::vector<uint8_t> primary, backup, entries;
  SlotGptHeader p, b;
};

// loader(0), boot_a(1), boot_b(2), super(3): the two boot copies share a size, as an A/B pair must.
Table makeTable (void)
{
  Table t;
  t.entries.assign (size_t (kEntryCount) * 128, 0);
  setEntry (t.entries, 0, 6, 6 + 65535, 0, "xbl_a");
  setEntry (t.entries, 1, 65600, 65695, 0, "boot_a");
  setEntry (t.entries, 2, 65696, 65791, 0, "boot_b");
  setEntry (t.entries, 3, 70000, 70000 + 65535, 0, "super");
  const uint32_t entriesCrc = slotCrc32 (t.entries.data (), t.entries.size ());
  t.primary.assign (kBlock, 0);
  t.backup.assign (kBlock, 0);
  auto fill = [&] (std::vector<uint8_t> &header, uint64_t myLba, uint64_t otherLba, uint64_t entriesLba) {
    memcpy (header.data (), "EFI PART", 8);
    putLe32 (header.data () + 8, 0x00010000u);
    putLe32 (header.data () + 12, 92);
    putLe64 (header.data () + 24, myLba);
    putLe64 (header.data () + 32, otherLba);
    putLe64 (header.data () + 40, kFirstUsable);
    putLe64 (header.data () + 48, kLastUsable);
    putLe64 (header.data () + 72, entriesLba);
    putLe32 (header.data () + 80, kEntryCount);
    putLe32 (header.data () + 84, 128);
    putLe32 (header.data () + 88, entriesCrc);
    seal (header);
  };
  fill (t.primary, kPrimary, kBackup, 2);
  fill (t.backup, kBackup, kPrimary, kBackupEntries);
  const int rp = slotGptReadHeader (t.primary.data (), kBlock, kPrimary, kBackup, &t.p);
  const int rb = slotGptReadHeader (t.backup.data (), kBlock, kBackup, kPrimary, &t.b);
  assert (rp == slotGptOk && rb == slotGptOk);
  return t;
}

uint32_t findBootA (Table &t, uint64_t *lo, uint64_t *hi)
{
  uint32_t number = 0;
  const int rc = slotGptFind (t.entries.data (), t.p, "boot_a", "boot_b", &number, lo, hi);
  assert (rc == slotGptOk);
  return number;
}

}  // namespace

// The header CRC must ignore the field that stores it, and the array CRC must not.
static void checkCrc (void)
{
  std::vector<uint8_t> block (92, 0x5a);
  putLe32 (block.data () + 16, 0);
  const uint32_t crc = slotCrc32 (block.data (), 92, true);
  putLe32 (block.data () + 16, 0xdeadbeefu);
  assert (crc == slotCrc32 (block.data (), 92, true));
  assert (slotCrc32 (block.data (), 92) != crc);
  block[40] ^= 8;
  assert (crc != slotCrc32 (block.data (), 92, true));
}

// Both copies parse; a table that lies about itself in any of these ways does not reach the write path.
static void checkParse (void)
{
  Table t = makeTable ();
  assert (t.p.headerBytes == 92 && t.p.entryCount == kEntryCount && t.p.entrySize == 128);
  assert (t.p.entriesLba == 2 && t.p.firstUsable == kFirstUsable && t.p.lastUsable == kLastUsable);
  assert (t.b.entriesLba == kBackupEntries && t.b.currentLba == kBackup && t.b.alternateLba == kPrimary);
  assert (slotGptArraySealed (t.entries.data (), t.p) && slotGptArraySealed (t.entries.data (), t.b));
  SlotGptHeader h;
  auto reject = [&] (std::vector<uint8_t> block, int expect, uint64_t current, uint64_t alternate) {
    assert (slotGptReadHeader (block.data (), kBlock, current, alternate, &h) == expect);
  };
  reject ([] { auto bad = makeTable ().primary; bad[3] = 'X'; return bad; } (), slotGptSignature, kPrimary, kBackup);
  auto bad = t.primary; bad[60] ^= 8;
  reject (bad, slotGptGeometry, kPrimary, kBackup);                                   // it no longer measures itself
  reject (t.primary, slotGptGeometry, kPrimary + 1, kBackup);                         // it claims to sit on LBA 1
  bad = t.primary; putLe32 (bad.data () + 20, 1); seal (bad);
  reject (bad, slotGptGeometry, kPrimary, kBackup);                                   // the reserved field is not zero
  bad = t.primary; putLe32 (bad.data () + 84, 256); seal (bad);
  reject (bad, slotGptShape, kPrimary, kBackup);                                      // entries are not 128 bytes
  bad = t.primary; putLe64 (bad.data () + 72, 1); seal (bad);
  reject (bad, slotGptShape, kPrimary, kBackup);                                      // the array would cover this header
  bad = t.primary; putLe32 (bad.data () + 80, 600); seal (bad);
  reject (bad, slotGptShape, kPrimary, kBackup);                                      // more entries than this write can cover
  bad = t.primary; putLe64 (bad.data () + 40, 2); seal (bad);
  reject (bad, slotGptShape, kPrimary, kBackup);                                      // the usable area starts inside the array
  bad = t.backup; putLe64 (bad.data () + 72, kBackupEntries - 1); seal (bad);
  reject (bad, slotGptShape, kBackup, kPrimary);                                      // the backup array would overlap the header
  auto tampered = t.entries; tampered[1 * 128 + 48] ^= 1;
  assert (!slotGptArraySealed (tampered.data (), t.p));
}

// The pair test is what makes "this is the slot" more than a name match, and a name never reads past its 72 bytes.
static void checkFind (void)
{
  {
    Table t = makeTable ();
    uint64_t lo = 0, hi = 0;
    const uint32_t number = findBootA (t, &lo, &hi);
    assert (number == 2 && lo == 65600 && hi == 65695 && slotGptAttrs (t.entries.data (), number) == 0);
  }
  {
    Table t = makeTable ();                                          // a name longer than the field stops at the field
    setEntry (t.entries, 4, 300000, 300095, 0, "0123456789012345678901234567890123456789");
    uint32_t number = 0;
    uint64_t lo = 0, hi = 0;
    assert (slotGptFind (t.entries.data (), t.p, "0123456789012345678901234567890123456789", nullptr, &number, &lo, &hi) == slotGptEntry);
    assert (slotGptFind (t.entries.data (), t.p, "boot_a", "boot_b", &number, &lo, &hi) == slotGptOk);
  }
  {
    Table t = makeTable ();
    setEntry (t.entries, 5, 200000, 200095, 0, "boot_a");
    uint32_t number = 0; uint64_t lo = 0, hi = 0;
    assert (slotGptFind (t.entries.data (), t.p, "boot_a", "boot_b", &number, &lo, &hi) == slotGptEntry);   // two of them: refuse
  }
  {
    Table t = makeTable ();
    setEntry (t.entries, 2, 65696, 65790, 0, "boot_b");              // one block short of boot_a
    uint32_t number = 0; uint64_t lo = 0, hi = 0;
    assert (slotGptFind (t.entries.data (), t.p, "boot_a", "boot_b", &number, &lo, &hi) == slotGptPair);
  }
  {
    Table t = makeTable ();
    setEntry (t.entries, 1, kFirstUsable - 1, kFirstUsable + 95, 0, "boot_a");
    uint32_t number = 0; uint64_t lo = 0, hi = 0;
    assert (slotGptFind (t.entries.data (), t.p, "boot_a", "boot_b", &number, &lo, &hi) == slotGptEntry);   // over the reserved area
  }
  {
    Table t = makeTable ();
    setEntry (t.entries, 1, 65600, kLastUsable + 1, 0, "boot_a");
    uint32_t number = 0; uint64_t lo = 0, hi = 0;
    assert (slotGptFind (t.entries.data (), t.p, "boot_a", "boot_b", &number, &lo, &hi) == slotGptEntry);   // past the last usable block
  }
  {
    Table t = makeTable ();
    uint32_t number = 0; uint64_t lo = 0, hi = 0;
    assert (slotGptFind (t.entries.data (), t.p, "boot_x", nullptr, &number, &lo, &hi) == slotGptEntry);
  }
}

// One bit moves, twice-marked says so, and the neighbours keep their bytes.
static void checkBit (void)
{
  Table t = makeTable ();
  uint64_t lo = 0, hi = 0;
  const uint32_t number = findBootA (t, &lo, &hi);
  const std::vector<uint8_t> before = t.entries;
  assert (slotGptSetBit (t.entries.data (), number, kSuccessBit));
  assert (slotGptAttrs (t.entries.data (), number) == (1ULL << kSuccessBit));
  assert (!slotGptSetBit (t.entries.data (), number, kSuccessBit));  // already successful: change nothing, report it
  assert (slotGptSetBit (t.entries.data (), number, 48));            // the priority field is a different bit
  assert (slotGptAttrs (t.entries.data (), number) == ((1ULL << kSuccessBit) | (1ULL << 48)));
  assert (memcmp (before.data () + 2 * 128, t.entries.data () + 2 * 128, 128) == 0);   // boot_b untouched
  assert (memcmp (before.data () + 1 * 128, t.entries.data () + 1 * 128, 48) == 0);    // boot_a up to the attributes untouched
  size_t changed = 0;
  for (size_t i = 0; i < before.size (); i++) {
    if (before[i] == t.entries[i]) continue;
    assert (i >= size_t (number - 1) * 128 + 48 && i < size_t (number - 1) * 128 + 56);  // the attributes field, and nowhere else
    ++changed;
  }
  assert (changed == 1);                                             // both bits land in the same byte of that field
  assert (!slotGptArraySealed (t.entries.data (), t.p));             // until the header is resealed the array is unmeasured
}

// After a reseal both the array and the header measure themselves again, and doing it twice changes nothing.
static void checkReseal (void)
{
  Table t = makeTable ();
  uint64_t lo = 0, hi = 0;
  const uint32_t number = findBootA (t, &lo, &hi);
  assert (slotGptSetBit (t.entries.data (), number, kSuccessBit));
  slotGptReseal (t.primary.data (), t.entries.data (), t.p);
  SlotGptHeader again;
  assert (slotGptReadHeader (t.primary.data (), kBlock, kPrimary, kBackup, &again) == slotGptOk);
  assert (again.entriesCrc == slotCrc32 (t.entries.data (), t.entries.size ()));
  assert (slotGptArraySealed (t.entries.data (), again));
  const std::vector<uint8_t> once = t.primary;
  slotGptReseal (t.primary.data (), t.entries.data (), t.p);
  assert (once == t.primary);
  // A reseal moves exactly the two CRC fields, which is what lets the driver name them in its read-back check.
  const std::vector<uint8_t> fresh = makeTable ().primary;
  const SlotGptRange headerRanges[] = { { 16, 19 }, { 88, 91 } };
  assert (slotGptDiffWithin (fresh.data (), t.primary.data (), 92, headerRanges, 2));
}

// The read-back check: changed bytes inside the named ranges pass, anything else fails, and "identical" is not a change.
static void checkDiff (void)
{
  Table t = makeTable ();
  const std::vector<uint8_t> before = t.entries;
  uint64_t lo = 0, hi = 0;
  const uint32_t number = findBootA (t, &lo, &hi);
  assert (slotGptSetBit (t.entries.data (), number, kSuccessBit));
  const SlotGptRange attrs[] = { { uint32_t ((number - 1) * 128 + 48), uint32_t ((number - 1) * 128 + 55) } };
  assert (slotGptDiffWithin (before.data (), t.entries.data (), before.size (), attrs, 1));
  assert (!slotGptDiffWithin (before.data (), before.data (), before.size (), attrs, 1));
  auto stray = t.entries; stray[7 * 128 + 5] ^= 0x40;
  assert (!slotGptDiffWithin (before.data (), stray.data (), before.size (), attrs, 1));
}

// The backup copy is only usable if it agrees with the primary, and its array has to fit before the header.
static void checkBackup (void)
{
  Table t = makeTable ();
  uint64_t entriesLba = 0;
  uint32_t blocks = 0;
  assert (slotGptBackupArray (t.b, t.p, kTotal, &entriesLba, &blocks));
  assert (entriesLba == kBackupEntries && blocks == kEntryBlocks);
  auto reject = [&] (std::vector<uint8_t> block) {
    SlotGptHeader bad;
    assert (slotGptReadHeader (block.data (), kBlock, kBackup, kPrimary, &bad) == slotGptOk);
    assert (!slotGptBackupArray (bad, t.p, kTotal, &entriesLba, &blocks));
  };
  auto bad = t.backup; putLe32 (bad.data () + 80, 96); seal (bad);
  reject (bad);                                                       // different entry count
  bad = t.backup; putLe64 (bad.data () + 48, kLastUsable - 1); seal (bad);
  reject (bad);                                                       // different usable area
  bad = t.backup; putLe32 (bad.data () + 88, t.p.entriesCrc ^ 1u); seal (bad);
  reject (bad);                                                       // a different array
  bad = t.backup; putLe64 (bad.data () + 72, kTotal - 4); seal (bad);
  assert (slotGptReadHeader (bad.data (), kBlock, kBackup, kPrimary, &t.b) == slotGptShape);  // it would run over the header itself
}

int main (void)
{
  checkCrc ();
  checkParse ();
  checkFind ();
  checkBit ();
  checkReseal ();
  checkDiff ();
  checkBackup ();
  printf ("SlotGptMath: all checks passed (%u KiB blocks, %u entries, bit %u, both copies)\n", kBlock / 1024, kEntryCount, kSuccessBit);
  return 0;
}

