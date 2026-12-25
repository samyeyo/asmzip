/* size comparison example: unzip with zlib + minizip (zlib contrib)
 * usage: minizip_unzip <archive.zip>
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
#include "unzip.h"
#include "zlib.h"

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
    unzFile uf = unzOpen(argv[1]);
    if (!uf) {
        fprintf(stderr, "minizip open failed\n");
        return 1;
    }
    int bad = 0;
    if (unzGoToFirstFile(uf) == UNZ_OK) {
        do {
            unz_file_info fi;
            char name[4097];
            if (unzGetCurrentFileInfo(uf, &fi, name, sizeof name,
                                      NULL, 0, NULL, 0) != UNZ_OK) {
                bad = 1;
                break;
            }
            size_t len = strlen(name);
            if (len == 0 || name[len - 1] == '/') continue;
            mkdirs(name);
            if (unzOpenCurrentFile(uf) != UNZ_OK) { bad = 1; continue; }
            FILE *f = fopen(name, "wb");
            if (!f) {
                fprintf(stderr, "%s: open failed\n", name);
                bad = 1;
                unzCloseCurrentFile(uf);
                continue;
            }
            unsigned char buf[65536];
            int n = 0;
            while ((n = unzReadCurrentFile(uf, buf, sizeof buf)) > 0) {
                if (fwrite(buf, 1, (size_t)n, f) != (size_t)n) { bad = 1; break; }
            }
            if (n < 0) bad = 1;
            fclose(f);
            if (unzCloseCurrentFile(uf) != UNZ_OK) bad = 1;
        } while (unzGoToNextFile(uf) == UNZ_OK);
    }
    unzClose(uf);
    return bad;
}
