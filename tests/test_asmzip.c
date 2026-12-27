/* asmzip test suite */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <sys/stat.h>
#ifdef _WIN32
#include <io.h>
#include <direct.h>
#define unlink _unlink
#define access _access
#ifndef F_OK
#define F_OK 0
#endif
#else
#include <unistd.h>
#endif
#include "asmzip.h"

static int failures = 0;
#define CHECK(cond, msg) do { if (!(cond)) { printf("FAIL %s:%d: %s\n", __FILE__, __LINE__, msg); failures++; } } while (0)
#define CHECK_EQ(a, b, msg) do { long long _a = (long long)(a), _b = (long long)(b); if (_a != _b) { printf("FAIL %s:%d: %s (got %lld, want %lld)\n", __FILE__, __LINE__, msg, _a, _b); failures++; } } while (0)

typedef struct memio {
    uint8_t *buf;
    size_t cap;
    size_t len;
    size_t pos;
} memio;

static int64_t m_write(void *ctx, const void *buf, size_t n) {
    memio *m = (memio *)ctx;
    if (m->pos + n > m->cap) return -1;
    if (m->pos > m->len) memset(m->buf + m->len, 0, m->pos - m->len);
    memcpy(m->buf + m->pos, buf, n);
    m->pos += n;
    if (m->pos > m->len) m->len = m->pos;
    return (int64_t)n;
}
static int m_seek(void *ctx, uint64_t off) {
    memio *m = (memio *)ctx;
    if (off > m->cap) return -1;
    m->pos = (size_t)off;
    return 0;
}
static unsigned long m_read_total;
static int64_t m_read_at(void *ctx, uint64_t off, void *buf, size_t n) {
    memio *m = (memio *)ctx;
    m_read_total++;
    if (off >= m->len) return 0;
    if (off + n > m->len) n = m->len - (size_t)off;
    memcpy(buf, m->buf + off, n);
    return (int64_t)n;
}
static uint64_t m_size(void *ctx) { memio *m = (memio *)ctx; return m->len; }

static void *W;
static void *R;
static uint8_t outbuf[1 << 20];
static memio out_mem;

static void io_init(asmzip_io *io, memio *m, int patch) {
    memset(io, 0, sizeof *io);
    io->ctx = m;
    io->write = m_write;
    io->seek_write = patch ? m_seek : NULL;
    io->read_at = m_read_at;
    io->size = m_size;
}

static int writer_setup(int patch, int zip64, uint8_t method) {
    memset(&out_mem, 0, sizeof out_mem);
    out_mem.buf = outbuf; out_mem.cap = sizeof outbuf;
    static asmzip_io wio;             /* writer keeps the io pointer */
    asmzip_io *io = &wio;
    io_init(io, &out_mem, patch);
    asmzip_writer_opts o;
    memset(&o, 0, sizeof o);
    o.struct_size = sizeof o;
    o.default_method = method;
    o.level = 9;
    o.zip64 = (uint8_t)zip64;
    return asmzip_writer_init(W, io, &o);
}

static int add_entry(const char *name, const void *data, size_t len, int method, uint32_t attr) {
    asmzip_entry_opts eo;
    memset(&eo, 0, sizeof eo);
    eo.struct_size = sizeof eo;
    eo.method = method ? ASMZIP_METHOD_DEFLATE : 0;
    if (method == 0) eo.flags = ASMZIP_ENTRY_STORE;
    eo.external_attr = attr;
    eo.dos_time = 0x6000;
    eo.dos_date = 0x5678;
    int r = asmzip_entry_begin(W, name, strlen(name), &eo);
    if (r) return r;
    if (data && len) {
        size_t off = 0;
        while (off < len) {
            size_t chunk = len - off;
            if (chunk > 97) chunk = 97;      /* exercise small writes */
            r = asmzip_entry_write(W, (const uint8_t *)data + off, chunk);
            if (r) return r;
            off += chunk;
        }
    }
    return asmzip_entry_end(W);
}

static int reader_setup(asmzip_io *io, memio *m, const asmzip_limits *lim) {
    io_init(io, m, 0);
    return asmzip_reader_init(R, io, lim);
}

static int read_all(void *r, uint8_t *buf, size_t cap, size_t *out_len) {
    size_t total = 0, got = 0;
    int st;
    do {
        st = asmzip_entry_read(r, buf + total, cap - total, &got);
        total += got;
        if (st < 0) { *out_len = total; return st; }
    } while (st != ASMZIP_DONE && total < cap);
    *out_len = total;
    return st;
}

static size_t find_eocd(const uint8_t *b, size_t n) {
    for (size_t i = n; i-- > 0;) {
        if (i + 22 <= n && b[i] == 0x50 && b[i+1] == 0x4b && b[i+2] == 5 && b[i+3] == 6) return i;
    }
    return (size_t)-1;
}
static uint32_t rd32(const uint8_t *p) { uint32_t v; memcpy(&v, p, 4); return v; }
static uint16_t rd16(const uint8_t *p) { uint16_t v; memcpy(&v, p, 2); return v; }
static void wr32(uint8_t *p, uint32_t v) { memcpy(p, &v, 4); }
static void wr16(uint8_t *p, uint16_t v) { memcpy(p, &v, 2); }

typedef struct cd_loc { size_t pos; uint32_t name_len, extra_len, comment_len; } cd_loc;

static int cd_record(const uint8_t *b, size_t len, int index, cd_loc *loc) {
    size_t e = find_eocd(b, len);
    if (e == (size_t)-1) return -1;
    size_t pos = rd32(b + e + 16);
    for (int i = 0;; i++) {
        if (pos + 46 > len) return -1;
        if (i == index) {
            loc->pos = pos;
            loc->name_len = rd16(b + pos + 28);
            loc->extra_len = rd16(b + pos + 30);
            loc->comment_len = rd16(b + pos + 32);
            return 0;
        }
        pos += 46 + rd16(b + pos + 28) + rd16(b + pos + 30) + rd16(b + pos + 32);
    }
}

