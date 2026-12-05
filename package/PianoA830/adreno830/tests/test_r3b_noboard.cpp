/* SPDX-License-Identifier: MIT */
/* host-test: A830Dcvs.cpp A830PowerState.cpp A830Recovery.cpp platform/sm8750/Sm8750Tsens.c
 * A lost board thermistor pair with the SoC tsensors alive: noBoardLevel decides between the old floor latch and a cap
 * bound by the die ladder (piano-gpu-noboard, machdep.piano_gpu_noboard). The frozen feed of the 2026-12-05 warm-reset
 * boots is the shape: rounds and sample_us stop moving while raw keeps reading. */
#define A830_R3B_ENTRY runR3bForNoBoard
#include "test_a830r3b.cpp"
#undef A830_R3B_ENTRY

/* Keep the board pair frozen and let the clock run: 100 ms of guard time per call, the guard's own cadence. */
static void frozenB(unsigned n, int deci, const piano_gpu_temps &b)
{
    for (unsigned i = 0; i < n; ++i) tickB(deci, 100000000, b);
}

int main()
{
    /* The opening the board feed gives, so the guard is open and high before the feed is lost. */
    bootB(); openB(); driveB(90);
    CHECK(qual.openedAt() && qual.high() && dcvs.ceiling() > 1);
    piano_gpu_temps stuck = board(24);
    stuck.age_ms[0] = stuck.age_ms[1] = 12;

    /* Default (noBoardLevel 0): the old latch. The stale pair is read as unhealthy and the floor holds. */
    CHECK(qual.thermal().noBoardLevel == 0);
    frozenB(400, 740, stuck);
    CHECK(qual.thermal().cause == A830R3bThermal::CauseHard && !qual.thermal().healthy);
    CHECK(power.qualificationCap() == 1);

    /* A level set: the guard keeps working from the tsensors. The ladder runs again, so the GPU leaves the floor; the
     * bound only shows as the binding limit when it sits under the ladder's step. */
    bootB(); openB(); driveB(90);
    qual.thermal().noBoardLevel = 9;
    frozenB(400, 740, stuck);
    CHECK(qual.thermal().boardLost && qual.thermal().healthy);
    CHECK(power.qualificationCap() > 1 && qual.thermal().cause != A830R3bThermal::CauseHard);
    qual.thermal().noBoardLevel = 5;
    frozenB(30, 740, stuck);
    CHECK(qual.thermal().cause == A830R3bThermal::CauseNoBoard);
    CHECK(power.qualificationCap() <= 5 && power.qualificationCap() > 1);

    /* A hot SoC reading is still the floor with a level set, and the lost feed alone never halts the guard. */
    bootB(); openB(); driveB(90);
    qual.thermal().noBoardLevel = 9;
    frozenB(300, 740, stuck);
    CHECK(!qual.failedAt());
    frozenB(20, 880, stuck);
    CHECK(qual.thermal().cause == A830R3bThermal::CauseHard && power.qualificationCap() == 1);

    /* And it comes back with the feed: rounds moving again means the board pair binds the cap once more, not the fallback. */
    piano_gpu_temps live = stuck;
    for (unsigned r = 25; r < 30; ++r) { live = board(r); live.age_ms[0] = live.age_ms[1] = 12; tickB(740, 100000000, live); }
    CHECK(!qual.thermal().boardLost && qual.thermal().cause != A830R3bThermal::CauseNoBoard);

    std::printf("PASS: lost board pair with the SoC tsensors alive: noBoardLevel caps the guard instead of latching the floor, cause NoBoard binds under the ladder, a hot die still floors, and a moving feed takes the bound back (%u checks)\n", gChecks);
    return 0;
}
