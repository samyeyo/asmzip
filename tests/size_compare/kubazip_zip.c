/* size comparison example: zip with kuba--/zip (kubazip)
 * usage: kubazip_zip <archive.zip> <file>...
 */
#include <stdio.h>
#include <string.h>
#include "zip.h"

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: %s <archive.zip> <file>...\n", argv[0]);
        return 2;
    }
    struct zip_t *z = zip_open(argv[1], ZIP_DEFAULT_COMPRESSION_LEVEL, 'w');
    if (!z) {
        fprintf(stderr, "kubazip open failed\n");
        return 1;
    }
    int bad = 0;
    for (int i = 2; i < argc; i++) {
        const char *name = strrchr(argv[i], '/');
        name = name ? name + 1 : argv[i];
        if (zip_entry_open(z, name) != 0) {
            fprintf(stderr, "%s: entry open failed\n", argv[i]);
            bad = 1;
            continue;
        }
        if (zip_entry_fwrite(z, argv[i]) != 0) {
            fprintf(stderr, "%s: add failed\n", argv[i]);
            bad = 1;
        }
        zip_entry_close(z);
    }
    zip_close(z);
    if (bad) remove(argv[1]);
    return bad;
}
