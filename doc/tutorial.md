# Tutorial

This guide shows you how to build asmzip, link it to a C program, and use it
to write and read ZIP archives. It assumes you know basic C and how to run
commands in a terminal or command prompt.

asmzip has no file system code, no memory allocator, and no C library calls.
Your program gives it two things:

- a memory buffer for the archive state;
- an `asmzip_io` struct with callbacks that read and write bytes.

asmzip uses [asmgz](../asmgz) for DEFLATE compression and CRC-32. The asmgz
code is inside the asmzip library. Your program links only asmzip. You still
need to build asmgz first, because the asmzip build copies the asmgz objects
into `libasmzip`.

## 1. Get the source

Get `asmzip` and `asmgz` and put them side by side:

```sh
git clone https://github.com/samyeyo/asmzip.git
git clone https://github.com/samyeyo/asmgz.git
```

You need:

- a C compiler;
- `build.sh` on Linux and macOS;
- `build.bat` on Windows, run from a developer command prompt (ie with a C compiler available in the PATH)
- the asmgz assembler requirements for your platform (see the asmgz README).

You do not need a C compiler to build the asmzip library itself, because it
is written in assembly. You do need a C compiler to build your program and
the tests.

## 2. Build asmgz

Build asmgz first. The asmzip build takes the compiled asmgz objects from
`asmgz/build/<target>/`.

On Linux, macOS, iOS, or Android:

```sh
cd asmgz
./build.sh                          # host target (autodetected)
./build.sh --target macos-arm64     # or another target
```

On Windows:

```bat
cd asmgz
build.bat --target win64
```

See the asmgz README for all targets and toolchains.

The asmzip build uses the asmgz library in `asmgz/build/<target>/`:

- `libasmgz.a` on Linux, macOS, iOS, Android, and Windows LLVM or MinGW;
- `libasmgz.lib` on Windows with MSVC.

Do not link this library in your program. The asmzip build copies its objects
into `libasmzip`. You do not need `asmgz.h` in your program, because your
program uses only the asmzip API. The state types are opaque; see the
[Documentation](documentation.md) for the API details.

## 3. Build asmzip

On Linux and macOS:

```sh
cd asmzip
./build.sh                          # host target
./build.sh --target linux-x86_64
./build.sh --target linux-i686
./build.sh --target linux-arm64
./build.sh --target macos-arm64
./build.sh --target ios-arm64
./build.sh --target android-arm64
./build.sh --clean                  # remove outputs for the target
```

Notes:

- `ios-arm64` needs the Xcode iPhoneOS SDK.
- `android-arm64` uses `cc` from Termux or the Android NDK. Set
  `ANDROID_TRIPLE` when you call the NDK `clang` directly.

On Windows, run `build.bat` from a developer command prompt. The script finds
MSVC, LLVM, or MinGW for you:

```bat
build.bat --target win32
build.bat --target win64
build.bat --target winarm64
build.bat --target=NAME --toolchain=msvc
build.bat --target=NAME --toolchain=llvm
build.bat --target=NAME --toolchain=mingw
```

Use `build.bat --config` to see the tools and outputs the script selected.
The `winarm64` target needs MSVC `armasm64.exe`.

The asmzip build finds asmgz in `../asmgz/build/<target>/`. If asmgz is in
another folder, set `ASMGZ_LIB` to the asmgz library file or its folder.

Outputs go to `build/<target>/`:

| Platform / toolchain | asmzip output |
|---|---|
| Linux, macOS, iOS, Android | `libasmzip.a` |
| Windows, MSVC | `libasmzip.lib` |
| Windows, clang-cl (LLVM) | `libasmzip.lib` |
| Windows, clang (LLVM) and MinGW | `libasmzip.a` |

The single library contains the asmzip objects, the asmgz objects, and two
optional helper objects:

- `asmzip_file` object file contains `asmzip_entry_fread`;
- `asmzip_filew` object file contains `asmzip_entry_fwrite`.

## 4. Link your program

Your compiler needs one include folder: `asmzip/src` for `asmzip.h`.

Link the asmzip library. On some linkers, static libraries must come after
the code that uses them.

Linux and macOS, to build app.c :

```sh
cc -O2 -std=c11 -Isrc app.c build/macos-arm64/libasmzip.a -o app
```

