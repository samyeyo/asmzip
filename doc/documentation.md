# Documentation

This document is the API reference for asmzip. For build steps and complete
programs, see the [Tutorial](tutorial.md).

asmzip is a small ZIP archive library written in assembly. It reads and writes
stored and DEFLATE entries, folders, UTF-8 names, and ZIP64 archives. It has
no C library calls, no heap, and no global state.

Your program gives asmzip two things:

- memory for the stream state;
- an `asmzip_io` struct with callbacks that read and write bytes.

The library includes the [asmgz](../asmgz) DEFLATE and CRC-32 code. Link one
library and include one header:

```sh
cc -O2 -std=c11 -Isrc app.c build/macos-arm64/libasmzip.a -o app
```

On Windows, link `kernel32.lib` too.

## Library and header

The static library contains these object files:

- `asmzip_util`: shared helpers, UTF-8 and path checks.
- `asmzip_writer`: writer functions.
- `asmzip_reader`: reader functions.
- `asmzip_file`: `asmzip_entry_fread`.
- `asmzip_filew`: `asmzip_entry_fwrite`.
- `crc`, `deflate`, `inflate`, `tables`: the asmgz code for DEFLATE
  and CRC-32.

All asmzip functions and types are in `asmzip.h`. Your program needs only
`asmzip.h` and `libasmzip`; it does not need `asmgz.h` or the asmgz library.
However, you must build asmgz before asmzip. The asmzip build copies the
compiled asmgz objects into `libasmzip`. See the [Tutorial](tutorial.md) for
the build steps. To call the asmgz API directly from your code, include
`asmgz.h` from the asmgz project. See the [asmgz README](../asmgz/README.md).

### State memory

The writer and reader state types are opaque. `asmzip.h` does not define them.
The API passes state memory as `void *`. Get the size of the memory with:

```c
size_t asmzip_writer_size(void);
size_t asmzip_reader_size(void);
```

Allocate that many bytes with `malloc` or a static buffer. The state is
several megabytes, so do not put it on the stack. `malloc` memory is
correctly aligned. The init functions clear the state and set defaults.

### Calling rules

- All functions return an `int` status. `0` (`ASMZIP_OK`) is success, `1`
  (`ASMZIP_DONE`) is the end of the entry data, and negative values are
  errors.
