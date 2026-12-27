<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="doc/asmzip-dark.jpeg">
  <source media="(prefers-color-scheme: light)" srcset="doc/asmzip-light.jpeg">
  <img alt="asmzip logo" src="doc/asmzip-light.jpeg" width="300">
</picture>

Tiny pure-assembly ZIP archive library

<p align="center">
<img src="https://img.shields.io/badge/Linux-FCC624?style=flat&logo=linux&logoColor=black" alt="Linux">
<img src="https://img.shields.io/badge/macOS-3A3A3C?style=flat&logo=apple&logoColor=white" alt="macOS">
<img src="https://img.shields.io/badge/iOS-AF52DE?style=flat&logo=apple&logoColor=white" alt="iOS">
<img src="https://img.shields.io/badge/Android-3DDC84?style=flat&logo=android&logoColor=white" alt="Android">
<img src="https://img.shields.io/badge/Windows-0078D6?style=flat&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCIgZmlsbD0iI2ZmZiI%2BPHBhdGggZD0iTTAgMy41IDEwLjUgMnY5LjVIMHpNMTIgMS44IDI0IDB2MTEuNUgxMnpNMCAxM2gxMC41djkuNUwwIDIxek0xMiAxM2gxMnYxMS41TDEyIDIyLjd6Ii8%2BPC9zdmc%2B&logoColor=white" alt="Windows">
<img src="https://img.shields.io/badge/x86--64-0071C5?style=flat&logo=intel&logoColor=white" alt="x86-64">
<img src="https://img.shields.io/badge/x86--32-0071C5?style=flat&logo=intel&logoColor=white" alt="x86 32-bit">
<img src="https://img.shields.io/badge/ARM64-0091BD?style=flat&logo=arm&logoColor=white" alt="ARM64">
</p>
<p align="center">
<img src="https://img.shields.io/badge/license-MIT-4CAF50?style=flat&logo=opensourceinitiative&logoColor=white" alt="License: MIT">
<a href="https://ko-fi.com/samirtine"><img src="https://img.shields.io/badge/Ko--fi-Support%20me-FF5E5B?style=flat&logo=kofi&logoColor=white" alt="Ko-fi"></a>
</p>

</div>

asmzip is a small ZIP archive library written in assembly. It reads and writes stored and DEFLATE entries.
It works on Linux x86-64, i686, and ARM64; macOS, iOS, and Android ARM64; and Windows x86, x64, and ARM64.

## Features

- Written fully in assembly. It has no C library calls, no heap, and no global state.
- Based on the tiny but fast [asmgz](https://github.com/samyeyo/asmgz) library
- Reads and writes stored and DEFLATE entries, directories, UTF-8 names, and ZIP64 archives.
- Checks names, paths, sizes, CRC-32, offsets, and overlaps before use.
- Small code size. The asmzip code and the asmgz code are in one static library.

## Benchmarks

Measured on macOS ARM64 with `tests/test_size_compare.sh`.
The test uses `canada.json` (2,251,051 bytes) at default compression levels.
Times are the mean of 20 runs.
The C programs use `-Oz` size optimization when the compiler supports it, else `-Os`.
On macOS, the linker also uses `-Wl,-bind_at_load`, `-Wl,-dead_strip`, and moves read-only data to `__DATA_CONST`.

| Library | Zip (ms) | Unzip (ms) | Archive (bytes) | Ratio | Zip + Unzip (bytes) |
|---|---:|---:|---:|---:|---:|
| asmzip | 38.84 | 8.26 | 626,764 | 3.5x | **69,752** |
| miniz | 93.78 | 12.46 | **598,856** | **3.7x** | 87,280 |
| miniz+kubazip | 93.61 | 12.50 | 598,948 | **3.7x** | 106,216 |
| zlib+minizip | 72.24 | 8.05 | 599,706 | **3.7x** | 104,216 |
| zlib-ng+minizip | **30.97** | **6.01** | 619,871 | 3.6x | 170,072 |

## Documentation

- [Tutorial](doc/tutorial.md): build, write, read, file helpers, and tests.
- [Documentation](doc/documentation.md): I/O callbacks, options, error codes, ZIP64, and limits.

## License

MIT [LICENSE](LICENSE)

Copyright (c) 2027 Tine Samir
