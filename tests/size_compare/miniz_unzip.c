/* size comparison example: unzip with miniz alone
 * usage: miniz_unzip <archive.zip>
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
#include "miniz.h"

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
    mz_zip_archive za;
    memset(&za, 0, sizeof za);
    if (!mz_zip_reader_init_file(&za, argv[1], 0)) {
        fprintf(stderr, "miniz reader init failed\n");
        return 1;
    }
    int bad = 0;
    mz_uint n = mz_zip_reader_get_num_files(&za);
    for (mz_uint i = 0; i < n; i++) {
        mz_zip_archive_file_stat st;
        if (!mz_zip_reader_file_stat(&za, i, &st)) { bad = 1; continue; }
        if (st.m_is_directory) continue;
        char path[4097];
        size_t len = strlen(st.m_filename);
        if (len == 0 || len >= sizeof path) { bad = 1; continue; }
        memcpy(path, st.m_filename, len + 1);
        mkdirs(path);
        if (!mz_zip_reader_extract_to_file(&za, i, path, 0)) {
            fprintf(stderr, "%s: extract failed\n", path);
            bad = 1;
        } else {
            printf("%s\n", path);
        }
    }
    mz_zip_reader_end(&za);
    return bad;
}
