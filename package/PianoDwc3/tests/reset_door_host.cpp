// SPDX-License-Identifier: BSD-2-Clause-Patent
// Host test of ResetDoor.h: the decision around PEHaltRestart on the USB console's reset, with no kernel and no tablet.
#include <cstdio>
#include <cstring>
#include <string>

#include "ResetDoor.h"

static int failures = 0;

static void check(bool ok, const char *what) {
  if (!ok) { std::printf("  FAIL %s\n", what); ++failures; }
}

int main(int argc, char **argv) {
  const bool verbose = argc > 1 && argv[1][0] == 'v';
  const uint32_t other = 0x1u;               // some other holder (the boot guard's)
  const uint32_t ours = resetdoor::kRestartHolder;

  // The kernel's bit, pinned: holding the wrong watchdog would leave the restart unbackstopped and look like success.
  check(ours == 0x8u, "PIANO_WDT_RESTART is 0x8");

  // Before the platform is asked: nothing is touched, but the kernel's own clock is armed first so a decline is on the console.
  {
    const resetdoor::Decision d = resetdoor::decide(true, 0u, false);
    check(d.action == resetdoor::Action::none, "a restart that has not been refused takes nothing");
    check(!d.ping, "and does not pet");
    check(d.armFirst, "the kernel clock is armed before the platform is asked");
    if (verbose) std::printf("  note %s\n", d.why);
  }

  // Refused, watchdog answering, holder not yet taken: the driver takes it, and pets so the 32 s counts from now.
  {
    const resetdoor::Decision d = resetdoor::decide(true, other, true);
    check(d.action == resetdoor::Action::take, "a refused restart takes the watchdog");
    check(d.ping, "and pets once");
    check(!d.armFirst, "the clock was already armed on the way in");
    check(std::strstr(d.why, "taking the watchdog") != nullptr, "and says it is taking it");
  }

  // Refused with the kernel's holder already on the watchdog: still take (idempotent) and still freeze, because the freeze is
  // what keeps the other keepers from hiding the stall; the line says which case this was.
  {
    const resetdoor::Decision d = resetdoor::decide(true, other | ours, true);
    check(d.action == resetdoor::Action::take, "the freeze is asked for even when the holder is already there");
    check(d.ping, "with a pet");
    check(std::strstr(d.why, "already has the watchdog") != nullptr, "and says the holder was already there");
  }

  // Refused with no watchdog at all: the driver must not pretend, and must not pet a watchdog that is off.
  {
    const resetdoor::Decision d = resetdoor::decide(false, 0u, true);
    check(d.action == resetdoor::Action::none, "no watchdog means nothing to take");
    check(!d.ping, "and nothing to pet");
    check(std::strstr(d.why, "on its own") != nullptr, "and the console is told this reset is on its own");
  }

  if (failures) { std::printf("reset_door: %d failure(s)\n", failures); return 1; }
  std::printf("reset_door: all passed\n");
  return 0;
}