Windows with MSVC:

```bat
cl /nologo /O2 /std:c11 /Isrc app.c ^
   build\win64\libasmzip.lib kernel32.lib /Fe:app.exe
```

On Windows, link `kernel32.lib` too.

## 5. How the API works

Every function returns an `int` status:

- `0` (`ASMZIP_OK`) means success;
- `1` (`ASMZIP_DONE`) means the current entry has no more data;
- a negative value is an error.

Check the result after each call. If a call fails, stop and report the code.
See [documentation.md](documentation.md) for the full error table.

The state memory is opaque. `asmzip.h` does not define the state types. Get
the size with `asmzip_writer_size()` or `asmzip_reader_size()`, then allocate
that many bytes with `malloc` or with a static buffer.

State sizes are large. For example, the writer keeps a name arena and a table
for 65,535 entries, so it is several megabytes. Do not put the state on the
stack. A state object can only handle one operation at a time. Use one state
per concurrent stream.

The `asmzip_io` callbacks:

```c
typedef struct asmzip_io {
    void *ctx;
    int64_t (*read_at)(void *ctx, uint64_t offset, void *buf, size_t n);
    int64_t (*write)(void *ctx, const void *buf, size_t n);
    int (*seek_write)(void *ctx, uint64_t offset);
    uint64_t (*size)(void *ctx);
} asmzip_io;
```

- `write` writes `n` bytes at the current position and returns `n`, or a
  negative value on error.
- `seek_write` moves the output position to an absolute offset. If it is
  `NULL`, the writer does not patch local headers and uses data descriptors.
  This works with streams that cannot seek back.
- `read_at` reads up to `n` bytes at an absolute offset. It returns the byte
  count, `0` at end of file, or a negative value on error.
- `size` returns the total input size. The reader needs it. The writer does
  not use it.

Set the callbacks you need and leave the others `NULL`. Keep the `ctx` data
alive while you use the stream.

## 6. Write your first archive

This complete program writes `example.zip` with one folder and one file. Put
it in `hello_zip.c`.

```c
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include "asmzip.h"

typedef struct {
    FILE *f;
} file_ctx;

static int64_t write_cb(void *ctx, const void *buf, size_t n) {
    FILE *f = ((file_ctx *)ctx)->f;
    if (fwrite(buf, 1, n, f) != n) return -1;
    return (int64_t)n;
}

static int seek_cb(void *ctx, uint64_t off) {
    FILE *f = ((file_ctx *)ctx)->f;
    /* Use _fseeki64/fseeko if offsets can pass 2 GiB. */
    return fseek(f, (long)off, SEEK_SET) == 0 ? 0 : -1;
}

/* Opaque state memory: allocate it with the size function. */
static void *w;

int main(void) {
    w = malloc(asmzip_writer_size());
    if (!w) {
        fprintf(stderr, "out of memory\n");
        return 1;
    }

    FILE *f = fopen("example.zip", "wb");
    if (!f) {
        perror("example.zip");
        return 1;
    }

    file_ctx fc = { f };
    asmzip_io io;
    memset(&io, 0, sizeof io);
    io.ctx = &fc;
    io.write = write_cb;
    io.seek_write = seek_cb;

    /* NULL options: DEFLATE, level 9, ZIP64 auto. */
    int r = asmzip_writer_init(w, &io, NULL);
    if (r) {
        fprintf(stderr, "writer_init: %d\n", r);
        fclose(f);
        return 1;
    }

    /* A folder entry. The name ends with '/'. */
    r = asmzip_entry_begin(w, "dir/", 4, NULL);
    if (r == 0) r = asmzip_entry_end(w);

    /* A file entry. The name length must be the real byte count. */
    if (r == 0) r = asmzip_entry_begin(w, "dir/hello.txt", 13, NULL);
    const char *msg = "Hello from asmzip!\n";
    if (r == 0) r = asmzip_entry_write(w, msg, strlen(msg));
    if (r == 0) r = asmzip_entry_end(w);

    /* Write the central directory. The name has an underscore. */
    if (r == 0) r = asmzip_writer_done(w);

    if (r) {
        fprintf(stderr, "archive failed: %d\n", r);
        fclose(f);
        return 1;
    }
    fclose(f);
    return 0;
}
```

