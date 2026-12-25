/*
 * asmzip
 * Copyright (c) 2027 Tine Samir
 * MIT License
 */
#ifndef ASMZIP_H
#define ASMZIP_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* -----| status codes */
#define ASMZIP_OK               0
#define ASMZIP_DONE             1
#define ASMZIP_ERR_ARG         -1
#define ASMZIP_ERR_IO          -2
#define ASMZIP_ERR_FORMAT      -3
#define ASMZIP_ERR_UNSUPPORTED -4
#define ASMZIP_ERR_CRC         -5
#define ASMZIP_ERR_SIZE        -6
#define ASMZIP_ERR_LIMIT       -7
#define ASMZIP_ERR_PATH        -8
#define ASMZIP_ERR_SYMLINK     -9
#define ASMZIP_ERR_OVERLAP    -10
#define ASMZIP_ERR_OFFSET     -11
#define ASMZIP_ERR_STATE      -12
#define ASMZIP_ERR_DEFLATE    -13

/* -----| compression methods */
#define ASMZIP_METHOD_STORE   0
#define ASMZIP_METHOD_DEFLATE 8

/* -----| ZIP64 policy */
#define ASMZIP_ZIP64_AUTO     0
#define ASMZIP_ZIP64_ALWAYS   1
#define ASMZIP_ZIP64_NEVER    2

/* -----| entry options flags */
#define ASMZIP_ENTRY_DIR      1u
#define ASMZIP_ENTRY_STORE    2u

/* -----| limits and sizes */
#define ASMZIP_MAX_ENTRIES    65535u
#define ASMZIP_NAME_ARENA     262144u
#define ASMZIP_MAX_NAME       4096u
#define ASMZIP_IOBUF_SIZE     4096u
#define ASMZIP_READ_BUF       66048u
#define ASMZIP_NAME_MAX       65535u

#define ASMZIP_DEFAULT_MAX_ENTRIES    1000000ull
#define ASMZIP_DEFAULT_MAX_NAME       4096ull
#define ASMZIP_DEFAULT_MAX_ENTRY_SIZE 1073741824ull
#define ASMZIP_DEFAULT_MAX_TOTAL_SIZE 4294967296ull
#define ASMZIP_DEFAULT_MAX_RATIO      1000ull
#define ASMZIP_DEFAULT_MAX_EXTRA      65535ull
#define ASMZIP_RATIO_MIN              1048576ull

/* -----| I/O callbacks */
typedef struct asmzip_io {
    void *ctx;
    /* -----| read up to n bytes at absolute offset; return count (0 = EOF) or < 0 on error */
    int64_t (*read_at)(void *ctx, uint64_t offset, void *buf, size_t n);
    /* -----| write n bytes at the current position; return n on success or < 0 on error */
    int64_t (*write)(void *ctx, const void *buf, size_t n);
    /* -----| optional: move output position to absolute offset; NULL = no local-header patch */
    int (*seek_write)(void *ctx, uint64_t offset);
    /* -----| total input size in bytes; required by the reader, unused by the writer */
    uint64_t (*size)(void *ctx);
} asmzip_io;

/* -----| writer options */
typedef struct asmzip_writer_opts {
    uint32_t struct_size;
    /* -----| ASMZIP_METHOD_STORE or ASMZIP_METHOD_DEFLATE */
    uint8_t  default_method;
    /* -----| 0 = 9, else 1..9 */
    uint8_t  level;
    /* -----| ASMZIP_ZIP64_* */
    uint8_t  zip64;
    uint8_t  reserved;
} asmzip_writer_opts;

/* -----| entry options */
typedef struct asmzip_entry_opts {
    uint32_t struct_size;
    /* -----| 0 = use writer default, 8 = DEFLATE */
    uint8_t  method;
    /* -----| 0 = use writer default, else 1..9 */
    uint8_t  level;
    uint16_t reserved;
    uint32_t dos_time;
    uint32_t dos_date;
    uint32_t external_attr;
    /* -----| ASMZIP_ENTRY_* */
    uint32_t flags;
} asmzip_entry_opts;

typedef struct asmzip_limits {
    uint64_t max_entries;
    uint64_t max_name_len;
    uint64_t max_entry_size;
    uint64_t max_total_size;
    uint64_t max_ratio;
    uint64_t max_extra_len;
} asmzip_limits;

typedef struct asmzip_entry_info {
    const char *name;
    uint32_t name_len;
    uint16_t method;
    uint16_t flags;
    uint32_t crc32;
    uint32_t dos_time;
    uint32_t dos_date;
    uint32_t external_attr;
    uint64_t comp_size;
    uint64_t uncomp_size;
    uint64_t data_offset;
    uint8_t  is_dir;
    uint8_t  is_zip64;
    uint8_t  is_symlink;
    uint8_t  reserved;
} asmzip_entry_info;

/* -----| state memory is opaque; allocate at least this many bytes */
/* -----| get writer state size in bytes */
size_t asmzip_writer_size(void);
/* -----| get reader state size in bytes */
size_t asmzip_reader_size(void);
/* -----| initialise writer state */
int asmzip_writer_init(void *mem, const asmzip_io *io,
                       const asmzip_writer_opts *opts);
/* -----| start a new entry */
int asmzip_entry_begin(void *mem, const char *name, size_t name_len,
                       const asmzip_entry_opts *opts);
/* -----| write data to the current entry */
int asmzip_entry_write(void *mem, const void *data, size_t len);
/* -----| end the current entry */
int asmzip_entry_end(void *mem);
/* -----| finish the archive and write the central directory */
int asmzip_writer_done(void *mem);
/* -----| initialise reader state and read the central directory */
int asmzip_reader_init(void *mem, const asmzip_io *io,
                       const asmzip_limits *limits);
/* -----| get the archive entry count */
uint64_t asmzip_reader_count(void *mem);
/* -----| get info for one entry */
int asmzip_reader_entry(void *mem, uint64_t index, asmzip_entry_info *out);
/* -----| open one entry for extraction */
int asmzip_entry_open(void *mem, uint64_t index);
/* -----| read uncompressed data from the open entry */
int asmzip_entry_read(void *mem, void *buf, size_t cap, size_t *produced);
/* -----| close the open entry */
int asmzip_entry_close(void *mem);

/* -----| platform file helpers */
/* -----| extract one entry to a file (asmzip_file.o) */
int asmzip_entry_fread(void *mem, uint64_t index, const char *fs_path);
/* -----| add a regular file as a new entry (asmzip_filew.o) */
int asmzip_entry_fwrite(void *mem, const char *fs_path,
                     const char *name, size_t name_len,
                     const asmzip_entry_opts *opts);

#ifdef __cplusplus
}
#endif
#endif
