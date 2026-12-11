// SPDX-License-Identifier: BSD-2-Clause-Patent
// Read the DPU's own per-present records, and say where the panel stopped presenting.
//
//   gop-flip-ring [max-records] [--dump] [--selftest]
//
// machdep.piano_dpu_flip_ring (piano-dpu-flip-ring=1 with piano-dpu-flip=4) holds 8192 records of a latched flip of a NEW
// surface: the monotonic microsecond next to INTF1's LINE_COUNT, the frame counter before the flush and after the latch, the
// latch wait, the map/clean work before the flush, and how many vsync interrupts the wait saw (package/PianoDpu/DpuFlipRing.h).
// That is the only instrument on this machine that counts what the panel actually presented, per present: the driver's
// `flips` in machdep.native_gop_cursor moves at 10/s on a 120 Hz panel (a swap bookkeeping, not a frame), and
// machdep.piano_dpu_idle_state's `frames=` stayed 0 across six fullscreen toggles with the clip playing (07:35, 1609 samples,
// flips 1690 -> 2199), because the idle refresh never armed on this install.
//
// Default output is the summary of the gaps between consecutive records, in the panel's own refresh periods: a stall a person
// calls 卡 is a gap here, and nothing else on the unit can see it.

#include <errno.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/sysctl.h>

#define OID_NAME "machdep.piano_dpu_flip_ring"
#define MAGIC 0x31524650u          /* "PFR1" */
#define VERSION 1u

typedef struct { uint64_t us; uint32_t frame_before, frame_after; uint16_t line_before, line_after;
                 uint32_t latch_us, work_us, irqs; } Entry;
typedef struct { uint32_t magic, version, header_bytes, entry_bytes, capacity, count;
                 uint64_t first, total, now_us; uint32_t lines, hz; } Header;

typedef struct { uint64_t n, span_us, mean_us, p50_us, p99_us, max_us;
                 uint64_t over2, over3, over5;            /* gaps over 2, 3, 5 refresh periods */
                 uint64_t worst_at, worst_us; } Summary;

static int cmp_u64(const void *a, const void *b)
{
    uint64_t x = *(const uint64_t *)a, y = *(const uint64_t *)b;
    return x < y ? -1 : (x > y ? 1 : 0);
}

// Gaps between consecutive records. A record whose slot the writer may have reused is already dropped by the kernel, so a
// monotonic clock is trusted here; a backwards clock is reported as a broken ring rather than a negative gap.
static int analyze(const Entry *e, uint64_t n, uint32_t hz, Summary *s)
{
    memset(s, 0, sizeof *s);
    if (n < 2) return 0;
    uint64_t *d = malloc(sizeof(uint64_t) * (size_t)(n - 1));
    if (!d) return -1;
    uint64_t period = hz ? (1000000ull / hz) : 8333ull;
    uint64_t sum = 0, worst = 0, worst_at = 0;
    for (uint64_t i = 1; i < n; i++) {
        if (e[i].us < e[i - 1].us) { free(d); return -2; }
        uint64_t g = e[i].us - e[i - 1].us;
        d[i - 1] = g;
        sum += g;
        if (g > worst) { worst = g; worst_at = i; }
        if (g > 2 * period) s->over2++;
        if (g > 3 * period) s->over3++;
        if (g > 5 * period) s->over5++;
    }
    qsort(d, (size_t)(n - 1), sizeof(uint64_t), cmp_u64);
    s->n = n - 1;
    s->span_us = e[n - 1].us - e[0].us;
    s->mean_us = sum / (n - 1);
    s->p50_us = d[(size_t)((n - 1) / 2)];
    s->p99_us = d[(size_t)((n - 1) * 99 / 100)];
    s->max_us = worst;
    s->worst_at = worst_at;
    s->worst_us = worst;
    free(d);
    return 0;
}

static int selftest(void)
{
    /* 120 Hz, 20 records at the ideal 8.333 ms, with one 100 ms hole after record 9. */
    Entry e[20];
    for (int i = 0; i < 20; i++) {
        memset(&e[i], 0, sizeof e[i]);
        e[i].us = (uint64_t)i * 8333ull + (i > 9 ? 100000ull - 8333ull : 0);
        e[i].frame_before = (uint32_t)i;
        e[i].frame_after = (uint32_t)i + 1;
        e[i].line_after = 7;
    }
    Summary s;
    if (analyze(e, 20, 120, &s) != 0) { fputs("gop-flip-ring: analyze failed\n", stderr); return 1; }
    int bad = 0;
    if (s.max_us < 99000ull || s.max_us > 101000ull) { fprintf(stderr, "gop-flip-ring: max gap %" PRIu64 " us, wanted ~100000\n", s.max_us); bad++; }
    if (s.worst_at != 10) { fprintf(stderr, "gop-flip-ring: worst gap at record %" PRIu64 ", wanted 10\n", s.worst_at); bad++; }
    if (s.over2 != 1 || s.over3 != 1 || s.over5 != 1) { fprintf(stderr, "gop-flip-ring: over2/3/5 = %" PRIu64 "/%" PRIu64 "/%" PRIu64 ", wanted 1/1/1\n", s.over2, s.over3, s.over5); bad++; }
    if (s.p50_us > 9000) { fprintf(stderr, "gop-flip-ring: median %" PRIu64 " us on a 120 Hz stream\n", s.p50_us); bad++; }
    Summary one;
    if (analyze(e, 1, 120, &one) != 0 || one.n != 0) { fputs("gop-flip-ring: a single record did not analyze as empty\n", stderr); bad++; }
    Entry back[2];
    memset(back, 0, sizeof back);
    back[0].us = 100; back[1].us = 50;
    if (analyze(back, 2, 120, &one) != -2) { fputs("gop-flip-ring: a backwards clock read as a gap\n", stderr); bad++; }
    printf("gop-flip-ring: gap math %s\n", bad ? "FAILED" : "passed");
    return bad ? 1 : 0;
}