Build it (replace paths for your target):

```sh
cc -O2 -std=c11 -Isrc hello_zip.c \
   build/macos-arm64/libasmzip.a -o hello_zip
./hello_zip
unzip -l example.zip
```

You should see `dir/` and `dir/hello.txt` in the list.

### Writer options

To change the defaults, fill an `asmzip_writer_opts` struct:

```c
asmzip_writer_opts wo;
memset(wo, 0, sizeof wo);
wo.struct_size = sizeof wo;              /* required */
wo.default_method = ASMZIP_METHOD_DEFLATE;
wo.level = 6;                            /* 0 means 9; else 1..9 */
wo.zip64 = ASMZIP_ZIP64_AUTO;
int r = asmzip_writer_init(w, &io, wo);
```

Pass `wo` instead of `NULL`. Always set `struct_size` to the size of the
struct.

Use `ASMZIP_METHOD_STORE` (0) if you want no compression. Some data, such as
already compressed images, gets bigger when compressed. Store those entries.

### Per-entry options

To choose a method or level for one entry, fill an `asmzip_entry_opts`
struct:

```c
asmzip_entry_opts eo;
memset(&eo, 0, sizeof eo);
eo.struct_size = sizeof eo;
eo.flags = ASMZIP_ENTRY_STORE;           /* force stored data */
int r = asmzip_entry_begin(w, "logo.png", 8, &eo);
```

`method = 0` and `level = 0` use the writer defaults. Set `method` to
`ASMZIP_METHOD_DEFLATE` (8) to force DEFLATE for one entry. A name that ends with
`/` makes a folder entry. `ASMZIP_ENTRY_DIR` is accepted only for such a
name.

### Entry names

The writer copies each name into its own buffer. Names must be safe:

- use UTF-8;
- use relative paths with `/` as the separator;
- do not start with `/`;
- do not use `..`, `.`, drive letters, or backslashes;
- do not use empty parts such as `a//b`;
- do not use colons, Windows invalid characters `" < > | ? *`, parts ending in
  a dot or space, or Windows reserved names such as `CON`, `NUL`, `COM1`, or
  `LPT9.txt`;

The writer rejects bad names and symlink entries with `ASMZIP_ERR_PATH` or
`ASMZIP_ERR_SYMLINK`.

Limits for the writer:

- at most 65,535 entries;
- at most 4,096 bytes per name;
- at most 262,144 bytes for all names together.

The name buffer is shared by all entries, so many long names can hit the
limit earlier than 65,535 entries.

## 7. Read an archive

This complete program lists all entries in an archive and writes the data of
each non-folder entry to standard output. Put it in `list_zip.c`.

```c
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include "asmzip.h"

typedef struct {
    FILE *f;
} file_ctx;

static int64_t read_at_cb(void *ctx, uint64_t off, void *buf, size_t n) {
    FILE *f = ((file_ctx *)ctx)->f;
    /* Use _fseeki64/fseeko if offsets can pass 2 GiB. */
    if (fseek(f, (long)off, SEEK_SET) != 0) return -1;
    return (int64_t)fread(buf, 1, n, f);
}

static uint64_t size_cb(void *ctx) {
    FILE *f = ((file_ctx *)ctx)->f;
    if (fseek(f, 0, SEEK_END) != 0) return 0;
    long n = ftell(f);
    return n < 0 ? 0 : (uint64_t)n;
}

/* Opaque state memory: allocate it with the size function. */
static void *r;

int main(int argc, char **argv) {
    if (argc != 2) {
        fprintf(stderr, "usage: %s archive.zip\n", argv[0]);
        return 2;
    }

    r = malloc(asmzip_reader_size());
    if (!r) {
        fprintf(stderr, "out of memory\n");
        return 1;
    }

    FILE *f = fopen(argv[1], "rb");
    if (!f) {
        perror(argv[1]);
        return 1;
    }

    file_ctx fc = { f };
    asmzip_io io;
    memset(&io, 0, sizeof io);
    io.ctx = &fc;
    io.read_at = read_at_cb;
    io.size = size_cb;

    /* NULL limits: use the defaults. */
    int res = asmzip_reader_init(r, &io, NULL);
    if (res) {
        fprintf(stderr, "reader_init: %d\n", res);
        fclose(f);
        return 1;
    }

    uint64_t count = asmzip_reader_count(r);
    printf("%llu entries\n", (unsigned long long)count);

    for (uint64_t i = 0; i < count; i++) {
        asmzip_entry_info info;
        res = asmzip_reader_entry(r, i, &info);
        if (res) {
            fprintf(stderr, "entry %llu: %d\n", (unsigned long long)i, res);
            fclose(f);
            return 1;
        }

        printf("%.*s  method=%u  size=%llu%c\n",
               (int)info.name_len, info.name, (unsigned)info.method,
               (unsigned long long)info.uncomp_size,
               info.is_dir ? '/' : ' ');
        if (info.is_dir) continue;

        res = asmzip_entry_open(r, i);
        if (res) {
            fprintf(stderr, "open %llu: %d\n", (unsigned long long)i, res);
            fclose(f);
            return 1;
        }

        char buf[4096];
        size_t got;
        for (;;) {
            res = asmzip_entry_read(r, buf, sizeof buf, &got);
            if (res < 0) {
                fprintf(stderr, "read %llu: %d\n",
                        (unsigned long long)i, res);
                fclose(f);
                return 1;
            }
            if (got) fwrite(buf, 1, got, stdout);
            if (res == ASMZIP_DONE) break;
        }

        res = asmzip_entry_close(r);
        if (res) {
            fprintf(stderr, "close %llu: %d\n", (unsigned long long)i, res);
            fclose(f);
            return 1;
        }
    }

    fclose(f);
    return 0;
}
```

