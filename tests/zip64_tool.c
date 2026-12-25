/* asmzip large ZIP64 test tool
 *
 * Subcommands:
 *   gen <file> <size>                  write deterministic pseudo-random bytes, print FNV-1a 64
 *   asmwrite <zip> <size> <patch|desc> write an asmzip ZIP64 ALWAYS archive, print FNV-1a 64
 *   asmread <zip> [--sample]           read archive, extract entries, print details
 *   mkmany <dir> <count>               create f000000.txt ... with content "file N\n"
 */
#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <errno.h>
#include <sys/stat.h>
#include <fcntl.h>
#ifdef _WIN32
#include <io.h>
#include <direct.h>
#define MAKE_DIR(p) _mkdir(p)
#define PATH_SEP "\\"
typedef __int64 foff_t;
#define FSEEK _fseeki64
#define FTELL _ftelli64
#else
#include <unistd.h>
#define MAKE_DIR(p) mkdir((p), 0755)
#define PATH_SEP "/"
typedef off_t foff_t;
#define FSEEK fseeko
#define FTELL ftello
#endif
#include "asmzip.h"

#define CHUNK (1u << 20)

static uint64_t g_state;
static uint64_t g_pos;
static void gen_init(void) { g_state = 0x123456789ABCDEF0ull; g_pos = 0; }
static uint64_t gen_next(void) {
    uint64_t x = g_state;
    x ^= x >> 12;
    x ^= x << 25;
    x ^= x >> 27;
    g_state = x;
    return x * 2685821657736338717ull;
}
/* Stream: pseudo-random bytes, with the last 8 bytes of each 128-byte block
 * set to zero. This keeps the data poorly compressible but lets DEFLATE shrink
 * it by a few percent, so a >4 GiB archive can use method 8 (DEFLATE). */
static size_t gen_fill(uint8_t *buf, size_t n) {
    size_t i = 0;
    while (i + 8 <= n) {
        uint64_t v = gen_next();
        memcpy(buf + i, &v, 8);
        i += 8;
    }
    if (i < n) {
        uint64_t v = gen_next();
        memcpy(buf + i, &v, n - i);
    }
    for (size_t k = 0; k < n; k++) {
        if (((g_pos + k) & 127) >= 120) buf[k] = 0;
    }
    g_pos += n;
    return n;
}
static uint64_t fnv_update(uint64_t h, const uint8_t *p, size_t n) {
    for (size_t i = 0; i < n; i++) {
        h ^= p[i];
        h *= 1099511628211ull;
    }
    return h;
}

typedef struct fio {
    FILE *f;
} fio;

static FILE *fopen_bin(const char *path, const char *mode) {
    char m[8];
    snprintf(m, sizeof m, "%sb", mode);
    FILE *f = fopen(path, m);
#ifdef _WIN32
    if (f) _setmode(_fileno(f), _O_BINARY);
#endif
    return f;
}

static int64_t w_write_cb(void *ctx, const void *buf, size_t n) {
    fio *w = (fio *)ctx;
    return fwrite(buf, 1, n, w->f) == n ? (int64_t)n : -1;
}
static int w_seek_cb(void *ctx, uint64_t off) {
    fio *w = (fio *)ctx;
    return FSEEK(w->f, (foff_t)off, SEEK_SET) == 0 ? 0 : -1;
}
static int64_t r_read_at_cb(void *ctx, uint64_t off, void *buf, size_t n) {
    fio *r = (fio *)ctx;
    if (FSEEK(r->f, (foff_t)off, SEEK_SET) != 0) return -1;
    return (int64_t)fread(buf, 1, n, r->f);
}
static uint64_t r_size_cb(void *ctx) {
    fio *r = (fio *)ctx;
    foff_t cur = FTELL(r->f);
    if (cur < 0) return 0;
    if (FSEEK(r->f, 0, SEEK_END) != 0) {
        FSEEK(r->f, cur, SEEK_SET);
        return 0;
    }
    foff_t end = FTELL(r->f);
    FSEEK(r->f, cur, SEEK_SET);
    return end < 0 ? 0 : (uint64_t)end;
}

