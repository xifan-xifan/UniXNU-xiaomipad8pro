// SPDX-License-Identifier: GPL-2.0-or-later
// Whether the driver publishes IOMobileFramebufferLegacy's `SupportRelbufInfoCb` capability, and why not when it does not.
//
// WindowServer asks for the release-buffer notification when a display registers (it logs
// `Display 1 relbuf info notification enable failed: 0xe00002c7` when the capability is absent), and a CAMetalLayer client's
// drawable `presentedTime` is filled from the time carried on that callback. Without it, the swap's latch reaches CoreAnimation's
// display heartbeat through frame info (machdep.native_gop_frame_info_*, GopFrameInfo.h) and nothing reaches the drawable: measured
// on ul243-vbl on 2026-12-12, 1147 swaps reported with their latch and 0 send errors, against `zero_presented_time` 1981 of 1981 in
// a 60 s 60 fps run whose client link settled at 33.02 Hz.
//
// The capability needs the per-swap latch the job path publishes (frame info mode on, work-loop completion source alive). The
// direct-scanout route was excluded when the callback first landed, before any unit had been run with both; the opt-in word below
// asks for that pair, so it is graded against a client's presentedTime and link cadence instead of being assumed either way.
#pragma once

#include <stdint.h>

namespace goprelbuf {

enum : uint32_t { kBlockerNone = 0, kBlockerFrameInfo, kBlockerNoJobDone, kBlockerDirect };

// The first term that refuses the capability, kBlockerNone when all of them hold.
// `directOptIn` is native-gop-relbuf-direct (default 0: the behaviour every unit has run with).
constexpr uint32_t blocker(bool frameInfo, bool jobDone, bool direct, bool directOptIn)
{
    if (!frameInfo)
        return kBlockerFrameInfo;       // no latch per swap, so there would be no time to send
    if (!jobDone)
        return kBlockerNoJobDone;       // the deferred completions are off: nothing retires a swap to report
    if (direct && !directOptIn)
        return kBlockerDirect;          // the direct route is on and the opt-in word is absent
    return kBlockerNone;
}

constexpr bool publishes(bool frameInfo, bool jobDone, bool direct, bool directOptIn)
{
    return blocker(frameInfo, jobDone, direct, directOptIn) == kBlockerNone;
}

constexpr const char *blockerName(uint32_t term)
{
    switch (term) {
        case kBlockerFrameInfo: return "frame info off";
        case kBlockerNoJobDone: return "no work-loop completion source";
        case kBlockerDirect: return "direct scanout (native-gop-relbuf-direct=1 to try the pair)";
        default: return "none";
    }
}

}  // namespace goprelbuf