Build it the same way as the write program, then run:

```sh
./list_zip example.zip
```

Things to know about the reader:

- `asmzip_reader_entry` returns a pointer to the name in the reader state.
  The name is not NUL terminated, and the pointer is valid only until the
  next reader call. Copy it if you need to keep it.
- `asmzip_entry_read` returns `0` while data may remain. At the end it returns
  `ASMZIP_DONE`. The last call can return `ASMZIP_DONE` and still put bytes in
  `got`. Always use the bytes in `got` before you stop. Always check for
  negative errors too.
- The reader checks the CRC-32 and sizes as you read. A corrupt file returns
  `ASMZIP_ERR_CRC`, `ASMZIP_ERR_SIZE`, or `ASMZIP_ERR_DEFLATE`.

Read the [Documentation](documentation.md) for all options, limits, and
security checks.

## 8. Extract files and add files from disk

The reader and writer never touch the file system. The library includes two
helpers that do a single file operation for you. They are in the same
`libasmzip` library.

### Extract one entry to a file

```c
int r = asmzip_entry_fread(r, 0, "out/hello.txt");
if (r) fprintf(stderr, "extract failed: %d\n", r);
```

- `index` is the entry number from `0` to `asmzip_reader_count() - 1`.
- Create the parent folder yourself. The helper does not create folders.
- Do not use it for folder entries. It returns `ASMZIP_ERR_ARG`.
- It checks the entry before it touches the file system.
- It does not follow symlinks in a parent folder or at the output path. A
  symlink returns `ASMZIP_ERR_SYMLINK`.
- It writes a temporary file and replaces the output only when extraction
  succeeds. A pre-existing file is preserved when extraction fails.
- It opens the output file and closes the entry when done.

A full extractor that creates folders is in
[`examples/unzip.c`](../examples/unzip.c).

### Add one file from disk

```c
int r = asmzip_entry_fwrite(w, "photo.jpg", "images/photo.jpg", 16, NULL);
if (r) fprintf(stderr, "add failed: %d\n", r);
```

- Call it after `asmzip_writer_init` and before `asmzip_writer_done`.
- The file must be a regular file. Folders and special files fail with
  `ASMZIP_ERR_ARG`.
- The helper opens the entry, copies the data, and ends the entry for you.
- It sets the DOS time and attributes from the source file when `opts` is
  `NULL`.
- It does not create the entry name folder `images/` in the archive. Add a
  folder entry first if you want one.

A full archiver that adds files from the command line is in
[`examples/zip.c`](../examples/zip.c).

## 9. Limits and ZIP64

The reader checks limits before and during extraction. A zero field means
"use the default":