static int cmd_gen(const char *path, uint64_t size) {
    FILE *f = fopen_bin(path, "w");
    if (!f) { perror("open"); return 1; }
    uint8_t *buf = malloc(CHUNK);
    if (!buf) { fclose(f); return 1; }
    gen_init();
    uint64_t left = size, h = 14695981039346656037ull;
    while (left > 0) {
        size_t n = left > CHUNK ? CHUNK : (size_t)left;
        gen_fill(buf, n);
        h = fnv_update(h, buf, n);
        if (fwrite(buf, 1, n, f) != n) {
            perror("write");
            free(buf);
            fclose(f);
            return 1;
        }
        left -= n;
    }
    free(buf);
    if (fclose(f) != 0) { perror("close"); return 1; }
    printf("fnv=%016llx\n", (unsigned long long)h);
    return 0;
}

static void *W;
static void *R;

static int cmd_asmwrite(const char *path, uint64_t size, int patch) {
    fio fo;
    fo.f = fopen_bin(path, "w");
    if (!fo.f) { perror("open"); return 1; }
    asmzip_io io;
    memset(&io, 0, sizeof io);
    io.ctx = &fo;
    io.write = w_write_cb;
    io.seek_write = patch ? w_seek_cb : NULL;
    asmzip_writer_opts wo;
    memset(&wo, 0, sizeof wo);
    wo.struct_size = sizeof wo;
    wo.default_method = ASMZIP_METHOD_DEFLATE;
    wo.level = 9;
    wo.zip64 = ASMZIP_ZIP64_ALWAYS;
    int r = asmzip_writer_init(W, &io, &wo);
    if (r) { fprintf(stderr, "writer_init=%d\n", r); fclose(fo.f); return 1; }

    asmzip_entry_opts eo;
    memset(&eo, 0, sizeof eo);
    eo.struct_size = sizeof eo;
    eo.method = ASMZIP_METHOD_STORE;
    eo.flags = ASMZIP_ENTRY_STORE;
    eo.dos_time = 0x6000;
    eo.dos_date = 0x5678;
    r = asmzip_entry_begin(W, "big.bin", 7, &eo);
    if (r) { fprintf(stderr, "begin big=%d\n", r); fclose(fo.f); return 1; }
    uint8_t *buf = malloc(CHUNK);
    if (!buf) { fclose(fo.f); return 1; }
    gen_init();
    uint64_t left = size, h = 14695981039346656037ull;
    while (left > 0) {
        size_t n = left > CHUNK ? CHUNK : (size_t)left;
        gen_fill(buf, n);
        h = fnv_update(h, buf, n);
        r = asmzip_entry_write(W, buf, n);
        if (r) {
            fprintf(stderr, "write big=%d at %llu\n", r,
                    (unsigned long long)(size - left));
            free(buf);
            fclose(fo.f);
            return 1;
        }
        left -= n;
    }
    free(buf);
    r = asmzip_entry_end(W);
    if (r) { fprintf(stderr, "end big=%d\n", r); fclose(fo.f); return 1; }
    const char *msg = "small entry after the big one\n";
    r = asmzip_entry_begin(W, "small.txt", 9, NULL);
    if (r) { fprintf(stderr, "begin small=%d\n", r); fclose(fo.f); return 1; }
    r = asmzip_entry_write(W, msg, strlen(msg));
    if (r) { fprintf(stderr, "write small=%d\n", r); fclose(fo.f); return 1; }
    r = asmzip_entry_end(W);
    if (r) { fprintf(stderr, "end small=%d\n", r); fclose(fo.f); return 1; }
    r = asmzip_writer_done(W);
    if (r) { fprintf(stderr, "done=%d\n", r); fclose(fo.f); return 1; }
    if (fclose(fo.f) != 0) { perror("close"); return 1; }
    printf("fnv=%016llx\n", (unsigned long long)h);
    return 0;
}

