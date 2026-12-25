/* size comparison example: zip with zlib + minizip (zlib contrib)
 * usage: minizip_zip <archive.zip> <file>...
 */
#include <stdio.h>
#include <string.h>
#include "zip.h"
#include "zlib.h"

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: %s <archive.zip> <file>...\n", argv[0]);
        return 2;
    }
    zipFile zf = zipOpen(argv[1], APPEND_STATUS_CREATE);
    if (!zf) {
        fprintf(stderr, "minizip open failed\n");
        return 1;
    }
    unsigned char buf[65536];
    int bad = 0;
    for (int i = 2; i < argc; i++) {
        const char *name = strrchr(argv[i], '/');
        name = name ? name + 1 : argv[i];
        zip_fileinfo zi;
        memset(&zi, 0, sizeof zi);
        if (zipOpenNewFileInZip(zf, name, &zi, NULL, 0, NULL, 0, NULL,
                                Z_DEFLATED, Z_DEFAULT_COMPRESSION) != ZIP_OK) {
            fprintf(stderr, "%s: entry open failed\n", argv[i]);
            bad = 1;
            continue;
        }
        FILE *f = fopen(argv[i], "rb");
        if (!f) {
            fprintf(stderr, "%s: open failed\n", argv[i]);
            bad = 1;
        } else {
            size_t n;
            while ((n = fread(buf, 1, sizeof buf, f)) > 0) {
                if (zipWriteInFileInZip(zf, buf, (unsigned)n) != ZIP_OK) {
                    fprintf(stderr, "%s: write failed\n", argv[i]);
                    bad = 1;
                    break;
                }
            }
            fclose(f);
        }
        if (zipCloseFileInZip(zf) != ZIP_OK) { bad = 1; }
    }
    zipClose(zf, NULL);
    if (bad) remove(argv[1]);
    return bad;
}
