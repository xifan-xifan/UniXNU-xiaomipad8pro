// SPDX-License-Identifier: BSD-2-Clause-Patent
// The GPT bookkeeping behind ABL's A/B slot-success bit, as plain C++ so that it is host-tested
// (tests/SlotGptMath.cpp) before anything points it at a LUN. ABL reads bit 54 (slot successful) of boot_a's GPT entry on the
// boot LUN, and it reads the entry array's CRC and the header's CRC after it, in both GPT copies: an unsealed write is a board
// that no longer boots. The same write from Linux is tooling/persist/maint-session.py's slot-success-crc step; the maintenance
// session learned there that the backup entry array starts BEFORE the last five LBAs, and that the protective MBR (LBA 0) must
// never be touched.
#ifndef NATIVE_UFS_SLOT_GPT_MATH_H
#define NATIVE_UFS_SLOT_GPT_MATH_H

#include <cstddef>
#include <cstdint>
#include <cstring>

// Standard reflected CRC-32 (the GPT's and zlib's). `header` treats bytes 16..19 as zero, which is how a GPT header holds its
// own CRC: the field is zeroed while the rest is measured.
static inline uint32_t slotCrc32 (const uint8_t *data, size_t bytes, bool header = false)
{
  uint32_t table [256];
  for (uint32_t i = 0; i < 256; i++) {
    uint32_t c = i;
    for (int k = 0; k < 8; k++) c = (c & 1) ? 0xEDB88320u ^ (c >> 1) : c >> 1;
    table[i] = c;
  }
  uint32_t crc = 0xFFFFFFFFu;
  for (size_t i = 0; i < bytes; i++) {
    const uint8_t byte = header && i >= 16 && i < 20 ? uint8_t (0) : data[i];
    crc = table[(crc ^ byte) & 0xff] ^ (crc >> 8);
  }
  return crc ^ 0xFFFFFFFFu;
}

enum {
  slotGptOk = 0,
  slotGptSignature,        // not "EFI PART"
  slotGptHeaderCrc,        // the header does not measure itself
  slotGptGeometry,         // wrong revision, header size, reserved field, or current/alternate LBA
  slotGptShape,            // entry array outside what this write can handle
  slotGptEntry,            // the entry asked for is missing or is not the named partition
  slotGptPair              // the A/B pair is not there with one shared size
};

// One 4096-byte block: the GPT header of a copy.
struct SlotGptHeader {
  uint32_t headerBytes, entryCount, entrySize, entriesCrc;
  uint64_t entriesLba, firstUsable, lastUsable, currentLba, alternateLba;
};

static inline uint16_t slotLe16 (const uint8_t *p) { return uint16_t (p[0]) | (uint16_t (p[1]) << 8); }
static inline uint32_t slotLe32 (const uint8_t *p)
{
  return uint32_t (p[0]) | (uint32_t (p[1]) << 8) | (uint32_t (p[2]) << 16) | (uint32_t (p[3]) << 24);
}
static inline uint64_t slotLe64 (const uint8_t *p) { return uint64_t (slotLe32 (p)) | (uint64_t (slotLe32 (p + 4)) << 32); }
static inline void slotPutLe32 (uint8_t *p, uint32_t v)
{
  p[0] = uint8_t (v); p[1] = uint8_t (v >> 8); p[2] = uint8_t (v >> 16); p[3] = uint8_t (v >> 24);
}

// Read and validate a header block. `currentLba` is where this copy lives (1 for the primary, total-1 for the backup).
static inline int slotGptReadHeader (const uint8_t *block, uint32_t blockSize, uint64_t currentLba, uint64_t alternateLba,
                                     SlotGptHeader *out)
{
  if (memcmp (block, "EFI PART", 8) != 0) return slotGptSignature;
  const uint32_t headerBytes = slotLe32 (block + 12);
  if (slotLe32 (block + 8) != 0x00010000u || slotLe32 (block + 20) != 0 ||
      headerBytes < 92 || headerBytes > blockSize ||
      slotLe64 (block + 24) != currentLba || slotLe64 (block + 32) != alternateLba ||
      slotCrc32 (block, headerBytes, true) != slotLe32 (block + 16)) {
    return slotGptGeometry;
  }
  out->headerBytes = headerBytes;
  out->firstUsable = slotLe64 (block + 40);
  out->lastUsable = slotLe64 (block + 48);
  out->entriesLba = slotLe64 (block + 72);
  out->entryCount = slotLe32 (block + 80);
  out->entrySize = slotLe32 (block + 84);
  out->entriesCrc = slotLe32 (block + 88);
  out->currentLba = currentLba;
  out->alternateLba = alternateLba;
  if (out->entrySize != 128 || out->entryCount == 0 || out->entryCount > 512 || out->entriesLba < 2) return slotGptShape;
  const uint32_t blocks = (out->entryCount * 128 + blockSize - 1) / blockSize;
  if (blocks > 4 || out->lastUsable < out->firstUsable) return slotGptShape;
  if (currentLba > alternateLba) {
    // The backup copy keeps its array between the last usable block and this header, so the usable-area test below does not apply to it.
    if (out->entriesLba <= out->lastUsable || out->entriesLba + blocks > currentLba) return slotGptShape;
  } else if (out->firstUsable < out->entriesLba + blocks) return slotGptShape;
  return slotGptOk;
}