static const char *TXT1 = "hello hello hello hello hello\n";
static char TXT2[20000];
static const char *UTF8NAME = "dir/caf\xc3\xa9.txt";
static const char *UTF8DATA = "caf\xc3\xa9 contents \xe2\x9c\x93";

static int build_basic(int patch, int zip64) {
    int r = writer_setup(patch, zip64, ASMZIP_METHOD_DEFLATE);
    if (r) return r;
    if ((r = add_entry("hello.txt", TXT1, strlen(TXT1), 1, 0))) return r;
    if ((r = add_entry("raw.bin", "\x00\x01\x02\x03 raw stored data", 20, 0, 0x81ED0000))) return r;
    if ((r = add_entry("dir/", NULL, 0, 0, 0))) return r;
    if ((r = add_entry(UTF8NAME, UTF8DATA, strlen(UTF8DATA), 1, 0))) return r;
    if ((r = add_entry("big.txt", TXT2, sizeof TXT2, 1, 0))) return r;
    return asmzip_writer_done(W);
}

static void test_roundtrip(int patch, int zip64, const char *label) {
    for (size_t i = 0; i < sizeof TXT2; i++) TXT2[i] = "abcdefghijklmnop"[i % 16];
    int r = build_basic(patch, zip64);
    CHECK_EQ(r, 0, label);
    asmzip_io io;
    r = reader_setup(&io, &out_mem, NULL);
    CHECK_EQ(r, 0, label);
    CHECK_EQ(asmzip_reader_count(R), 5, label);
    const char *names[5] = {"hello.txt", "raw.bin", "dir/", UTF8NAME, "big.txt"};
    for (uint64_t i = 0; i < 5; i++) {
        asmzip_entry_info info;
        r = asmzip_reader_entry(R, i, &info);
        CHECK_EQ(r, 0, label);
        CHECK_EQ(info.name_len, strlen(names[i]), label);
        CHECK(memcmp(info.name, names[i], info.name_len) == 0, label);
        CHECK_EQ(info.flags & 0x0800, 0x0800, "utf8 flag");
        CHECK_EQ(info.is_zip64, zip64 == ASMZIP_ZIP64_ALWAYS, label);
    }
    static uint8_t extracted[65536];
    size_t n = 0;
    r = asmzip_entry_open(R, 0); CHECK_EQ(r, 0, "open hello");
    r = read_all(R, extracted, sizeof extracted, &n);
    CHECK_EQ(r, ASMZIP_DONE, "read hello done");
    CHECK_EQ(n, strlen(TXT1), "hello size");
    CHECK(memcmp(extracted, TXT1, n) == 0, "hello data");
    CHECK_EQ(asmzip_entry_read(R, extracted, 10, &n), ASMZIP_DONE, "sticky done");
    CHECK_EQ(n, 0, "sticky done produced");
    CHECK_EQ(asmzip_entry_close(R), 0, "close");

    r = asmzip_entry_open(R, 4); CHECK_EQ(r, 0, "open big");
    r = read_all(R, extracted, sizeof extracted, &n);
    CHECK_EQ(r, ASMZIP_DONE, "read big done");
    CHECK_EQ(n, sizeof TXT2, "big size");
    CHECK(memcmp(extracted, TXT2, n) == 0, "big data");
    CHECK_EQ(asmzip_entry_close(R), 0, "close big");

    r = asmzip_entry_open(R, 3); CHECK_EQ(r, 0, "open utf8");
    r = read_all(R, extracted, sizeof extracted, &n);
    CHECK_EQ(r, ASMZIP_DONE, "read utf8 done");
    CHECK_EQ(n, strlen(UTF8DATA), "utf8 size");
    CHECK(memcmp(extracted, UTF8DATA, n) == 0, "utf8 data");
    CHECK_EQ(asmzip_entry_close(R), 0, "close utf8");

    /* 1-byte output chunks on stored entry */
    r = asmzip_entry_open(R, 1); CHECK_EQ(r, 0, "open raw");
    n = 0;
    for (;;) {
        size_t got = 0;
        uint8_t c;
        size_t before = n;
        r = asmzip_entry_read(R, &c, 1, &got);
        if (got) { extracted[n++] = c; }
        if (r == ASMZIP_DONE) break;
        CHECK_EQ(r, 0, "raw read");
        if (got == 0 && n == before) { CHECK(0, "raw no progress"); break; }
    }
    CHECK_EQ(n, 20, "raw size");
    CHECK(memcmp(extracted, "\x00\x01\x02\x03 raw stored data", 20) == 0, "raw data");
    CHECK_EQ(asmzip_entry_close(R), 0, "close raw");
    {
        char path[128];
        snprintf(path, sizeof path, "asmzip_rt_%s%s.zip", patch ? "patch" : "desc", zip64 == ASMZIP_ZIP64_ALWAYS ? "_zip64" : "");
        FILE *z = fopen(path, "wb");
        if (z) { fwrite(out_mem.buf, 1, out_mem.len, z); fclose(z); }
    }
    printf("ok roundtrip %s (%zu bytes)\n", label, out_mem.len);
}