| Field | Default |
|---|---:|
| `max_entries` | 1,000,000 |
| `max_name_len` | 4,096 |
| `max_entry_size` | 1 GiB |
| `max_total_size` | 4 GiB |
| `max_ratio` | 1,000 |
| `max_extra_len` | 65,535 |

To read a larger archive, pass your own limits to `asmzip_reader_init`:

```c
asmzip_limits lim;
memset(&lim, 0, sizeof lim);
lim.max_entry_size = 16ull << 30;   /* 16 GiB */
lim.max_total_size = 64ull << 30;   /* 64 GiB */
int r = asmzip_reader_init(r, &io, &lim);
```

The ratio check stops simple zip bombs. It runs when the uncompressed size is
above 1 MiB and the compressed size is above 0.

ZIP64 options for the writer:

- `ASMZIP_ZIP64_AUTO` is the default. Entry fields stay 32-bit. A value that
  does not fit returns `ASMZIP_ERR_LIMIT`. End records use ZIP64 when needed.
- `ASMZIP_ZIP64_ALWAYS` writes ZIP64 fields for every entry. Use it for
  entries larger than 4 GiB.
- `ASMZIP_ZIP64_NEVER` turns ZIP64 off. Anything that needs it fails.

The reader accepts normal and ZIP64 archives without extra settings.

The default limits protect against accidents and simple attacks. They do not
replace checks in your own program. Read the
[Documentation](documentation.md#security-and-limits) for the full list.

## 10. Run the tests

On Linux and macOS, the test script builds the sibling asmgz and asmzip
folders, then runs the tests:

```sh
./tests/test.sh                              # all tests
./tests/test.sh --skip-size --skip-zip64     # fast unit tests
./tests/test.sh --fuzz                       # also run the reader fuzzer
./tests/test.sh --fuzz 10000
```

On Windows:

```bat
tests\test.bat --target win64 --toolchain msvc
tests\test.bat --skip-size --skip-zip64
```

Notes:

- The tests need `zip`, `unzip`, and `python3` on Linux and macOS.
- The large ZIP64 test needs 7-Zip and about 9 GiB of free disk space. The
  script downloads 7-Zip if it is missing. Set `SEVENZ` to use an existing
  copy.
- The scripts build the sibling `asmgz` folder first. To use an asmgz library
  from another folder, set `ASMGZ_LIB`:

```sh
export ASMGZ_LIB=/path/to/libasmgz.a
```

- The CI workflow in [`.github/workflows/ci.yml`](../.github/workflows/ci.yml)
  builds and runs the unit tests for each target.

## 11. Common problems

**`asmzip.h: No such file or directory`**

Add `-I/path/to/asmzip/src` to your compiler command.

**`asmgz library not found`**

Build asmgz before asmzip. Put it in the sibling `asmgz` folder, or set
`ASMGZ_LIB` to `libasmgz.a` or `libasmgz.lib`.

**The program crashes or gives strange errors**

The state memory is probably on the stack and too large. Allocate it with
`malloc(asmzip_writer_size())` or `malloc(asmzip_reader_size())`, or use a
static buffer of that size.

**`ASMZIP_ERR_ARG` from `asmzip_writer_init`**

Check `opts->struct_size`. It must equal `sizeof(asmzip_writer_opts)`.

**`ASMZIP_ERR_STATE`**

You called a function in the wrong order. For example, you called
`asmzip_entry_write` before `asmzip_entry_begin`, or you called
`asmzip_entry_fwrite` after `asmzip_writer_done`.

**`ASMZIP_ERR_IO`**

A callback returned a negative value or the wrong byte count. Check that
`write` returns `n` after a full write, and that `read_at` returns the real
byte count.

**`ASMZIP_ERR_LIMIT`**

The archive is above a reader limit, or the writer needs ZIP64. Set a larger
`asmzip_limits` value for reading. Set `ASMZIP_ZIP64_ALWAYS` for writing
large entries.

**`ASMZIP_ERR_PATH`**

The entry name is unsafe or invalid. Use a relative UTF-8 name with forward
slashes and no `..` parts.

## Next steps

- Read [documentation.md](documentation.md) for the full API details.
- Read [`examples/zip.c`](../examples/zip.c) and
  [`examples/unzip.c`](../examples/unzip.c) for complete tools.
- Read `src/asmzip.h` for all constants, structs, and function names.