- Check the result after each call. If a call fails, stop the operation and
  report the code. See [Return values](#return-values).
- A state object handles one operation at a time. Use one state object for
  each stream you use at the same time. The library has no shared state.
- The `asmzip_io` struct and its `ctx` data must stay alive while the stream
  uses them.

## I/O callbacks

```c
typedef struct asmzip_io {
    void *ctx;
    int64_t (*read_at)(void *ctx, uint64_t offset, void *buf, size_t n);
    int64_t (*write)(void *ctx, const void *buf, size_t n);
    int (*seek_write)(void *ctx, uint64_t offset);
    uint64_t (*size)(void *ctx);
} asmzip_io;
```

| Field | Used by | Meaning |
|---|---|---|
| `ctx` | both | Your data pointer. It is passed to all callbacks. |
| `write` | writer | Write `n` bytes at the current position. Return `n`, or a negative value on error. Required. |
| `seek_write` | writer | Move the output position to an absolute offset. Return 0, or a negative value on error. Optional. |
| `read_at` | reader | Read up to `n` bytes at an absolute offset. Return the count (0 at end of file), or a negative value on error. Required. |
| `size` | reader | Return the total input size in bytes. Required by the reader. |

Callback rules:

- `write` must write all `n` bytes or fail. A short write is an I/O error.
  Keep count of the current position in your `ctx`.
- The writer starts at output position 0. If you write to a file, open it for
  writing and truncate it first.
- `read_at` can return fewer bytes than requested. Return 0 only at end of
  file.
- Each side ignores the callbacks it does not use. After you clear the struct,
  leave the unused fields as `NULL`.

If `seek_write` is set, the writer patches each local header when the entry
ends. If `seek_write` is `NULL`, the writer sets the data descriptor flag and
writes the sizes and CRC after the entry data. Use `NULL` for pipes, sockets,
and other forward-only streams.

## Entry names

The writer checks every entry name, and the reader checks a name again before
it opens the entry. A valid name:

- is between 1 and 4,096 bytes long;
- is valid UTF-8;
- is a relative path with `/` as the folder separator;
- has no leading `/`, backslash, or drive letter (`C:...`);
- has no colon `:` (this also blocks Windows alternate data streams such as `file:stream`);
- has no Windows invalid characters `"`, `<`, `>`, `|`, `?`, `*`;
- has no part that ends in `.` or space;
- has no Windows reserved device name (`CON`, `PRN`, `AUX`, `NUL`, `CONIN$`,
  `CONOUT$`, `CLOCK$`, `COM1`-`COM9`, `LPT1`-`LPT9`, case-insensitive, with or
  without an extension, including spaces before the extension);
- has no empty part (`a//b`), `.` part (`a/./b`), or `..` part (`a/../b`);
- has no control characters.

Bad names return `ASMZIP_ERR_PATH`. A name that ends with `/` makes a folder
entry: the writer stores it with no data, and the reader reports it with
`is_dir = 1`.

## Writer

A writer makes one ZIP archive on the output stream. Use the calls in this
order:

```text
asmzip_writer_init
  asmzip_entry_begin -> asmzip_entry_write (0 or more calls) -> asmzip_entry_end
  ... repeat for each entry ...
asmzip_writer_done
```

You can have only one entry open at a time. You cannot add entries after
`asmzip_writer_done`.

If a write, compression, or limit error leaves an entry incomplete, the
writer marks itself as failed. Later calls return the same error.

### asmzip_writer_opts

```c
typedef struct asmzip_writer_opts {
    uint32_t struct_size;
    uint8_t  default_method;
    uint8_t  level;
    uint8_t  zip64;
    uint8_t  reserved;
} asmzip_writer_opts;
```

Set `struct_size` to `sizeof(asmzip_writer_opts)` (8 bytes). A wrong size
returns `ASMZIP_ERR_ARG`.

| Field | Values | Meaning |
|---|---|---|
| `default_method` | `ASMZIP_METHOD_STORE` (0), `ASMZIP_METHOD_DEFLATE` (8) | Method for entries that do not choose one. |
| `level` | `0`, or `1` to `9` | DEFLATE level. `0` means `9`. |
| `zip64` | `ASMZIP_ZIP64_AUTO` (0), `ASMZIP_ZIP64_ALWAYS` (1), `ASMZIP_ZIP64_NEVER` (2) | ZIP64 policy. See [ZIP64](#zip64). |
| `reserved` | 0 | Leave as 0. |

Defaults depend on the `opts` argument to `asmzip_writer_init`:

- `NULL`: DEFLATE, level 9, and `ASMZIP_ZIP64_AUTO`.
- A non-`NULL` struct controls all fields. A zeroed struct has
  `default_method = 0` (STORE). Clear the struct and set the fields you want.

### asmzip_entry_opts

```c
typedef struct asmzip_entry_opts {
    uint32_t struct_size;
    uint8_t  method;
    uint8_t  level;
    uint16_t reserved;
    uint32_t dos_time;
    uint32_t dos_date;
    uint32_t external_attr;
    uint32_t flags;
} asmzip_entry_opts;
```

Set `struct_size` to `sizeof(asmzip_entry_opts)` (24 bytes). A wrong size
returns `ASMZIP_ERR_ARG`.

| Field | Values | Meaning |
|---|---|---|
| `method` | `0`, `ASMZIP_METHOD_DEFLATE` (8) | `0` uses the writer default method. `8` selects DEFLATE. |
| `level` | `0`, or `1` to `9` | `0` uses the writer level. Else this entry uses `1` to `9`. |
| `dos_time`, `dos_date` | DOS time and date | Entry timestamp. If `dos_date` is `0`, the writer uses `0x21` (1980-01-01). |
| `external_attr` | ZIP external attributes | Mode and attributes. If `0`, the writer sets a file (`0x81A40000`) or folder (`0x41ED0010`) default. |
| `flags` | `0`, `ASMZIP_ENTRY_DIR` (1), `ASMZIP_ENTRY_STORE` (2) | Entry flags. Other bits return `ASMZIP_ERR_ARG`. |
| `reserved` | 0 | Leave as 0. |

Entry rules:

- Folder entries use STORE and must not get data. `ASMZIP_ENTRY_DIR` is valid
  only when the name ends with `/`.
- `ASMZIP_ENTRY_STORE` forces stored data for this entry, even if the writer
  default is DEFLATE.
- A `method` other than `0` or `8`, or a `level` above `9`, returns
  `ASMZIP_ERR_ARG`.
- If `external_attr` marks a Unix symlink (`S_IFLNK` in the mode bits), the
  writer returns `ASMZIP_ERR_SYMLINK`.

### Writer functions

#### `int asmzip_writer_init(void *mem, const asmzip_io *io, const asmzip_writer_opts *opts)`

Prepare a writer state for one archive. `mem` is state memory, allocated by
you. `io` must stay alive while you use the writer; `io->write` is required.
`opts` is optional.

Returns `0` on success, or `ASMZIP_ERR_ARG` for a bad pointer, a missing
`write` callback, or bad options.

#### `int asmzip_entry_begin(void *mem, const char *name, size_t name_len, const asmzip_entry_opts *opts)`

Start a new entry. The writer writes the local header.

- `name` is the entry name in bytes. `name_len` is its byte count. The name
  does not need a NUL terminator. See [Entry names](#entry-names).
- `opts` is optional. Pass `NULL` for the writer defaults.
- Call `asmzip_entry_end` before you begin the next entry.

Returns `0` on success, or a negative error code:

- `ASMZIP_ERR_ARG`: bad pointer, empty name, no current state, or bad options.
- `ASMZIP_ERR_PATH`: unsafe or invalid name.
- `ASMZIP_ERR_SYMLINK`: the external attributes mark a symlink.
- `ASMZIP_ERR_LIMIT`: a writer limit is full, or a value needs ZIP64 while
  ZIP64 is off or in auto mode.
- `ASMZIP_ERR_STATE`: an entry is already open, or the archive is done.
- `ASMZIP_ERR_IO`: the output callback failed.
- The saved error from an earlier failed writer call.

#### `int asmzip_entry_write(void *mem, const void *data, size_t len)`

Write uncompressed data to the open entry. Call it zero or more times. asmzip
compresses or stores the bytes, updates the CRC-32, and counts sizes.

- `len = 0` does nothing and returns `0`.
- The writer consumes the bytes before the call returns.
- Folder entries reject data with `ASMZIP_ERR_ARG`.
- Returns `0` on success, `ASMZIP_ERR_STATE` if no entry is open,
  `ASMZIP_ERR_IO` if the output callback failed, or `ASMZIP_ERR_LIMIT` for a
  stored entry that does not fit in a 32-bit size. On an error, the writer
  stays failed and later calls return the same error.

#### `int asmzip_entry_end(void *mem)`

Finish the open entry. The writer flushes the compressed data. Then it
patches the local header when `seek_write` is set, or writes a data descriptor
when `seek_write` is `NULL`.

Call it once for every `asmzip_entry_begin`. Returns `0` on success,
`ASMZIP_ERR_STATE` if no entry is open, `ASMZIP_ERR_IO` if the output
callback failed, or the saved error from an earlier failed call.

#### `int asmzip_writer_done(void *mem)`

Finish the archive. It writes the central directory and the end record, with
a ZIP64 end record when needed.

- No entry may be open.
- After it returns `0`, the archive is complete. Call `asmzip_writer_init`
  again to make another archive.
- If a call returns an error, the output file is incomplete. Delete it if you
  do not want a partial archive.

Returns `0` on success, `ASMZIP_ERR_STATE` if an entry is open or the archive
is already done, `ASMZIP_ERR_IO` if the output callback failed, or the saved
error from an earlier failed call.

### Writer limits

- at most 65,535 entries;
- at most 4,096 bytes per entry name;
- at most 262,144 bytes for all entry names together.

The name buffer is shared by all entries, so many long names can hit the
262,144 byte limit before you reach 65,535 entries. The writer returns
`ASMZIP_ERR_LIMIT` when a limit is full.

## Reader

A reader reads one existing ZIP archive from the input stream. Use the calls
in this order:

```text
asmzip_reader_init
  asmzip_reader_count / asmzip_reader_entry (list entries)
  asmzip_entry_open -> asmzip_entry_read (until ASMZIP_DONE) -> asmzip_entry_close
  ... repeat for each entry you want ...
```

You can list entries while no entry is open. Close the open entry before you
list or open another entry.

### asmzip_entry_info

```c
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
```

| Field | Meaning |
|---|---|
| `name`, `name_len` | Entry name in UTF-8 bytes. It is not NUL terminated. |
| `method` | `ASMZIP_METHOD_STORE` (0) or `ASMZIP_METHOD_DEFLATE` (8). |
| `flags` | ZIP general purpose flags. The UTF-8 flag is bit `0x0800`. |
| `crc32` | CRC-32 of the uncompressed data. |
| `dos_time`, `dos_date` | DOS timestamp fields. |
| `external_attr` | ZIP external attributes. Unix mode bits are in the high 16 bits. |
| `comp_size` | Stored size in bytes. |
| `uncomp_size` | Original size in bytes. |
| `data_offset` | Absolute byte offset of the entry data in the archive. |
| `is_dir` | 1 when the name ends with `/`, else 0. |
| `is_zip64` | 1 when the entry uses ZIP64 extra fields, else 0. |
| `is_symlink` | 1 when `external_attr` marks a Unix symlink, else 0. |
| `reserved` | Internal padding. Ignore it. |

The `name` pointer points into the reader state. It is valid only until the
next reader call. Copy the name if you need it after that.

### Reader functions

#### `int asmzip_reader_init(void *mem, const asmzip_io *io, const asmzip_limits *limits)`

Prepare a reader state and read the archive directory. `mem` is state memory,
allocated by you. `io` must stay alive while you use the reader;
`io->read_at` and `io->size` are required. `limits` is optional; pass `NULL`
for the default limits. See [Reader limits](#reader-limits).

Returns `0` on success. Errors include:

- `ASMZIP_ERR_ARG`: bad pointer or missing callback.
- `ASMZIP_ERR_IO`: `size` or `read_at` failed.
- `ASMZIP_ERR_FORMAT`: missing or broken end record or central directory.
- `ASMZIP_ERR_UNSUPPORTED`: encrypted, multi-disk, patched or masked archive,
  or a method other than stored or DEFLATE.
- `ASMZIP_ERR_LIMIT`: a reader limit is exceeded.
- `ASMZIP_ERR_OFFSET`: a local header offset is outside the file or inside
  the central directory.

#### `uint64_t asmzip_reader_count(void *mem)`

Return the number of entries in the archive. It returns `0` for a `NULL`
pointer. Call it after `asmzip_reader_init` has succeeded.

#### `int asmzip_reader_entry(void *mem, uint64_t index, asmzip_entry_info *out)`

Fill `out` with information for entry `index`. Indexes start at `0`.

- The reader must be idle, else `ASMZIP_ERR_STATE`.
- `index` must be less than `asmzip_reader_count()`, else `ASMZIP_ERR_ARG`.
- This function does not check the entry path or the entry data. An unsafe
  path or a symlink entry is still listed. `asmzip_entry_open` and
  `asmzip_entry_fread` reject those entries later.
- The `name` pointer is valid only until the next call to the reader.

Returns `0` on success, or a negative error code.

#### `int asmzip_entry_open(void *mem, uint64_t index)`

Open entry `index` for reading. The reader must be idle. Before it reads data,
it checks the name, symlink status, data range, overlap, local header, and
the size fields. Returns `0` on success, `ASMZIP_ERR_STATE` if an entry is
already open, or:

- `ASMZIP_ERR_PATH` or `ASMZIP_ERR_SYMLINK` for an unsafe name or a symlink;
- `ASMZIP_ERR_OVERLAP` if the entry data overlaps another entry. The overlap
  table is built once per reader on the first open (O(n log n) time) with a
  fixed table of up to 1,048,576 entries, so later opens are O(1). If a
  custom `max_entries` is above that cap, open returns `ASMZIP_ERR_LIMIT`;
- `ASMZIP_ERR_FORMAT` if the local header does not match the directory
  record, or for a stored entry with unequal sizes;
- `ASMZIP_ERR_OFFSET` if the local header or data is outside the archive or
  overlaps the directory.

Opening a folder entry is allowed. It has no data, so the first read returns
`ASMZIP_DONE`.

#### `int asmzip_entry_read(void *mem, void *buf, size_t cap, size_t *produced)`

Read uncompressed data from the open entry into `buf`, which has room for
`cap` bytes. The function sets `*produced` to the number of bytes it wrote.

- `produced` must not be `NULL`. `cap` must be above `0`.
- An entry must be open, else `ASMZIP_ERR_STATE`.
- Returns `0` (`ASMZIP_OK`) when data was produced and more may remain.
- Returns `1` (`ASMZIP_DONE`) at the end of the entry. The last call can
  return `ASMZIP_DONE` and still produce data. Always use the `*produced`
  bytes before you stop. After the entry is done, more calls return
  `ASMZIP_DONE` with `*produced = 0`.

Errors include `ASMZIP_ERR_CRC` (CRC-32 mismatch), `ASMZIP_ERR_SIZE`
(uncompressed size mismatch), `ASMZIP_ERR_DEFLATE` (bad DEFLATE stream), and
`ASMZIP_ERR_IO` (`read_at` failed). The CRC-32 and size checks run when the
entry ends. A CRC error can appear on the call that returns the last data, or
on the follow-up call.

#### `int asmzip_entry_close(void *mem)`

Close the open entry and make the reader idle again. Call it after
`ASMZIP_DONE`, and also after a read error if you want to continue listing
entries.

Returns `0` on success, `ASMZIP_ERR_STATE` when no entry is open, or
`ASMZIP_ERR_ARG` for a `NULL` pointer.

### Reader limits

The reader takes an optional `asmzip_limits` struct:

```c
typedef struct asmzip_limits {
    uint64_t max_entries;
    uint64_t max_name_len;
    uint64_t max_entry_size;
    uint64_t max_total_size;
    uint64_t max_ratio;
    uint64_t max_extra_len;
} asmzip_limits;
```

A field set to `0` uses the default for that limit. There is no value to turn
a limit off. Set a larger number when you trust the archive.

| Field | Default | Bound |
|---|---:|---|
| `max_entries` | 1,000,000 | Maximum entry count. |
| `max_name_len` | 4,096 | Maximum bytes per name. Values above 65,535 are clamped to 65,535. |
| `max_entry_size` | 1 GiB | Maximum uncompressed size of one entry. |
| `max_total_size` | 4 GiB | Maximum sum of uncompressed sizes in the archive. |
| `max_ratio` | 1,000 | Maximum uncompressed-to-compressed ratio. Checked when the uncompressed size is above 1 MiB and the compressed size is above 0. |
| `max_extra_len` | 65,535 | Maximum extra field length. Values above 65,535 are clamped to 65,535. |

The reader checks these limits while it reads the directory. A value over a
limit returns `ASMZIP_ERR_LIMIT`.

## File helpers

The library includes two optional file helpers. They use Linux, macOS, or
Windows system calls directly, not C library file functions. If you do not
call them, the linker does not pull them in. `asmzip_entry_fread` creates
missing parent folders safely. See
[`examples/unzip.c`](../examples/unzip.c) and
[`examples/zip.c`](../examples/zip.c) for full tools.

### `int asmzip_entry_fread(void *mem, uint64_t index, const char *fs_path)`

Extract entry `index` to the file `fs_path`. `mem` is an initialised reader.

- The reader must be idle (no open entry).
- It validates the entry with `asmzip_entry_open` before it creates any folder
  or touches the file system. If the entry is rejected, the file system is not
  changed.
- Missing parent folders are created one component at a time. Every existing
  parent component must be a real folder. The helper does not follow symlinked
  parent folders (or Windows reparse points). A symlinked parent returns
  `ASMZIP_ERR_SYMLINK`.
- The final path must not be an existing symlink, reparse point, or folder.
  A symlink returns `ASMZIP_ERR_SYMLINK`.
- The helper writes a temporary file in the same folder and replaces
  `fs_path` only after the data, CRC-32, and size are all valid. On any
  rejection or failure, a pre-existing file at `fs_path` is not truncated,
  changed, or removed.
- Folder entries fail with `ASMZIP_ERR_ARG`.
- On success it returns `0`.
- `fs_path` must be a relative path on Windows (no drive letter or leading
  separator). On Unix an absolute path is allowed. Backslashes in `fs_path`
  are converted to `/` before the path check.

Links the file in `asmzip_file.o`.

### `int asmzip_entry_fwrite(void *mem, const char *fs_path, const char *name, size_t name_len, const asmzip_entry_opts *opts)`

Add the regular file `fs_path` to the archive as a new entry named `name`.
`mem` is an initialised writer.

- The writer must be between `asmzip_writer_init` and `asmzip_writer_done`,
  with no open entry, else `ASMZIP_ERR_STATE`.
- The source must be a regular file. Folders and special files fail with
  `ASMZIP_ERR_ARG`.
- `name` and `name_len` are the entry name, with the same rules as
  `asmzip_entry_begin`.
- `opts` is optional. With `NULL`, the helper uses the writer defaults and
  the DOS time and attributes from the source file. With a struct, the helper
  passes it to `asmzip_entry_begin`.
- On a read or write error, the helper marks the writer failed, does not end
  the entry, and returns the error.
- The helper does not add a folder entry for the name.

Links the file in `asmzip_filew.o`.

## Security

The reader rejects broken or unsafe archives before it gives data to your
program. It rejects encrypted, multi-disk, patched, or masked archives,
methods other than stored or DEFLATE, bad headers and offsets, overlapping
entries, stored entries with unequal sizes, unsafe names, symlinks, and
values over the [reader limits](#reader-limits).

Listing with `asmzip_reader_entry` does not check path safety or symlinks. The
reader rejects those entries when you call `asmzip_entry_open` or
`asmzip_entry_fread`. It checks the CRC-32 and sizes during extraction.

The reader never writes files. Only `asmzip_entry_fread` writes one file. It
validates the entry first, creates missing parent folders without following
symlinks or reparse points, rejects a symlink at the output path, and replaces
the target only after a complete successful extraction. A pre-existing target
file stays untouched on any rejection or failure. `examples/unzip.c` calls
`asmzip_entry_fread`, which validates each entry before it creates any folder.
Check final paths in your own code when you extract many entries. The limits
stop accidental damage and simple zip bombs. They do not replace your own
policy checks.

## ZIP64

`zip64` in the writer options selects the policy:

- `ASMZIP_ZIP64_AUTO` (the default) uses 32-bit entry fields. A value that
  does not fit returns `ASMZIP_ERR_LIMIT`. The end record and central
  directory use ZIP64 when the directory offset or size is above 32 bits, or
  when the entry count is 65,535 or more.
- `ASMZIP_ZIP64_ALWAYS` gives every entry a ZIP64 extra field and writes
  version 45. Use it to write entries or offsets above 4 GiB.
- `ASMZIP_ZIP64_NEVER` turns ZIP64 off. Anything that needs it returns
  `ASMZIP_ERR_LIMIT`.

The reader accepts ZIP64 extra fields, end records, and locators in all
cases. `asmzip_entry_info` always reports 64-bit sizes, and `is_zip64` tells
you if the entry uses ZIP64 fields.

## Return values

All functions return `0` on success. A read at the end of an entry returns
`ASMZIP_DONE` (1). Errors are negative:

| Code | Value | Meaning |
|---|---:|---|
| `ASMZIP_ERR_ARG` | -1 | Bad argument, bad pointer, bad options, or index out of range. |
| `ASMZIP_ERR_IO` | -2 | An I/O callback failed. |
| `ASMZIP_ERR_FORMAT` | -3 | Malformed ZIP data or local header mismatch. |
| `ASMZIP_ERR_UNSUPPORTED` | -4 | Unsupported ZIP feature: encryption, multi-disk, patched or masked data, or another method. |
| `ASMZIP_ERR_CRC` | -5 | CRC-32 mismatch. |
| `ASMZIP_ERR_SIZE` | -6 | Uncompressed size mismatch. |
| `ASMZIP_ERR_LIMIT` | -7 | A size, count, name, ratio, extra field, or ZIP64 limit was exceeded. |
| `ASMZIP_ERR_PATH` | -8 | Unsafe or invalid entry path. |
| `ASMZIP_ERR_SYMLINK` | -9 | Symlink entry, symlink external attributes, or symlink output target. |
| `ASMZIP_ERR_OVERLAP` | -10 | Entry data overlaps another entry. |
| `ASMZIP_ERR_OFFSET` | -11 | A local header offset is outside its valid range. |
| `ASMZIP_ERR_STATE` | -12 | Call in the wrong order, or an entry is open when it must not be. |
| `ASMZIP_ERR_DEFLATE` | -13 | Bad DEFLATE stream. |

## Examples and tests

- [`examples/zip.c`](../examples/zip.c): make an archive from files on disk.
- [`examples/unzip.c`](../examples/unzip.c): list and extract an archive.
- [`tests/test_asmzip.c`](../tests/test_asmzip.c): unit tests and API usage.
- [`tests/fuzz_reader.c`](../tests/fuzz_reader.c): reader fuzz harness.
- [Tutorial](tutorial.md): build steps and complete starter programs.