static void test_writer_errors(void) {
    int r = writer_setup(1, 0, ASMZIP_METHOD_DEFLATE);
    CHECK_EQ(r, 0, "init");
    CHECK_EQ(asmzip_entry_begin(W, "../evil", 7, NULL), ASMZIP_ERR_PATH, "parent path");
    CHECK_EQ(asmzip_entry_begin(W, "/abs", 4, NULL), ASMZIP_ERR_PATH, "absolute");
    CHECK_EQ(asmzip_entry_begin(W, "a\\b", 3, NULL), ASMZIP_ERR_PATH, "backslash");
    CHECK_EQ(asmzip_entry_begin(W, "C:foo", 5, NULL), ASMZIP_ERR_PATH, "drive");
    CHECK_EQ(asmzip_entry_begin(W, "a//b", 4, NULL), ASMZIP_ERR_PATH, "empty part");
    CHECK_EQ(asmzip_entry_begin(W, "a/./b", 5, NULL), ASMZIP_ERR_PATH, "dot part");
    CHECK_EQ(asmzip_entry_begin(W, "bad\x01name", 8, NULL), ASMZIP_ERR_PATH, "control");
    CHECK_EQ(asmzip_entry_begin(W, "bad\xff", 4, NULL), ASMZIP_ERR_PATH, "bad utf8");
    asmzip_entry_opts eo;
    memset(&eo, 0, sizeof eo);
    eo.struct_size = sizeof eo;
    eo.external_attr = 0xA1FF0000;
    CHECK_EQ(asmzip_entry_begin(W, "link", 4, &eo), ASMZIP_ERR_SYMLINK, "writer symlink");
    r = add_entry("ok.txt", "x", 1, 1, 0);
    CHECK_EQ(r, 0, "add ok");
    CHECK_EQ(asmzip_entry_write(W, "x", 1), ASMZIP_ERR_STATE, "write outside entry");
    CHECK_EQ(asmzip_entry_end(W), ASMZIP_ERR_STATE, "end outside entry");
    CHECK_EQ(asmzip_writer_done(W), 0, "done");
    CHECK_EQ(asmzip_entry_begin(W, "late.txt", 8, NULL), ASMZIP_ERR_STATE, "begin after done");
    CHECK_EQ(asmzip_writer_done(W), ASMZIP_ERR_STATE, "done twice");
    /* a write failure leaves the writer failed */
    r = writer_setup(1, 0, ASMZIP_METHOD_STORE);
    CHECK_EQ(r, 0, "fail setup");
    CHECK_EQ(asmzip_entry_begin(W, "fail.bin", 8, NULL), 0, "fail begin");
    size_t saved_cap = out_mem.cap;
    out_mem.cap = out_mem.pos + 1;
    CHECK_EQ(asmzip_entry_write(W, "hello", 5), ASMZIP_ERR_IO, "write io fail");
    CHECK_EQ(asmzip_entry_end(W), ASMZIP_ERR_IO, "end after io fail");
    CHECK_EQ(asmzip_writer_done(W), ASMZIP_ERR_IO, "done after io fail");
    CHECK_EQ(asmzip_entry_begin(W, "next.txt", 8, NULL), ASMZIP_ERR_IO, "begin after io fail");
    CHECK_EQ(asmzip_entry_write(W, "x", 1), ASMZIP_ERR_IO, "write after io fail");
    out_mem.cap = saved_cap;
    r = writer_setup(1, 0, ASMZIP_METHOD_STORE);
    CHECK_EQ(r, 0, "init store default");
    CHECK_EQ(asmzip_entry_begin(W, "stored.txt", 10, NULL), 0, "begin store default");
    CHECK_EQ(asmzip_entry_write(W, "abc", 3), 0, "write store default");
    CHECK_EQ(asmzip_entry_end(W), 0, "end store default");
    CHECK_EQ(asmzip_writer_done(W), 0, "done store default");
    asmzip_io sio;
    CHECK_EQ(reader_setup(&sio, &out_mem, NULL), 0, "read store default");
    asmzip_entry_info sinfo;
    CHECK_EQ(asmzip_reader_entry(R, 0, &sinfo), 0, "store default info");
    CHECK_EQ(sinfo.method, ASMZIP_METHOD_STORE, "store default method");
    CHECK_EQ(sinfo.comp_size, 3, "store default size");
    printf("ok writer errors\n");
}

static void test_max_entries(void) {
    static uint8_t bigbuf[8 << 20];
    static asmzip_io wio;
    memio m;
    memset(&m, 0, sizeof m);
    m.buf = bigbuf;
    m.cap = sizeof bigbuf;
    io_init(&wio, &m, 1);
    asmzip_writer_opts o;
    memset(&o, 0, sizeof o);
    o.struct_size = sizeof o;
    o.default_method = ASMZIP_METHOD_STORE;
    CHECK_EQ(asmzip_writer_init(W, &wio, &o), 0, "max init");
    int r = 0;
    for (uint32_t i = 0; i < 65535; i++) {
        r = asmzip_entry_begin(W, "a", 1, NULL);
        if (r) break;
        r = asmzip_entry_end(W);
        if (r) break;
    }
    CHECK_EQ(r, 0, "max 65535 entries");
    CHECK_EQ(asmzip_entry_begin(W, "b", 1, NULL), ASMZIP_ERR_LIMIT, "max 65536 rejected");
    CHECK_EQ(asmzip_writer_done(W), 0, "max done");
    memio rm;
    memset(&rm, 0, sizeof rm);
    rm.buf = bigbuf;
    rm.len = m.len;
    rm.cap = m.len;
    asmzip_io rio;
    io_init(&rio, &rm, 0);
    CHECK_EQ(asmzip_reader_init(R, &rio, NULL), 0, "max reader init");
    CHECK_EQ(asmzip_reader_count(R), 65535, "max count");
    printf("ok max entries\n");
}

