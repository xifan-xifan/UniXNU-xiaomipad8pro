// SPDX-License-Identifier: BSD-2-Clause-Patent
// What the display driver presented, at millisecond resolution, from the driver's own counter.
//
//   gop-flip-sampler [seconds] [interval-ms] [--selftest]
//
// The fullscreen rounds measure the transition with the harness's own display link, and a process whose window is being
// resized can pause and burst its own callbacks without the panel doing anything: those buckets have shown 0 next to 32 on
// a 120 Hz panel. This reads machdep.native_gop_cursor, whose flips counter is what the driver programmed into the DPU, so
// a gap here is a gap on the panel and a gap there alone is a gap in one client's bookkeeping.
//
// One row per sample, on stdout, tab separated:
//   uptime_ns  epoch_ms  flips  swaps  copies
// The epoch column exists so the harness's `fs: toggle N issued at <ms>` / `epoch=` lines land next to these rows without
// anybody converting time bases by hand.

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/sysctl.h>

#define OID_NAME "machdep.native_gop_cursor"

// Pull one unsigned field out of the row: "flips=32031". Returns -1 when the word is absent, so a renamed field reads as
// missing rather than as a counter that stopped - which is exactly the difference a round has to be able to tell.
static long long field(const char *row, const char *name)
{
    size_t n = strlen(name);
    for (const char *p = row; (p = strstr(p, name)) != NULL; p += n) {
        if ((p == row || p[-1] == ' ') && p[n] == '=')
            return strtoll(p + n + 1, NULL, 10);
    }
    return -1;
}

static int selftest(void)
{
    const char *row = "plane=on shown=1 swaps=502 moves=0 surface_changes=476 seed_changes=0 cache_mode=0x400 refused=23 "
                      "direct=18 flips=32031 cursor-copies=3";
    struct { const char *name; long long want; } want[] = {
        { "flips", 32031 }, { "swaps", 502 }, { "cursor-copies", 3 },
    };
    int bad = 0;
    for (unsigned i = 0; i < sizeof(want) / sizeof(want[0]); i++) {
        long long got = field(row, want[i].name);
        if (got != want[i].want) {
            fprintf(stderr, "gop-flip-sampler: %s read %lld of \"%s\"\n", want[i].name, got, row);
            bad++;
        }
    }
    // "cursor-copies=3" must not be read as "copies=3" through a suffix match on a field the row also spells whole: the
    // guard is the space or start of row before the name, and a name that only ever appears as a suffix has to come back -1.
    if (field("cursor-copies=9", "copies") != -1) {
        fprintf(stderr, "gop-flip-sampler: a suffix matched as a field\n");
        bad++;
    }
    if (field("flips=1 flips=2", "flips") != 1) {
        fprintf(stderr, "gop-flip-sampler: a repeated field did not take the first\n");
        bad++;
    }
    printf("gop-flip-sampler: row parsing %s\n", bad ? "FAILED" : "passed");
    return bad ? 1 : 0;
}

int main(int argc, char *argv[])
{
    if (argc > 1 && strcmp(argv[1], "--selftest") == 0)
        return selftest();
    double seconds = argc > 1 ? atof(argv[1]) : 30.0;
    double interval_ms = argc > 2 ? atof(argv[2]) : 5.0;
    if (seconds <= 0 || interval_ms <= 0) {
        fprintf(stderr, "usage: gop-flip-sampler [seconds] [interval-ms] [--selftest]\n");
        return 2;
    }
    if (geteuid() != 0) {
        fputs("gop-flip-sampler: root required\n", stderr);
        return 1;
    }
    const struct timespec nap = { (long)(interval_ms / 1000.0), (long)((interval_ms - 1000.0 * (long)(interval_ms / 1000.0)) * 1e6) };
    const long long stop_ns = (long long)(seconds * 1e9);
    long long first = 0;
    char row[1024];
    printf("uptime_ns\tepoch_ms\tflips\tswaps\tcopies\n");
    for (;;) {
        size_t len = sizeof(row) - 1;
        if (sysctlbyname(OID_NAME, row, &len, NULL, 0) != 0) {
            fprintf(stderr, "gop-flip-sampler: %s: %s\n", OID_NAME, strerror(errno));
            return 1;
        }
        row[len > 0 ? len : 0] = 0;
        long long t = 0;
        struct timespec ts;
        if (clock_gettime(CLOCK_UPTIME_RAW, &ts) == 0)
            t = (long long)ts.tv_sec * 1000000000LL + ts.tv_nsec;
        if (!first)
            first = t;
        printf("%lld\t%lld\t%lld\t%lld\t%lld\n", t - first, (long long)(time(NULL) * 1000),
               field(row, "flips"), field(row, "swaps"), field(row, "cursor-copies"));
        fflush(stdout);
        if (t - first >= stop_ns)
            break;
        nanosleep(&nap, NULL);
    }
    return 0;
}
