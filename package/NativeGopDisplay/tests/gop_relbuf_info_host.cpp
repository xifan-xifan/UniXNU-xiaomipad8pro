// SPDX-License-Identifier: GPL-2.0-or-later
// The truth table of the release-buffer capability: who is refused, and by which term (GopRelbufInfo.h).
// Every installed unit so far has been refused by kBlockerDirect, and WindowServer has logged
// `Display 1 relbuf info notification enable failed: 0xe00002c7` on each boot since the capability first existed.

#include "../GopRelbufInfo.h"

#include <cstdio>

static int checks = 0, failures = 0;

static void expect(uint32_t want, bool frameInfo, bool jobDone, bool direct, bool optIn, const char *why)
{
    ++checks;
    const uint32_t got = goprelbuf::blocker(frameInfo, jobDone, direct, optIn);
    if (got != want) {
        ++failures;
        std::printf("%s: wanted %u (%s), got %u (%s)\n", why, want, goprelbuf::blockerName(want), got,
                    goprelbuf::blockerName(got));
    }
}

int main()
{
    // The pair every unit has run with: frame info on, completions alive, the direct route on, no opt-in word.
    expect(goprelbuf::kBlockerDirect, true, true, true, false, "installed line refuses the pair");
    // With the opt-in, that same state publishes it.
    expect(goprelbuf::kBlockerNone, true, true, true, true, "native-gop-relbuf-direct=1 asks for the pair");
    // Without the direct route, the capability has always been published when the other terms held.
    expect(goprelbuf::kBlockerNone, true, true, false, false, "no direct route, no opt-in needed");
    // The two terms that make a reported time impossible, and they outrank the direct route.
    expect(goprelbuf::kBlockerFrameInfo, false, true, false, true, "no frame info, nothing to report");
    expect(goprelbuf::kBlockerNoJobDone, true, false, false, true, "no completion source, nothing retires");
    expect(goprelbuf::kBlockerFrameInfo, false, true, true, true, "frame info outranks the opt-in");
    expect(goprelbuf::kBlockerNoJobDone, true, false, true, true, "job done outranks the direct route");

    ++checks;
    if (goprelbuf::publishes(true, true, true, false) || !goprelbuf::publishes(true, true, true, true)) {
        ++failures;
        std::printf("publishes disagrees with blocker on the direct pair\n");
    }
    std::printf("gop_relbuf_info: %d checks, %d failures\n", checks, failures);
    return failures != 0;
}
