/* asmzip reader fuzz harness: mutation + random input, no crash, bounded work */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include "asmzip.h"

static uint64_t rng_state = 0x9E3779B97F4A7C15ull;
static uint32_t rnd(void) {
    rng_state ^= rng_state << 13;
    rng_state ^= rng_state >> 7;
    rng_state ^= rng_state << 17;
    return (uint32_t)(rng_state >> 16);
}

typedef struct memio { uint8_t *buf; size_t len; } memio;
static int64_t m_read(void *ctx, uint64_t off, void *b, size_t n) {
    memio *m = (memio *)ctx;
    if (off >= m->len) return 0;
    if (off + n > m->len) n = m->len - (size_t)off;
    if (n > 65536) n = 65536;
    memcpy(b, m->buf + off, n);
    return (int64_t)n;
}
static uint64_t m_size(void *ctx) { return ((memio *)ctx)->len; }

static void *R;
static uint8_t outbuf[65536];

static void exercise(const uint8_t *data, size_t len) {
    memio m; m.buf = (uint8_t *)data; m.len = len;
    asmzip_io io; memset(&io, 0, sizeof io);
    io.ctx = &m; io.read_at = m_read; io.size = m_size;
    asmzip_limits lim;
    memset(&lim, 0, sizeof lim);
    if (rnd() & 1) {
        lim.max_entries = 64;
        lim.max_name_len = 256;
        lim.max_entry_size = 262144;
        lim.max_total_size = 524288;
        lim.max_ratio = 200;
        lim.max_extra_len = 4096;
    }
    if (asmzip_reader_init(R, &io, (rnd() & 1) ? &lim : NULL) != 0) return;
    uint64_t count = asmzip_reader_count(R);
    if (count > 64) count = 64;
    for (uint64_t i = 0; i < count; i++) {
        asmzip_entry_info info;
        if (asmzip_reader_entry(R, i, &info) != 0) continue;
        if (asmzip_entry_open(R, i) != 0) continue;
        size_t total = 0;
        for (;;) {
            size_t got = 0;
            int st = asmzip_entry_read(R, outbuf, (rnd() % sizeof outbuf) + 1, &got);
            total += got;
            if (st == ASMZIP_DONE || st < 0) break;
            if (total > 300000) { asmzip_entry_close(R); break; }
        }
        asmzip_entry_close(R);
    }
}

int main(int argc, char **argv) {
    int iters = argc > 1 ? atoi(argv[1]) : 20000;
    R = malloc(asmzip_reader_size());
    if (!R) { fprintf(stderr, "out of memory\n"); return 1; }
    /* seed with a valid archive */
    static uint8_t seed[256];
    const char *seed_file = "asmzip_rt_patch.zip";
    FILE *f = fopen(seed_file, "rb");
    size_t seed_len = 0;
    if (f) { seed_len = fread(seed, 1, sizeof seed, f); fclose(f); }
    static uint8_t a[4096], b[4096];
    for (int it = 0; it < iters; it++) {
        size_t n;
        int mode = rnd() % 3;
        if (mode == 0 || seed_len == 0) {
            n = rnd() % sizeof a;
            for (size_t k = 0; k < n; k++) a[k] = (uint8_t)rnd();
        } else if (mode == 1) {
            n = seed_len;
            memcpy(a, seed, n);
            int edits = 1 + (rnd() % 8);
            for (int e = 0; e < edits && n; e++) a[rnd() % n] = (uint8_t)rnd();
        } else {
            n = rnd() % sizeof a;
            for (size_t k = 0; k < n; k++) a[k] = (uint8_t)rnd();
            /* inject zip signatures to reach deeper paths */
            if (n >= 4) {
                static const uint8_t sigs[4][4] = {{0x50,0x4b,0x03,0x04},{0x50,0x4b,0x01,0x02},{0x50,0x4b,0x05,0x06},{0x50,0x4b,0x06,0x06}};
                uint32_t s = rnd() & 3;
                size_t p = n > 4 ? (rnd() % (n - 4)) : 0;
                memcpy(a + p, sigs[s], 4);
            }
        }
        memcpy(b, a, n);
        exercise(b, n);
    }
    printf("fuzz_reader: %d iterations, no crash\n", iters);
    return 0;
}