static void test_reader_mutations(void) {
    for (size_t i = 0; i < sizeof TXT2; i++) TXT2[i] = (char)('a' + (i % 26));
    static uint8_t zip[1 << 20];
    size_t zlen;

    /* unsafe path names */
    int r = writer_setup(1, 0, ASMZIP_METHOD_DEFLATE);
    CHECK_EQ(r, 0, "mut setup");
    CHECK_EQ(add_entry("safe.txt", "abcd", 4, 0, 0), 0, "mut entry");
    CHECK_EQ(add_entry("two.txt", "efgh", 4, 0, 0), 0, "mut entry2");
    CHECK_EQ(asmzip_writer_done(W), 0, "mut done");
    memcpy(zip, out_mem.buf, out_mem.len); zlen = out_mem.len;

    /* patch entry 0 name in local + central to "../evil" (same length 9) */
    {
        static uint8_t b[1 << 20]; memcpy(b, zip, zlen);
        cd_loc loc; CHECK_EQ(cd_record(b, zlen, 0, &loc), 0, "cd0");
        static const char *badnames[4] = {"../evilx", "/abs.txt", "C:evil.x", "a/\\b.txt"};
        for (int k = 0; k < 4; k++) {
            CHECK_EQ(strlen(badnames[k]), 8, "bad name len");
            memcpy(b + loc.pos + 46, badnames[k], 8);
            memcpy(b + 30, badnames[k], 8);
            memio m = {b, sizeof b, zlen, 0};
            asmzip_io io;
            r = reader_setup(&io, &m, NULL);
            CHECK_EQ(r, 0, "init unsafe path");
            asmzip_entry_info info;
            CHECK_EQ(asmzip_reader_entry(R, 0, &info), 0, "entry unsafe path lists");
            CHECK_EQ(asmzip_entry_open(R, 0), ASMZIP_ERR_PATH, "open unsafe path");
        }
    }
    /* symlink entry (central external attributes) */
    {
        static uint8_t b[1 << 20]; memcpy(b, zip, zlen);
        cd_loc loc; CHECK_EQ(cd_record(b, zlen, 0, &loc), 0, "cd0");
        wr32(b + loc.pos + 38, 0xA1FF0000);
        memio m = {b, sizeof b, zlen, 0};
        asmzip_io io;
        CHECK_EQ(reader_setup(&io, &m, NULL), 0, "init symlink");
        asmzip_entry_info info;
        CHECK_EQ(asmzip_reader_entry(R, 0, &info), 0, "symlink info");
        CHECK_EQ(info.is_symlink, 1, "is_symlink");
        CHECK_EQ(asmzip_entry_open(R, 0), ASMZIP_ERR_SYMLINK, "open symlink");
    }
    /* bad local header offset */
    {
        static uint8_t b[1 << 20]; memcpy(b, zip, zlen);
        cd_loc loc; CHECK_EQ(cd_record(b, zlen, 0, &loc), 0, "cd0");
        wr32(b + loc.pos + 42, 0xFFFFFFF0u);
        memio m = {b, sizeof b, zlen, 0};
        asmzip_io io;
        CHECK_EQ(reader_setup(&io, &m, NULL), ASMZIP_ERR_OFFSET, "bad offset init");
        wr32(b + loc.pos + 42, 0x00000005u);
        CHECK_EQ(reader_setup(&io, &m, NULL), 0, "offset into header");
        CHECK_EQ(asmzip_entry_open(R, 0), ASMZIP_ERR_FORMAT, "offset into header open");
    }
    /* overlap build failure is cached for later opens */
    {
        static uint8_t b[1 << 20]; memcpy(b, zip, zlen);
        b[0] ^= 0xFF;   /* corrupt entry 0 local header */
        memio m = {b, sizeof b, zlen, 0};
        asmzip_io io;
        CHECK_EQ(reader_setup(&io, &m, NULL), 0, "cache init");
        m_read_total = 0;
        CHECK_EQ(asmzip_entry_open(R, 1), ASMZIP_ERR_FORMAT, "cache first open");
        unsigned long first_reads = m_read_total;
        m_read_total = 0;
        CHECK_EQ(asmzip_entry_open(R, 1), ASMZIP_ERR_FORMAT, "cache second open");
        CHECK(first_reads > 0, "cache first open read");
        CHECK(m_read_total < first_reads, "overlap failure is cached");
    }
    /* overlapping entries: point entry 1 to entry 0 local header */
    {
        int r2 = writer_setup(1, 0, ASMZIP_METHOD_DEFLATE);
        CHECK_EQ(r2, 0, "ov setup");
        CHECK_EQ(add_entry("same.txt", "0123456789", 10, 0, 0), 0, "ov e0");
        CHECK_EQ(add_entry("same.txt", "abcdefghijklmnopqrst", 20, 0, 0), 0, "ov e1");
        CHECK_EQ(asmzip_writer_done(W), 0, "ov done");
        static uint8_t b[1 << 20]; memcpy(b, out_mem.buf, out_mem.len);
        cd_loc l0, l1; CHECK_EQ(cd_record(b, out_mem.len, 0, &l0), 0, "ov cd0");
        CHECK_EQ(cd_record(b, out_mem.len, 1, &l1), 0, "ov cd1");
        wr32(b + l1.pos + 42, rd32(b + l0.pos + 42));   /* same local header */
        memio m = {b, sizeof b, out_mem.len, 0};
        asmzip_io io;
        CHECK_EQ(reader_setup(&io, &m, NULL), 0, "ov init");
        CHECK_EQ(asmzip_entry_open(R, 0), ASMZIP_ERR_OVERLAP, "open overlap 0");
        CHECK_EQ(asmzip_entry_open(R, 1), ASMZIP_ERR_OVERLAP, "open overlap 1");
    }
    /* CRC mismatch on stored entry */
    {
        static uint8_t b[1 << 20]; memcpy(b, zip, zlen);
        b[30 + 9 + 0] ^= 0xFF;   /* first data byte of stored entry 0 (name "safe.txt") */
        memio m = {b, sizeof b, zlen, 0};
        asmzip_io io;
        CHECK_EQ(reader_setup(&io, &m, NULL), 0, "crc init");
        CHECK_EQ(asmzip_entry_open(R, 0), 0, "crc open");
        size_t got = 0; uint8_t out[16];
        int st = asmzip_entry_read(R, out, sizeof out, &got);
        CHECK_EQ(st, ASMZIP_ERR_CRC, "crc mismatch");
        CHECK_EQ(asmzip_entry_close(R), 0, "crc close");
    }
    /* bad deflate data */
    {
        int r2 = writer_setup(1, 0, ASMZIP_METHOD_DEFLATE);
        CHECK_EQ(r2, 0, "def setup");
        CHECK_EQ(add_entry("d.txt", TXT2, 4000, 1, 0), 0, "def entry");
        CHECK_EQ(asmzip_writer_done(W), 0, "def done");
        static uint8_t b[1 << 20]; memcpy(b, out_mem.buf, out_mem.len);
        b[30 + 5 + 3] ^= 0x55;
        memio m = {b, sizeof b, out_mem.len, 0};
        asmzip_io io;
        CHECK_EQ(reader_setup(&io, &m, NULL), 0, "def init");
        CHECK_EQ(asmzip_entry_open(R, 0), 0, "def open");
        uint8_t out[8192]; size_t n = 0;
        int st = read_all(R, out, sizeof out, &n);
        CHECK(st == ASMZIP_ERR_DEFLATE || st == ASMZIP_ERR_FORMAT || st == ASMZIP_ERR_CRC || st == ASMZIP_ERR_SIZE, "bad deflate rejected");
        (void)0;
        asmzip_entry_close(R);
    }
    /* truncated archive */
    {
        memio m = {zip, sizeof zip, 100, 0};
        asmzip_io io;
        int rr = reader_setup(&io, &m, NULL);
        CHECK(rr < 0, "truncated rejected");
    }
    /* encrypted flag, unsupported method, multi-disk */
    {
        static uint8_t b[1 << 20]; memcpy(b, zip, zlen);
        cd_loc loc; CHECK_EQ(cd_record(b, zlen, 0, &loc), 0, "cd0");
        wr16(b + loc.pos + 8, rd16(b + loc.pos + 8) | 1);
        memio m = {b, sizeof b, zlen, 0};
        asmzip_io io;
        CHECK_EQ(reader_setup(&io, &m, NULL), ASMZIP_ERR_UNSUPPORTED, "encrypted");
        wr16(b + loc.pos + 8, rd16(b + loc.pos + 8) & ~1);
        wr16(b + loc.pos + 10, 12);
        CHECK_EQ(reader_setup(&io, &m, NULL), ASMZIP_ERR_UNSUPPORTED, "method");
        wr16(b + loc.pos + 10, 0);
        size_t e = find_eocd(b, zlen);
        wr16(b + e + 4, 1);
        CHECK_EQ(reader_setup(&io, &m, NULL), ASMZIP_ERR_UNSUPPORTED, "multi disk");
        wr16(b + e + 4, 0);
        wr16(b + loc.pos + 34, 2);
        CHECK_EQ(reader_setup(&io, &m, NULL), ASMZIP_ERR_UNSUPPORTED, "disk start");
    }
    /* zip bomb limits */
    {
        int r2 = writer_setup(1, 0, ASMZIP_METHOD_DEFLATE);
        CHECK_EQ(r2, 0, "bomb setup");
        CHECK_EQ(add_entry("bomb.txt", TXT2, 4000, 1, 0), 0, "bomb entry");
        CHECK_EQ(asmzip_writer_done(W), 0, "bomb done");
        static uint8_t b[1 << 20]; memcpy(b, out_mem.buf, out_mem.len);
        zlen = out_mem.len;
        cd_loc loc; CHECK_EQ(cd_record(b, zlen, 0, &loc), 0, "bomb cd0");
        asmzip_io io;
        static uint8_t good[1 << 20]; memcpy(good, b, zlen);
        memio m2 = {good, sizeof good, zlen, 0};
        /* raw CD uncompressed size is 4000; inflate data makes 4000 bytes */
        wr32(b + loc.pos + 24, 100u * 1024 * 1024);   /* declared uncompressed */
        memio m = {b, sizeof b, zlen, 0};
        CHECK_EQ(reader_setup(&io, &m, NULL), ASMZIP_ERR_LIMIT, "bomb limit");
        wr32(b + loc.pos + 24, 4000);
        asmzip_limits lim; memset(&lim, 0, sizeof lim);
        lim.max_entry_size = 100;
        CHECK_EQ(reader_setup(&io, &m2, &lim), ASMZIP_ERR_LIMIT, "max entry size");
        memset(&lim, 0, sizeof lim);
        lim.max_name_len = 4;
        CHECK_EQ(reader_setup(&io, &m2, &lim), ASMZIP_ERR_LIMIT, "max name len");
        lim.max_name_len = 0; lim.max_total_size = 5;
        CHECK_EQ(reader_setup(&io, &m2, &lim), ASMZIP_ERR_LIMIT, "max total");
        memset(&lim, 0, sizeof lim);
        lim.max_ratio = 10;
        wr32(b + loc.pos + 24, 2u * 1024 * 1024);   /* 2MiB / ~50 bytes */
        memio m3 = {b, sizeof b, zlen, 0};
        CHECK_EQ(reader_setup(&io, &m3, &lim), ASMZIP_ERR_LIMIT, "ratio");
        memio m4 = {good, sizeof good, zlen, 0};
        memset(&lim, 0, sizeof lim);
        lim.max_extra_len = 1;
        CHECK_EQ(reader_setup(&io, &m4, &lim), 0, "max extra len (no extra)");
    }
    printf("ok reader mutations\n");
}

