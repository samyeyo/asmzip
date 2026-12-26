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

/* Create missing parent directories without following symlinks. */
static int make_parents(const char *path) {
    char tmp[4097];
#ifdef _WIN32
    size_t len = strlen(path);
    if (len >= sizeof tmp) return -1;
    for (size_t i = 1; i < len; i++) {
        if (path[i] != '/') continue;
        if (i >= sizeof tmp) return -1;
        memcpy(tmp, path, i);
        tmp[i] = 0;
        DWORD a = GetFileAttributesA(tmp);
        if (a == INVALID_FILE_ATTRIBUTES) {
            if (_mkdir(tmp) != 0) {
                a = GetFileAttributesA(tmp);
                if (a == INVALID_FILE_ATTRIBUTES) return -1;
            } else {
                a = GetFileAttributesA(tmp);
            }
        }
        if (a == INVALID_FILE_ATTRIBUTES) return -1;
        if (a & FILE_ATTRIBUTE_REPARSE_POINT) return -1;
        if (!(a & FILE_ATTRIBUTE_DIRECTORY)) return -1;
    }
    return 0;
#else
    int dirfd = AT_FDCWD;
    int owned = 0;
    size_t start = 0;
    for (size_t i = 0; path[i]; i++) {
        if (path[i] != '/') continue;
        size_t clen = i - start;
        if (clen == 0 || clen >= sizeof tmp) {
            if (owned) close(dirfd);
            return -1;
        }
        memcpy(tmp, path + start, clen);
        tmp[clen] = 0;
        int fd = openat(dirfd, tmp, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
        if (fd < 0 && (errno == ENOENT || errno == EEXIST)) {
            if (mkdirat(dirfd, tmp, 0755) != 0 && errno != EEXIST) {
                if (owned) close(dirfd);
                return -1;
            }
            fd = openat(dirfd, tmp, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
        }
        if (fd < 0) {
            if (owned) close(dirfd);
            return -1;
        }
        if (owned) close(dirfd);
        dirfd = fd;
        owned = 1;
        start = i + 1;
    }
    if (owned) close(dirfd);
    return 0;
#endif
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
        /* Validate the entry name and path before creating any directory. */
        r = asmzip_entry_open(R, i);
        if (r) {
            fprintf(stderr, "entry %llu: rejected: %d\n", (unsigned long long)i, r);
            bad = 1;
            continue;
        }
        r = asmzip_entry_close(R);
        if (r) {
            fprintf(stderr, "entry %llu: close failed: %d\n", (unsigned long long)i, r);
            bad = 1;
            continue;
        }
        memcpy(path, info.name, info.name_len);
        path[info.name_len] = 0;
        if (make_parents(path) != 0) {
            fprintf(stderr, "%s: cannot create parent directory\n", path);
            bad = 1;
            continue;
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