static int verify_many_name(const char *name, uint32_t len, const uint8_t *data, size_t dlen) {
    if (len != 11 || name[0] != 'f' || memcmp(name + 7, ".txt", 4) != 0) return 0;
    int v = 0;
    for (int i = 1; i < 7; i++) {
        if (name[i] < '0' || name[i] > '9') return 0;
        v = v * 10 + (name[i] - '0');
    }
    char want[32];
    int wl = snprintf(want, sizeof want, "file %d\n", v);
    return wl >= 0 && dlen == (size_t)wl && memcmp(data, want, dlen) == 0;
}

static int is_small_name(const asmzip_entry_info *info, const char *name) {
    size_t n = strlen(name);
    return info->name_len == n && memcmp(info->name, name, n) == 0;
}

static int cmd_asmread(const char *path, int sample) {
    fio fo;
    fo.f = fopen_bin(path, "r");
    if (!fo.f) { perror("open"); return 1; }
    asmzip_io io;
    memset(&io, 0, sizeof io);
    io.ctx = &fo;
    io.read_at = r_read_at_cb;
    io.size = r_size_cb;
    asmzip_limits lim;
    memset(&lim, 0, sizeof lim);
    lim.max_entry_size = 64ull * 1024 * 1024 * 1024;
    lim.max_total_size = 256ull * 1024 * 1024 * 1024;
    int r = asmzip_reader_init(R, &io, &lim);
    if (r) { fprintf(stderr, "init=%d\n", r); fclose(fo.f); return 1; }
    uint64_t count = asmzip_reader_count(R);
    printf("count=%llu\n", (unsigned long long)count);
    uint8_t *inbuf = malloc(CHUNK);
    if (!inbuf) { fclose(fo.f); return 1; }
    int bad = 0;
    for (uint64_t i = 0; i < count; i++) {
        int do_read = 1;
        if (sample) do_read = (i == 0 || i == count / 2 || i == count - 1);
        asmzip_entry_info info;
        r = asmzip_reader_entry(R, i, &info);
        if (r) {
            printf("entry %llu info err=%d\n", (unsigned long long)i, r);
            bad = 1;
            break;
        }
        if (!do_read) continue;
        r = asmzip_entry_open(R, i);
        if (r) {
            printf("entry %llu open err=%d\n", (unsigned long long)i, r);
            bad = 1;
            break;
        }
        uint64_t h = 14695981039346656037ull, total = 0;
        int st = 0;
        uint8_t smallbuf[64];
        uint8_t *buf = info.uncomp_size <= sizeof smallbuf ? smallbuf : inbuf;
        size_t bufsize = info.uncomp_size <= sizeof smallbuf ? sizeof smallbuf : CHUNK;
        for (;;) {
            size_t got = 0;
            st = asmzip_entry_read(R, buf, bufsize, &got);
            if (got) { h = fnv_update(h, buf, got); total += got; }
            if (st == ASMZIP_DONE || st < 0) break;
        }
        int cr = asmzip_entry_close(R);
        printf("entry idx=%llu name=%.*s method=%u flags=0x%x comp=%llu uncomp=%llu data_offset=%llu zip64=%u dir=%u fnv=%016llx read=%d close=%d\n",
               (unsigned long long)i, info.name_len, info.name, info.method, info.flags,
               (unsigned long long)info.comp_size, (unsigned long long)info.uncomp_size,
               (unsigned long long)info.data_offset, info.is_zip64, info.is_dir,
               (unsigned long long)h, st, cr);
        if (st != ASMZIP_DONE || cr != 0 || total != info.uncomp_size) {
            printf("verify idx=%llu status=fail\n", (unsigned long long)i);
            bad = 1;
        } else if (info.uncomp_size <= sizeof smallbuf &&
                   verify_many_name(info.name, info.name_len, smallbuf, (size_t)total)) {
            printf("verify idx=%llu pattern=ok\n", (unsigned long long)i);
        }
        if (!sample && info.uncomp_size <= sizeof smallbuf && is_small_name(&info, "small.txt")) {
            const char *want = "small entry after the big one\n";
            if (info.uncomp_size != strlen(want) ||
                memcmp(smallbuf, want, strlen(want)) != 0) {
                printf("verify idx=%llu small=fail\n", (unsigned long long)i);
                bad = 1;
            } else {
                printf("verify idx=%llu small=ok\n", (unsigned long long)i);
            }
        }
    }
    free(inbuf);
    fclose(fo.f);
    printf("summary=%s\n", bad ? "fail" : "ok");
    return bad;
}

