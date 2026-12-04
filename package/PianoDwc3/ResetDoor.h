// SPDX-License-Identifier: BSD-2-Clause-Patent
// The USB console's `reset' asks the platform for a restart with PEHaltRestart(kPERestartCPU). On the 27.3 line that entry has
// twice left the tablet running with no userspace and no restart: the platform refused, PEHaltRestart came back or hung, and
// nothing ended the boot, so the only way out was 15-20 s on the power button (docs/halt.md, the parks of 2026-12-05 02:15 and
// 04:46). The kernel's own backstop for that is the Gunyah watchdog: piano-restart-failover (k27 0079-0084) takes
// PIANO_WDT_RESTART, freezes every keeper's ping and lets the 32 s bite end what the platform would not - but its clock is
// armed once per boot, so a second restart request in the same boot is left with no deadline at all, and an arm that declines
// (piano-restart-failover=0, or a conduit that is not SMC) leaves the same hole silently.
//
// This header is the decision the driver makes around that: who has to take the watchdog, and what the console has to say about
// it. Pure logic, host-tested in tests/reset_door_host.cpp; the driver does the calling.
#ifndef PIANO_DWC3_RESET_DOOR_H
#define PIANO_DWC3_RESET_DOOR_H

#include <stdint.h>

namespace resetdoor {

// PIANO_WDT_RESTART, osfmk/arm64/piano_guard_policy.h:17 (k27 0080). The kernel's header is not on a kext's include path, so
// the bit is named here and the host test pins its value, because a wrong bit silently holds somebody else's watchdog.
constexpr uint32_t kRestartHolder = 0x8u;

enum class Action : uint8_t { none, take };

struct Decision {
  Action action;
  bool ping;            // pet once when taking, so the bite counts from this moment and not from some earlier keeper's ping
  bool armFirst;        // ask the kernel for its own failover clock before the platform is asked, so its reason is on the console
  const char *why;
};

// platformRefused: PEHaltRestart came back, so the platform did not take the restart. Asked before the call with
// platformRefused false, this only reports that the kernel's clock is worth arming; asked after the call with the watchdog's
// real state, it decides whether the driver has to take the watchdog itself.
inline Decision decide(bool watchdogEnabled, uint32_t holders, bool platformRefused) {
  if (!platformRefused) {
    return {Action::none, false, true,
            "the platform has not refused yet: the kernel's failover clock is armed first, so its reason reaches the console"};
  }
  if (!watchdogEnabled) {
    return {Action::none, false, false,
            "the platform refused and the watchdog answers to nobody (native only, and no holder has enabled it): this reset "
            "is on its own"};
  }
  const bool before = (holders & kRestartHolder) != 0;
  return {Action::take, true, false,
          before ? "the platform refused: the restart holder already has the watchdog, so the freeze is what matters here"
                 : "the platform refused: taking the watchdog with every keeper frozen, so the bite ends this boot"};
}

}  // namespace resetdoor

#endif  // PIANO_DWC3_RESET_DOOR_H