static void test_file_helpers(void) {
    /* create a source file for asmzip_entry_fwrite */
    const char *src = "asmzip_fwrite_src.bin";
    const char *out = "asmzip_fread_out.bin";
    const char *link = "asmzip_fread_link.bin";
    FILE *f = fopen(src, "wb");
    CHECK(f != NULL, "src open");
    for (int i = 0; i < 70000; i++) fputc((i * 7 + 3) & 0xff, f);
    fclose(f);
    unlink(out); unlink(link);

    int r = writer_setup(1, 0, ASMZIP_METHOD_DEFLATE);
    CHECK_EQ(r, 0, "file setup");
    r = asmzip_entry_fwrite(W, src, "from_file.bin", 13, NULL);
    CHECK_EQ(r, 0, "asmzip_entry_fwrite");
    CHECK_EQ(add_entry("dir/", NULL, 0, 0, 0), 0, "dir");
    CHECK_EQ(asmzip_writer_done(W), 0, "file done");
    CHECK(out_mem.len > 200, "archive has file data");

    int dump_ok = 0;
    {
        FILE *z = fopen("asmzip_file_test.zip", "wb");
        if (z) { fwrite(out_mem.buf, 1, out_mem.len, z); fclose(z); dump_ok = 1; }
    }
    CHECK(dump_ok, "dump zip");
    char cmd[256];
#ifdef _WIN32
    if (system("where unzip >nul 2>&1") == 0) {
        snprintf(cmd, sizeof cmd, "unzip -t asmzip_file_test.zip >nul 2>&1");
        CHECK_EQ(system(cmd), 0, "unzip accepts file helper archive");
    }
#else
    snprintf(cmd, sizeof cmd, "unzip -t asmzip_file_test.zip >/dev/null 2>&1");
    CHECK_EQ(system(cmd), 0, "unzip accepts file helper archive");
#endif

    asmzip_io io;
    memio m; memset(&m, 0, sizeof m);
    m.buf = out_mem.buf; m.len = out_mem.len; m.cap = out_mem.len;
    r = reader_setup(&io, &m, NULL);
    CHECK_EQ(r, 0, "file reader init");
    asmzip_entry_info info;
    CHECK_EQ(asmzip_reader_entry(R, 0, &info), 0, "file info");
    CHECK_EQ(info.name_len, 13, "file name len");
    CHECK_EQ(info.uncomp_size, 70000, "file size");
    CHECK(info.external_attr != 0, "file attr from stat");
    r = asmzip_entry_fread(R, 0, out);
    CHECK_EQ(r, 0, "asmzip_entry_fread");
    FILE *g = fopen(out, "rb");
    CHECK(g != NULL, "out open");
    if (g) {
        long n = 0; int c; int good = 1;
        while ((c = fgetc(g)) != EOF) {
            if (c != ((n * 7 + 3) & 0xff)) good = 0;
            n++;
        }
        fclose(g);
        CHECK_EQ(n, 70000, "extracted size");
        CHECK(good, "extracted bytes");
    }
    CHECK_EQ(asmzip_entry_fread(R, 1, "asmzip_dir_out"), ASMZIP_ERR_ARG, "fread dir");
    CHECK(access("asmzip_dir_out", F_OK) != 0, "dir file not created");
#ifndef _WIN32
    if (symlink(out, link) == 0) {
        CHECK_EQ(asmzip_entry_fread(R, 0, link), ASMZIP_ERR_SYMLINK, "fread symlink target");
        unlink(link);
    }
#endif
    /* non-regular source file */
    CHECK_EQ(asmzip_entry_fwrite(W, src, "late", 4, NULL), ASMZIP_ERR_STATE, "writer done state");
    /* fwrite failure does not finalize the entry */
    r = writer_setup(1, 0, ASMZIP_METHOD_STORE);
    CHECK_EQ(r, 0, "fwrite fail setup");
    out_mem.cap = 64;
    CHECK_EQ(asmzip_entry_fwrite(W, src, "partial.bin", 11, NULL), ASMZIP_ERR_IO, "fwrite write fail");
    CHECK_EQ(asmzip_entry_end(W), ASMZIP_ERR_IO, "fwrite did not finalize");
    CHECK_EQ(asmzip_writer_done(W), ASMZIP_ERR_IO, "fwrite done fails");
    unlink(src); unlink(out);
    printf("ok file helpers\n");
}