static int cmd_size(const char *path) {
    FILE *f = fopen_bin(path, "r");
    if (!f) { perror("open"); return 1; }
    if (FSEEK(f, 0, SEEK_END) != 0) { perror("seek"); fclose(f); return 1; }
    foff_t end = FTELL(f);
    if (fclose(f) != 0 || end < 0) { perror("size"); return 1; }
    printf("size=%llu\n", (unsigned long long)end);
    return 0;
}

static int cmd_mb(const char *mb) {
    uint64_t v = strtoull(mb, NULL, 10);
    printf("size=%llu\n", (unsigned long long)(v * 1024ull * 1024ull));
    return 0;
}

static int cmd_checkmin(const char *path, const char *min_text) {
    FILE *f = fopen_bin(path, "r");
    if (!f) { perror("open"); return 1; }
    if (FSEEK(f, 0, SEEK_END) != 0) { perror("seek"); fclose(f); return 1; }
    foff_t end = FTELL(f);
    if (fclose(f) != 0 || end < 0) { perror("size"); return 1; }
    uint64_t min = strtoull(min_text, NULL, 10);
    printf("size=%llu\n", (unsigned long long)end);
    return (uint64_t)end < min ? 1 : 0;
}

static int cmd_mkmany(const char *dir, int count) {
    if (MAKE_DIR(dir) != 0 && errno != EEXIST) { perror("mkdir"); return 1; }
    char path[1024], content[64];
    for (int i = 0; i < count; i++) {
        int pl = snprintf(path, sizeof path, "%s" PATH_SEP "f%06d.txt", dir, i);
        if (pl < 0 || (size_t)pl >= sizeof path) { fprintf(stderr, "path too long\n"); return 1; }
        int n = snprintf(content, sizeof content, "file %d\n", i);
        FILE *f = fopen_bin(path, "w");
        if (!f) { perror("open"); return 1; }
        if (fwrite(content, 1, (size_t)n, f) != (size_t)n) {
            perror("write");
            fclose(f);
            return 1;
        }
        if (fclose(f) != 0) { perror("close"); return 1; }
    }
    printf("created=%d\n", count);
    return 0;
}

int main(int argc, char **argv) {
    W = malloc(asmzip_writer_size());
    R = malloc(asmzip_reader_size());
    if (!W || !R) { fprintf(stderr, "out of memory\n"); return 1; }
    if (argc >= 3 && strcmp(argv[1], "size") == 0)
        return cmd_size(argv[2]);
    if (argc >= 3 && strcmp(argv[1], "mb") == 0)
        return cmd_mb(argv[2]);
    if (argc >= 4 && strcmp(argv[1], "checkmin") == 0)
        return cmd_checkmin(argv[2], argv[3]);
    if (argc >= 4 && strcmp(argv[1], "gen") == 0)
        return cmd_gen(argv[2], strtoull(argv[3], NULL, 10));
    if (argc >= 5 && strcmp(argv[1], "asmwrite") == 0) {
        int patch = strcmp(argv[4], "patch") == 0;
        if (!patch && strcmp(argv[4], "desc") != 0) {
            fprintf(stderr, "mode must be patch or desc\n");
            return 2;
        }
        return cmd_asmwrite(argv[2], strtoull(argv[3], NULL, 10), patch);
    }
    if (argc >= 3 && strcmp(argv[1], "asmread") == 0)
        return cmd_asmread(argv[2], argc >= 4 && strcmp(argv[3], "--sample") == 0);
    if (argc >= 4 && strcmp(argv[1], "mkmany") == 0)
        return cmd_mkmany(argv[2], atoi(argv[3]));
    fprintf(stderr, "usage: zip64_tool gen|asmwrite|asmread|mkmany ...\n");
    return 2;
}