// The entry array's own CRC must match what the header says.
static inline bool slotGptArraySealed (const uint8_t *entries, const SlotGptHeader &h)
{
  return slotCrc32 (entries, size_t (h.entryCount) * 128) == h.entriesCrc;
}

static inline bool slotGptEntryUsed (const uint8_t *entry)
{
  for (unsigned i = 0; i < 16; i++) if (entry[i]) return true;
  return false;
}

// The UTF-16LE name at +56 equals an ASCII name (`boot_a`), with nothing after it.
static inline bool slotGptNameIs (const uint8_t *entry, const char *name)
{
  for (unsigned i = 0; ; i++) {
    if (56 + 2 * i + 2 > 128) return false;              // the field is full: no room left for a terminator, and nothing past it to read
    const uint16_t unit = slotLe16 (entry + 56 + 2 * i);
    if (name[i] == 0) return unit == 0;
    if (unit != uint8_t (name[i])) return false;
  }
}

// Find `name` in an entry array: its 1-based number and the extent it claims. The pair partner (`pair`, may be null) must exist
// with the same size, which is what makes "this is the A/B slot pair" more than a name match.
static inline int slotGptFind (const uint8_t *entries, const SlotGptHeader &h, const char *name, const char *pair,
                               uint32_t *number, uint64_t *lo, uint64_t *hi)
{
  uint64_t pairSize = 0;
  bool found = false;
  for (uint32_t i = 0; i < h.entryCount; i++) {
    const uint8_t *entry = entries + size_t (i) * 128;
    if (!slotGptEntryUsed (entry)) continue;
    const uint64_t start = slotLe64 (entry + 32), end = slotLe64 (entry + 40);
    if (start > h.lastUsable || end < start || end > h.lastUsable) return slotGptEntry;
    if (slotGptNameIs (entry, name)) {
      if (found) return slotGptEntry;                       // two boot_a entries: refuse
      if (start < h.firstUsable) return slotGptEntry;    // it reaches into the area the table itself reserves
      *number = i + 1;
      *lo = start;
      *hi = end;
      found = true;
    } else if (pair && slotGptNameIs (entry, pair)) {
      if (pairSize && pairSize != end - start) return slotGptPair;
      pairSize = end - start;
    }
  }
  if (!found) return slotGptEntry;
  if (pair && pairSize != *hi - *lo) return slotGptPair;
  return slotGptOk;
}

static inline uint64_t slotGptAttrs (const uint8_t *entries, uint32_t number)
{
  return slotLe64 (entries + size_t (number - 1) * 128 + 48);
}

// Set `bit` in entry `number`'s attributes; false when it was already set (nothing to write).
static inline bool slotGptSetBit (uint8_t *entries, uint32_t number, unsigned bit)
{
  uint8_t *at = entries + size_t (number - 1) * 128 + 48;
  const uint64_t old = slotLe64 (at);
  if (old & (1ULL << bit)) return false;
  const uint64_t now = old | (1ULL << bit);
  for (unsigned i = 0; i < 8; i++) at[i] = uint8_t (now >> (8 * i));
  return true;
}

// Reseal a copy after its entry array changed: the array CRC at header+88, then the header CRC over its own headerBytes.
static inline void slotGptReseal (uint8_t *header, const uint8_t *entries, const SlotGptHeader &h)
{
  slotPutLe32 (header + 88, slotCrc32 (entries, size_t (h.entryCount) * 128));
  slotPutLe32 (header + 16, 0);
  slotPutLe32 (header + 16, slotCrc32 (header, h.headerBytes, true));
}

struct SlotGptRange { uint32_t first, last; };             // inclusive byte range

// Whether two same-size buffers differ only inside `ranges` (non-empty, and something must differ).
static inline bool slotGptDiffWithin (const uint8_t *a, const uint8_t *b, size_t bytes, const SlotGptRange *ranges,
                                      unsigned count)
{
  bool any = false;
  for (size_t i = 0; i < bytes; i++) {
    if (a[i] == b[i]) continue;
    any = true;
    bool inside = false;
    for (unsigned r = 0; r < count; r++) {
      if (i >= ranges[r].first && i <= ranges[r].last) { inside = true; break; }
    }
    if (!inside) return false;
  }
  return any;
}

// The backup copy's own entry array: where it starts and how many blocks it takes. The primary and the backup must agree on
// count, size and CRC, which is what makes the backup array a copy of the primary's rather than something else.
static inline bool slotGptBackupArray (const SlotGptHeader &backup, const SlotGptHeader &primary, uint64_t total,
                                       uint64_t *entriesLba, uint32_t *blocks)
{
  if (backup.entryCount != primary.entryCount || backup.entrySize != primary.entrySize ||
      backup.entriesCrc != primary.entriesCrc || backup.firstUsable != primary.firstUsable ||
      backup.lastUsable != primary.lastUsable) return false;
  const uint32_t n = (primary.entryCount * 128 + 4095) / 4096;
  if (backup.entriesLba + n > total - 1) return false;
  *entriesLba = backup.entriesLba;
  *blocks = n;
  return true;
}

#endif  // NATIVE_UFS_SLOT_GPT_MATH_H