#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <sys/stat.h>
#include <fcntl.h>
#ifdef _WIN32
#include <windows.h>
#include <io.h>
#include <direct.h>
#define open _open
#define close _close
#define read _read
#define lseek _lseeki64
#define fstat _fstat64
#define pread(fd,buf,n,off) (_lseeki64((fd),(off),SEEK_SET), _read((fd),(buf),(unsigned)(n)))
#define O_BINARY _O_BINARY
typedef __int64 asm_off_t;
typedef struct _stat64 asm_stat_t;
#else
#include <unistd.h>
#include <errno.h>
#define O_BINARY 0
typedef off_t asm_off_t;
typedef struct stat asm_stat_t;
#endif
#include "asmzip.h"
typedef struct { int fd; } file_ctx;
static int64_t read_at_cb(void *ctx, uint64_t off, void *buf, size_t n) {
    return (int64_t)pread(((file_ctx *)ctx)->fd, buf, (unsigned)n, (asm_off_t)off);
}
static uint64_t size_cb(void *ctx) {
    asm_stat_t st; file_ctx *f = (file_ctx *)ctx;
    return fstat(f->fd, &st) == 0 ? (uint64_t)st.st_size : 0;
}

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    file_ctx fc;
    fc.fd = open(argv[1], O_RDONLY | O_BINARY);
    if (fc.fd < 0) return 1;
    asmzip_io io = {0};
    io.ctx = &fc; io.read_at = read_at_cb; io.size = size_cb;
    void *R = malloc(asmzip_reader_size());
    if (!R) { close(fc.fd); return 1; }
    int r = asmzip_reader_init(R, &io, NULL), bad = 0;
    if (r) { close(fc.fd); return 1; }
    char path[4097];
    for (uint64_t i = 0, count = asmzip_reader_count(R); i < count; i++) {
        asmzip_entry_info info;
        if (asmzip_reader_entry(R, i, &info)) { bad = 1; continue; }
        if (info.is_dir) continue;
        if (info.name_len >= sizeof path) { bad = 1; continue; }
        memcpy(path, info.name, info.name_len); path[info.name_len] = 0;
        if (asmzip_entry_fread(R, i, path)) { bad = 1; continue; }
    }
    close(fc.fd);
    return bad;
}
