/* size comparison example: unzip with kuba--/zip (kubazip)
 * usage: kubazip_unzip <archive.zip>
 */
#include <stdio.h>
#include <string.h>
#ifdef _WIN32
#include <direct.h>
#define MAKE_DIR(p) _mkdir(p)
#else
#include <sys/stat.h>
#define MAKE_DIR(p) mkdir((p), 0755)
#endif
#include "zip.h"

static void mkdirs(char *path) {
    for (char *p = path + 1; *p; p++) {
        if (*p == '/' || *p == '\\') {
            char sep = *p;
            *p = 0;
            MAKE_DIR(path);
            *p = sep;
        }
    }
}

int main(int argc, char **argv) {
    if (argc != 2) {
        fprintf(stderr, "usage: %s <archive.zip>\n", argv[0]);
        return 2;
    }
    struct zip_t *z = zip_open(argv[1], 0, 'r');
    if (!z) {
        fprintf(stderr, "kubazip open failed\n");
        return 1;
    }
    int bad = 0;
    long long n = (long long)zip_entries_total(z);
    for (long long i = 0; i < n; i++) {
        if (zip_entry_openbyindex(z, (size_t)i) != 0) {
            fprintf(stderr, "entry %lld: open failed\n", i);
            bad = 1;
            continue;
        }
        if (zip_entry_isdir(z)) {
            zip_entry_close(z);
            continue;
        }
        const char *name = zip_entry_name(z);
        char path[4097];
        size_t len = name ? strlen(name) : 0;
        if (len == 0 || len >= sizeof path) {
            bad = 1;
            zip_entry_close(z);
            continue;
        }
        memcpy(path, name, len + 1);
        mkdirs(path);
        if (zip_entry_fread(z, path) != 0) {
            fprintf(stderr, "%s: extract failed\n", path);
            bad = 1;
        } else {
            printf("%s\n", path);
        }
        zip_entry_close(z);
    }
    zip_close(z);
    return bad;
}