static int write_text_file(const char *path, const char *s) {
    FILE *f = fopen(path, "wb");
    if (!f) return -1;
    if (s && *s) fwrite(s, 1, strlen(s), f);
    fclose(f);
    return 0;
}

static int read_file_equals(const char *path, const char *s) {
    FILE *f = fopen(path, "rb");
    if (!f) return 0;
    char buf[256];
    size_t n = fread(buf, 1, sizeof buf, f);
    fclose(f);
    size_t m = strlen(s);
    return n == m && memcmp(buf, s, m) == 0;
}

static void test_security_fread(void) {
    const char *dir = "asmzip_sec_tmp";
    const char *destdir = "asmzip_sec_tmp/dest";
    const char *target = "asmzip_sec_tmp/dest/file.bin";
    const char *outside = "asmzip_sec_tmp/outside.txt";
#ifdef _WIN32
    _mkdir(dir);
    _mkdir(destdir);
#else
    mkdir(dir, 0755);
    mkdir(destdir, 0755);
#endif
    unlink(target);
    unlink(outside);
    write_text_file(outside, "KEEP-OUTSIDE");
    write_text_file(target, "KEEP-TARGET");

    /* rejected entry (unsafe name): existing target must stay untouched */
    int r = writer_setup(1, 0, ASMZIP_METHOD_STORE);
    CHECK_EQ(r, 0, "sec setup");
    CHECK_EQ(add_entry("bad.txt", "ok", 2, 0, 0), 0, "sec add");
    CHECK_EQ(asmzip_writer_done(W), 0, "sec done");
    static uint8_t z[1 << 20];
    memcpy(z, out_mem.buf, out_mem.len);
    size_t zlen = out_mem.len;
    cd_loc loc;
    CHECK_EQ(cd_record(z, zlen, 0, &loc), 0, "sec cd");
    memcpy(z + loc.pos + 46, "../evil", 7);
    memcpy(z + 30, "../evil", 7);
    memio m = {z, sizeof z, zlen, 0};
    asmzip_io io;
    CHECK_EQ(reader_setup(&io, &m, NULL), 0, "sec reader");
    CHECK_EQ(asmzip_entry_fread(R, 0, target), ASMZIP_ERR_PATH, "fread rejected path");
    CHECK(read_file_equals(target, "KEEP-TARGET"), "rejected fread preserves target");

    /* failure during extraction (CRC): pre-existing target must stay untouched */
    r = writer_setup(1, 0, ASMZIP_METHOD_STORE);
    CHECK_EQ(r, 0, "crc setup");
    CHECK_EQ(add_entry("crc.bin", "hello", 5, 0, 0), 0, "crc add");
    CHECK_EQ(asmzip_writer_done(W), 0, "crc done");
    memcpy(z, out_mem.buf, out_mem.len);
    zlen = out_mem.len;
    z[30 + 7] ^= 0xFF;
    memio m2 = {z, sizeof z, zlen, 0};
    CHECK_EQ(reader_setup(&io, &m2, NULL), 0, "crc reader");
    CHECK_EQ(asmzip_entry_fread(R, 0, target), ASMZIP_ERR_CRC, "fread crc failure");
    CHECK(read_file_equals(target, "KEEP-TARGET"), "failed fread preserves target");

#ifndef _WIN32
    /* symlinked parent in destination must not be followed */
    unlink("asmzip_sec_tmp/dest/link");
    if (symlink("..", "asmzip_sec_tmp/dest/link") == 0) {
        r = writer_setup(1, 0, ASMZIP_METHOD_STORE);
        CHECK_EQ(r, 0, "sym setup");
        CHECK_EQ(add_entry("outside.txt", "HACKED", 6, 0, 0), 0, "sym add");
        CHECK_EQ(asmzip_writer_done(W), 0, "sym done");
        memio m3 = {out_mem.buf, out_mem.len, out_mem.len, 0};
        CHECK_EQ(reader_setup(&io, &m3, NULL), 0, "sym reader");
        CHECK_EQ(asmzip_entry_fread(R, 0, "asmzip_sec_tmp/dest/link/outside.txt"),
                 ASMZIP_ERR_SYMLINK, "fread rejects symlink parent");
        CHECK(read_file_equals(outside, "KEEP-OUTSIDE"), "outside file untouched");
        unlink("asmzip_sec_tmp/dest/link");
    }
#endif
    unlink(target);
    unlink(outside);
#ifdef _WIN32
    _rmdir(destdir);
    _rmdir(dir);
#else
    rmdir(destdir);
    rmdir(dir);
#endif
    printf("ok security fread\n");
}