int main(int argc, char *argv[])
{
    int dump = 0, test = 0;
    long max = 0;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--selftest")) test = 1;
        else if (!strcmp(argv[i], "--dump")) dump = 1;
        else { max = atol(argv[i]); if (max <= 0) { fprintf(stderr, "usage: gop-flip-ring [max-records] [--dump] [--selftest]\n"); return 2; } }
    }
    if (test) return selftest();
    if (geteuid() != 0) { fputs("gop-flip-ring: root required\n", stderr); return 1; }
    size_t want = 0;
    if (sysctlbyname(OID_NAME, NULL, &want, NULL, 0) != 0) {
        fprintf(stderr, "gop-flip-ring: %s: %s\n", OID_NAME, strerror(errno));
        fprintf(stderr, "gop-flip-ring: the ring is registered only with piano-dpu-flip-ring=1 (with piano-dpu-flip=4)\n");
        return 1;
    }
    unsigned char *raw = malloc(want);
    if (!raw) return 1;
    size_t ask = want;
    if (max > 0) {
        size_t lim = sizeof(Header) + sizeof(Entry) * (size_t)max;
        if (lim < ask) ask = lim;
    }
    size_t got = ask;
    if (sysctlbyname(OID_NAME, raw, &got, NULL, 0) != 0) {
        fprintf(stderr, "gop-flip-ring: read %zu of %zu: %s\n", ask, want, strerror(errno));
        free(raw);
        return 1;
    }
    if (got < sizeof(Header)) { fprintf(stderr, "gop-flip-ring: short read (%zu bytes)\n", got); free(raw); return 1; }
    Header h;
    memcpy(&h, raw, sizeof h);
    if (h.magic != MAGIC || h.version != VERSION) {
        fprintf(stderr, "gop-flip-ring: magic %08x version %u, wanted %08x/%u\n", h.magic, h.version, MAGIC, VERSION);
        free(raw);
        return 1;
    }
    if (h.entry_bytes != sizeof(Entry) || h.header_bytes != sizeof(Header)) {
        fprintf(stderr, "gop-flip-ring: the kernel's record is %u/%u bytes, this reader is %zu/%zu\n",
                h.header_bytes, h.entry_bytes, sizeof(Header), sizeof(Entry));
        free(raw);
        return 1;
    }
    uint64_t n = h.count;
    if (n > (got - sizeof(Header)) / sizeof(Entry)) n = (got - sizeof(Header)) / sizeof(Entry);
    const Entry *e = (const Entry *)(raw + sizeof(Header));
    printf("ring: records=%" PRIu64 " capacity=%u first=%" PRIu64 " total=%" PRIu64 " hz=%u lines=%u span=%" PRIu64 " ms\n",
           n, h.capacity, h.first, h.total, h.hz, h.lines, n ? (e[n - 1].us - e[0].us) / 1000 : 0);
    if (dump) {
        printf("idx\tus\tframe_before\tframe_after\tline_before\tline_after\tlatch_us\twork_us\tirqs\n");
        for (uint64_t i = 0; i < n; i++)
            printf("%" PRIu64 "\t%" PRIu64 "\t%u\t%u\t%u\t%u\t%u\t%u\t%u\n", h.first + i, e[i].us, e[i].frame_before,
                   e[i].frame_after, e[i].line_before, e[i].line_after, e[i].latch_us, e[i].work_us, e[i].irqs);
    }
    Summary s;
    int r = analyze(e, n, h.hz, &s);
    if (r == -2) { fputs("ring: the clock ran backwards, the ring is not trustworthy\n", stderr); free(raw); return 1; }
    if (r) { free(raw); return 1; }
    uint64_t period = h.hz ? (1000000ull / h.hz) : 8333ull;
    printf("gaps: n=%" PRIu64 " mean=%" PRIu64 " us p50=%" PRIu64 " p99=%" PRIu64 " max=%" PRIu64 " us (period %" PRIu64
           " us, %.2f periods) over2=%" PRIu64 " over3=%" PRIu64 " over5=%" PRIu64 " worst at +%" PRIu64 "\n",
           s.n, s.mean_us, s.p50_us, s.p99_us, s.max_us, period, (double)s.max_us / (double)period,
           s.over2, s.over3, s.over5, s.worst_at);
    free(raw);
    return 0;
}
