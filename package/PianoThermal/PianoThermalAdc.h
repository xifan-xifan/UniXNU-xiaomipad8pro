// SPDX-License-Identifier: BSD-2-Clause-Patent
// PianoThermal B6's hook (PianoThermalAdc.cpp): the three calls PianoThermal.cpp makes. docs/drivers/thermal.md section 12.
#ifndef PIANO_THERMAL_ADC_HOOK_H
#define PIANO_THERMAL_ADC_HOOK_H
#include <stddef.h>
#include <stdint.h>

class IOService;
namespace pianothermal::perf { struct Skin; }

namespace pianothermal::adc {
// piano-thermal-adc (0 off, the default; 1 the board thermistors; 2 the same with every round's raw codes).
uint32_t hookLevel();
// The stock virtual skin sensor's five inputs (Perf.h kSkinChannel order) from the last round, milli-C, each with its bit in
// validMask when its channel is valid and at most three periods old. Returns the virtual reading and its validity.
perf::Skin hookSkin(int32_t milliC[5], uint32_t &validMask);
// Starts the ADC thread (level >= 1): its first round after delayS, then every periodS; svc gets the IORegistry properties.
void hookStart(IOService *svc, uint32_t level, uint32_t periodS, uint32_t delayS);
// How long the ADC loop has gone without changing phase, in ms, or 0 when that is normal: the level is off, the thread is
// idling on purpose (a global stop, or no channel left enabled), the first round has not started, or the last phase is younger
// than three periods. rounds/phase/channel come from the loop itself, and phase is Board::Phase (0 between rounds, 1 inside a
// round, 2 reading a gate pin, 3 converting a channel). PianoThermal's 30 s report says it out loud: a stale skin feed holds
// PianoA830 at its hard clock cap for the rest of the boot, and nothing else in the log admits the feed died rather than the
// board being hot.
uint64_t hookStallMs(uint32_t &rounds, uint32_t &phase, uint32_t &channel);
// A short phrase for where the loop is, with the channel when a channel is named: writes into out and returns it.
const char *hookPhaseName(uint32_t phase, unsigned channel, char *out, size_t size);
// callPlatformFunction("piano-thermal-board-temps", param1 = struct piano_board_temps *): true when filled.
bool hookBoardTemps(void *param1);
bool hookGpuTemps(void *param1);
// callPlatformFunction("piano-thermal-skin-temps", param1 = struct piano_skin_temps *): true when filled (gpu/fullopp1).
bool hookSkinTemps(void *param1);
}  // namespace pianothermal::adc
#endif