static void test_security_paths(void) {
    int r = writer_setup(1, 0, ASMZIP_METHOD_STORE);
    CHECK_EQ(r, 0, "paths setup");
    static const char *bad[] = {
        "a:b", "file:stream", "CON", "con.txt", "NUL", "COM1", "lpt9.txt",
        "AUX", "PRN", "trailing.", "trailing ", "a/b.", "a/b ", "a?b",
        "a*b", "a\"b", "a<b", "a>b", "a|b", "CLOCK$", "clock$.txt",
        "CON .txt", "COM1 .txt", "CONIN$", "CONOUT$", "conout$.txt",
        "C:foo", "a//b", "./a", "../a", "/abs"
    };
    for (size_t i = 0; i < sizeof bad / sizeof bad[0]; i++)
        CHECK_EQ(asmzip_entry_begin(W, bad[i], strlen(bad[i]), NULL), ASMZIP_ERR_PATH, bad[i]);
    CHECK_EQ(add_entry("good.txt", "ok", 2, 0, 0), 0, "paths good");
    CHECK_EQ(asmzip_writer_done(W), 0, "paths done");
    static const char *rbad[] = {"con.txt.", "nul.txt.", "a:b/c.d?", "trail.  ", "com1.x? "};
    static uint8_t z[1 << 20];
    for (size_t i = 0; i < sizeof rbad / sizeof rbad[0]; i++) {
        memcpy(z, out_mem.buf, out_mem.len);
        size_t zlen = out_mem.len;
        cd_loc loc;
        CHECK_EQ(cd_record(z, zlen, 0, &loc), 0, "paths cd");
        if (strlen(rbad[i]) != loc.name_len) continue;
        memcpy(z + loc.pos + 46, rbad[i], loc.name_len);
        memcpy(z + 30, rbad[i], loc.name_len);
        memio m = {z, sizeof z, zlen, 0};
        asmzip_io io;
        CHECK_EQ(reader_setup(&io, &m, NULL), 0, "paths reader");
        CHECK_EQ(asmzip_entry_open(R, 0), ASMZIP_ERR_PATH, rbad[i]);
    }
    printf("ok security paths\n");
}

static void test_security_overlap(void) {
    int r = writer_setup(1, 0, ASMZIP_METHOD_STORE);
    CHECK_EQ(r, 0, "ov2 setup");
    CHECK_EQ(add_entry("same.txt", "aaaa", 4, 0, 0), 0, "ov2 e0");
    CHECK_EQ(add_entry("same.txt", "bbbbbb", 6, 0, 0), 0, "ov2 e1");
    CHECK_EQ(add_entry("other.txt", "cccccccc", 8, 0, 0), 0, "ov2 e2");
    CHECK_EQ(asmzip_writer_done(W), 0, "ov2 done");
    static uint8_t z[1 << 20];
    memcpy(z, out_mem.buf, out_mem.len);
    size_t zlen = out_mem.len;
    cd_loc l0, l1;
    CHECK_EQ(cd_record(z, zlen, 0, &l0), 0, "ov2 cd0");
    CHECK_EQ(cd_record(z, zlen, 1, &l1), 0, "ov2 cd1");
    wr32(z + l1.pos + 42, rd32(z + l0.pos + 42));
    memio m = {z, sizeof z, zlen, 0};
    asmzip_io io;
    CHECK_EQ(reader_setup(&io, &m, NULL), 0, "ov2 reader");
    CHECK_EQ(asmzip_entry_open(R, 0), ASMZIP_ERR_OVERLAP, "ov2 open 0");
    CHECK_EQ(asmzip_entry_open(R, 1), ASMZIP_ERR_OVERLAP, "ov2 open 1");
    CHECK_EQ(asmzip_entry_open(R, 2), 0, "ov2 open 2");
    uint8_t out[16];
    size_t n = 0;
    CHECK_EQ(read_all(R, out, sizeof out, &n), ASMZIP_DONE, "ov2 read 2");
    CHECK_EQ(n, 8, "ov2 size");
    CHECK(memcmp(out, "cccccccc", 8) == 0, "ov2 data");
    CHECK_EQ(asmzip_entry_close(R), 0, "ov2 close");
    CHECK_EQ(asmzip_entry_open(R, 0), ASMZIP_ERR_OVERLAP, "ov2 open 0 again");
    printf("ok security overlap\n");
}

