// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <stdint.h>

namespace pianodpu::flip {

constexpr uint32_t kSurfaceWriteCombined = 0x400;   // IOSurface's requested mode

template <class BootArg>
bool readCleanSkip(uint32_t flipLevel, BootArg bootArg)
{
  return flipLevel == 4 && bootArg("piano-dpu-clean-skip", 1) == 1;   // installed default; explicit 0 keeps the full-clean control
}

enum class CleanReason : unsigned {
  eligible,
  forced,
  handoff,
  unknownMode,
  mode,
  attributes,
  backing,
  initialClean,
  count
};

inline const char *cleanReasonName(CleanReason reason)
{
  constexpr const char *names[] = {"eligible", "forced", "handoff", "unknown-mode", "mode", "attrs", "backing", "init-clean"};
  static_assert(sizeof names / sizeof names[0] == unsigned(CleanReason::count));
  return names[unsigned(reason)];
}

struct CleanPages {
  unsigned wc = 0, other = 0, unknown = 0;
  bool allWriteCombined() const { return wc && !other && !unknown; }
};

// Inspect the entire wired allocation, including pages outside this flip's pixel range.
template<class Page, class Attribute>
CleanPages cachePages(unsigned count, Page page, Attribute attribute, unsigned mask, unsigned writeCombined)
{
  CleanPages result;
  for (unsigned i = 0; i < count; ++i) {
    unsigned value = 0;
    if (!attribute(page(i), value)) ++result.unknown;
    else if ((value & mask) == writeCombined) ++result.wc;
    else ++result.other;
  }
  return result;
}

inline CleanReason cleanEligibility(uint32_t mode, const CleanPages &pages)
{
  if (!mode) return CleanReason::unknownMode;
  if (mode != kSurfaceWriteCombined) return CleanReason::mode;
  return pages.allWriteCombined() ? CleanReason::eligible : CleanReason::attributes;
}

// One epoch per retained, wired slot. A whole-backing clean covers any later valid subrange, and an epoch whose
// pages are proved write-combined from the start needs neither (prepare's verifyFirst).
struct CleanEpoch {
  bool initialized = false;

  enum class Action { initialized, verified, skipped, fallback, refused };
  struct Result {
    Action action;
    CleanReason reason;
  };

  template<class Clean, class Verify, class Barrier>
  Result prepare(CleanReason reason, bool verifyFirst, Clean clean, Verify verify, Barrier barrier)
  {
    if (reason == CleanReason::eligible) {
      if (initialized) {
        barrier();
        return {Action::skipped, reason};
      }
      // Ask the attribute question before cleaning when the caller allows it. The clean below ends with this same
      // verify, and a window whose pages are all write-combined has no dirty CPU line left to write back, so for such
      // a window the clean answers a question already answered: 935 epochs of an idle desktop's 90 s each cleaned their
      // 26 MB backing and were then called eligible, 7.9 ms of the 10 ms a flip costs (2026-12-11). A window that does
      // not prove out still takes the whole-backing clean path below, unchanged.
      if (verifyFirst && verify() == CleanReason::eligible) {
        initialized = true;
        return {Action::verified, reason};
      }
      if (clean(true)) {
        reason = verify();
        if (reason == CleanReason::eligible) {
          initialized = true;
          return {Action::initialized, reason};
        }
      } else {
        reason = CleanReason::initialClean;
      }
    }
    initialized = false;
    return {clean(false) ? Action::fallback : Action::refused, reason};
  }
};

}  // namespace pianodpu::flip
