/* asmzip example: make a ZIP archive from files
 *
 * usage: zip <archive.zip> <file>...
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <fcntl.h>
#ifdef _WIN32
#include <io.h>
#define open _open
#define close _close
#define write _write
#define lseek _lseeki64
#define unlink _unlink
#define O_BINARY _O_BINARY
typedef __int64 asm_off_t;
#else
#include <unistd.h>
#define O_BINARY 0
typedef off_t asm_off_t;
#endif
#include "asmzip.h"

typedef struct file_ctx {
    int fd;
} file_ctx;

static int64_t write_cb(void *ctx, const void *buf, size_t n) {
    file_ctx *f = (file_ctx *)ctx;
    long r = write(f->fd, buf, (unsigned)n);
    return (r < 0 || (size_t)r != n) ? -1 : (int64_t)n;
}

static int seek_cb(void *ctx, uint64_t off) {
    file_ctx *f = (file_ctx *)ctx;
    return lseek(f->fd, (asm_off_t)off, SEEK_SET) == (asm_off_t)-1 ? -1 : 0;
}

static void *W;

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: %s <archive.zip> <file>...\n", argv[0]);
        return 2;
    }
    file_ctx fc;
    fc.fd = open(argv[1], O_WRONLY | O_CREAT | O_TRUNC | O_BINARY, 0644);
    if (fc.fd < 0) { perror("open archive"); return 1; }

    asmzip_io io;
    memset(&io, 0, sizeof io);
    io.ctx = &fc;
    io.write = write_cb;
    io.seek_write = seek_cb;

    asmzip_writer_opts wo;
    memset(&wo, 0, sizeof wo);
    wo.struct_size = sizeof wo;
    wo.default_method = ASMZIP_METHOD_DEFLATE; /* match the other examples: level 6 */
    wo.level = 6;

    W = malloc(asmzip_writer_size());
    if (!W) { fprintf(stderr, "out of memory\n"); close(fc.fd); return 1; }
    int r = asmzip_writer_init(W, &io, &wo);
    if (r) { fprintf(stderr, "writer_init: %d\n", r); close(fc.fd); return 1; }

    int bad = 0;
    for (int i = 2; i < argc; i++) {
        const char *slash = strrchr(argv[i], '/');
        const char *bslash = strrchr(argv[i], '\\');
        const char *name = slash ? slash + 1 : argv[i];
        if (bslash && (!slash || bslash > slash)) name = bslash + 1;
        r = asmzip_entry_fwrite(W, argv[i], name, strlen(name), NULL);
        if (r) {
            fprintf(stderr, "%s: add failed: %d\n", argv[i], r);
            bad = 1;
        }
    }
    r = asmzip_writer_done(W);
    if (r) {
        fprintf(stderr, "writer_done: %d\n", r);
        bad = 1;
    }
    close(fc.fd);
    if (bad) remove(argv[1]);
    return bad;
}