static void test_external_archives(void) {
    static uint8_t buf[1 << 20];
    int r;
#ifdef _WIN32
    if (system("python --version >nul 2>&1") != 0) {
        printf("skip external archives (python not found)\n");
        return;
    }
    r = system("python -c \"import zipfile,shutil; shutil.rmtree('asmzip_ext',ignore_errors=True); "
               "import os; os.makedirs('asmzip_ext/sub',exist_ok=True); "
               "open('asmzip_ext/a.txt','wb').write(b'external zip file\\n'); "
               "open('asmzip_ext/b.bin','wb').write(bytes(((i*7+3)&255) for i in range(5000))); "
               "open('asmzip_ext/sub/caf\\u00e9.txt','wb').write(b'utf8 caf\\xc3\\xa9\\n'); "
               "z=zipfile.ZipFile('asmzip_ext.zip','w',zipfile.ZIP_DEFLATED); z.write('asmzip_ext/a.txt','a.txt'); "
               "z.write('asmzip_ext/b.bin','b.bin'); z.writestr('sub/caf\\u00e9.txt',b'utf8 caf\\xc3\\xa9\\n'); z.close(); "
               "z=zipfile.ZipFile('asmzip_ext_py.zip','w',zipfile.ZIP_DEFLATED); z.writestr('one.txt','ONE '*100); "
               "z.writestr('two.bin',bytes(range(256)),compress_type=zipfile.ZIP_STORED); z.writestr('dir/caf\\u00e9.txt','PYCAF'); z.close()\"");
#else
    /* archives made by Info-ZIP zip and Python zipfile */
    r = system("rm -rf asmzip_ext asmzip_ext.zip asmzip_ext_py.zip && mkdir -p asmzip_ext/sub && "
               "printf 'external zip file\\n' > asmzip_ext/a.txt && "
               "head -c 5000 /dev/urandom > asmzip_ext/b.bin && "
               "printf 'utf8 caf\\xc3\\xa9\\n' > asmzip_ext/sub/caf\\xc3\\xa9.txt && "
               "cd asmzip_ext && zip -q -r ../asmzip_ext.zip a.txt b.bin sub && "
               "python3 -c \"import zipfile; z=zipfile.ZipFile('../asmzip_ext_py.zip','w',zipfile.ZIP_DEFLATED); "
               "z.writestr('one.txt','ONE '*100); z.writestr('two.bin',bytes(range(256)),compress_type=zipfile.ZIP_STORED); "
               "z.writestr('dir/caf\\u00e9.txt','PYCAF'); z.close()\"");
#endif
    CHECK_EQ(r, 0, "create external archives");
    const char *paths[2] = {"asmzip_ext.zip", "asmzip_ext_py.zip"};
    for (int pi = 0; pi < 2; pi++) {
        FILE *f = fopen(paths[pi], "rb");
        CHECK(f != NULL, "external open");
        if (!f) continue;
        size_t n = fread(buf, 1, sizeof buf, f);
        fclose(f);
        memio m = {buf, sizeof buf, n, 0};
        asmzip_io io;
        r = reader_setup(&io, &m, NULL);
        CHECK_EQ(r, 0, paths[pi]);
        if (r) continue;
        uint64_t count = asmzip_reader_count(R);
        CHECK(count >= 3, "external count");
        for (uint64_t i = 0; i < count; i++) {
            asmzip_entry_info info;
            CHECK_EQ(asmzip_reader_entry(R, i, &info), 0, "external info");
            if (info.is_dir) continue;
            CHECK_EQ(asmzip_entry_open(R, i), 0, "external open entry");
            static uint8_t data[65536];
            size_t got_len = 0;
            int st = read_all(R, data, sizeof data, &got_len);
            CHECK_EQ(st, ASMZIP_DONE, "external read");
            CHECK_EQ(got_len, info.uncomp_size, "external size");
            if (strstr(info.name, "one.txt")) CHECK(got_len == 400, "one.txt len");
            if (strstr(info.name, "two.bin")) {
                CHECK_EQ(got_len, 256, "two.bin len");
                int ok = 1; for (int k = 0; k < 256; k++) if (data[k] != (uint8_t)k) ok = 0;
                CHECK(ok, "two.bin data");
            }
            if (strstr(info.name, "a.txt")) CHECK(memcmp(data, "external zip file\n", 18) == 0, "a.txt data");
            if (strstr(info.name, "caf")) CHECK(memcmp(data, "PYCAF", 5) == 0 || memcmp(data, "utf8 caf", 8) == 0, "utf8 data");
            CHECK_EQ(asmzip_entry_close(R), 0, "external close");
        }
    }
    printf("ok external archives\n");
}

int main(void) {
    W = malloc(asmzip_writer_size());
    R = malloc(asmzip_reader_size());
    if (!W || !R) { printf("out of memory\n"); return 1; }
    test_roundtrip(1, ASMZIP_ZIP64_AUTO, "patch+auto");
    test_roundtrip(0, ASMZIP_ZIP64_AUTO, "descriptor+auto");
    test_roundtrip(1, ASMZIP_ZIP64_ALWAYS, "patch+zip64");
    test_roundtrip(0, ASMZIP_ZIP64_ALWAYS, "descriptor+zip64");
    test_writer_errors();
    test_max_entries();
    test_reader_mutations();
    test_file_helpers();
    test_security_fread();
    test_security_paths();
    test_security_overlap();
    test_external_archives();
    if (failures) { printf("%d FAILURES\n", failures); return 1; }
    printf("all tests passed\n");
    return 0;
}
