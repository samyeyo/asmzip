/* size comparison example: zip with miniz alone
 * usage: miniz_zip <archive.zip> <file>...
 */
#include <stdio.h>
#include <string.h>
#include "miniz.h"

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: %s <archive.zip> <file>...\n", argv[0]);
        return 2;
    }
    mz_zip_archive za;
    memset(&za, 0, sizeof za);
    if (!mz_zip_writer_init_file(&za, argv[1], 0)) {
        fprintf(stderr, "miniz writer init failed\n");
        return 1;
    }
    int bad = 0;
    for (int i = 2; i < argc; i++) {
        const char *name = strrchr(argv[i], '/');
        name = name ? name + 1 : argv[i];
        if (!mz_zip_writer_add_file(&za, name, argv[i], NULL, 0, MZ_DEFAULT_COMPRESSION)) {
            fprintf(stderr, "%s: add failed\n", argv[i]);
            bad = 1;
        }
    }
    if (!mz_zip_writer_finalize_archive(&za)) {
        fprintf(stderr, "finalize failed\n");
        bad = 1;
    }
    mz_zip_writer_end(&za);
    if (bad) remove(argv[1]);
    return bad;
}
