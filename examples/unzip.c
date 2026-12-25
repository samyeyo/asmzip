/* asmzip example: extract a ZIP archive into the current directory
 *
 * usage: unzip <archive.zip>
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <sys/stat.h>
#include <fcntl.h>
#ifdef _WIN32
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
#define O_BINARY 0
typedef off_t asm_off_t;
typedef struct stat asm_stat_t;
#endif
#include "asmzip.h"

typedef struct file_ctx {
    int fd;
} file_ctx;

static int64_t read_at_cb(void *ctx, uint64_t off, void *buf, size_t n) {
    file_ctx *f = (file_ctx *)ctx;
    if (lseek(f->fd, (asm_off_t)off, SEEK_SET) == (asm_off_t)-1) return -1;
    return (int64_t)read(f->fd, buf, (unsigned)n);
}

static uint64_t size_cb(void *ctx) {
    file_ctx *f = (file_ctx *)ctx;
    asm_stat_t st;
    return fstat(f->fd, &st) == 0 ? (uint64_t)st.st_size : 0;
}

static void *R;

int main(int argc, char **argv) {
    if (argc != 2) {
        fprintf(stderr, "usage: %s <archive.zip>\n", argv[0]);
        return 2;
    }
    file_ctx fc;
    fc.fd = open(argv[1], O_RDONLY | O_BINARY);
    if (fc.fd < 0) { perror("open archive"); return 1; }

    asmzip_io io;
    memset(&io, 0, sizeof io);
    io.ctx = &fc;
    io.read_at = read_at_cb;
    io.size = size_cb;

    R = malloc(asmzip_reader_size());
    if (!R) { fprintf(stderr, "out of memory\n"); close(fc.fd); return 1; }
    int r = asmzip_reader_init(R, &io, NULL);  /* default limits */
    if (r) { fprintf(stderr, "reader_init: %d\n", r); close(fc.fd); return 1; }

    uint64_t count = asmzip_reader_count(R);
    int bad = 0;
    char path[4097];
    for (uint64_t i = 0; i < count; i++) {
        asmzip_entry_info info;
        r = asmzip_reader_entry(R, i, &info);
        if (r) {
            fprintf(stderr, "entry %llu: %d\n", (unsigned long long)i, r);
            bad = 1;
            continue;
        }
        if (info.is_dir) continue;
        if (info.name_len >= sizeof path) {
            fprintf(stderr, "entry %llu: name too long\n", (unsigned long long)i);
            bad = 1;
            continue;
        }
        memcpy(path, info.name, info.name_len);
        path[info.name_len] = 0;
        for (char *p = path + 1; *p; p++) {
            if (*p == '/') {
                *p = 0;
#ifdef _WIN32
                _mkdir(path);
#else
                mkdir(path, 0755);
#endif
                *p = '/';
            }
        }
        r = asmzip_entry_fread(R, i, path);
        if (r) {
            fprintf(stderr, "%s: extract failed: %d\n", path, r);
            bad = 1;
        } else {
            printf("%s\n", path);
        }
    }
    close(fc.fd);
    return bad;
}
