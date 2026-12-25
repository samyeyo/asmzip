#!/bin/sh
# asmzip size comparison test
#
# Builds the same simple zip/unzip examples with:
#   - asmzip (examples/zip.c and examples/unzip.c)
#   - miniz 3.1.2 alone (mz_zip_* API)
#   - miniz + kubazip (kuba--/zip bundles miniz)
#   - zlib 1.3.1 + minizip (zlib has no ZIP archive API itself)
#   - zlib-ng 2.3.3 + minizip (zlib-compatible build; minizip from zlib 1.3.1)
# Checks that each pair round-trips files, measures zip/unzip time, archive
# size and ratio with canada.json, then prints executable sizes.
# All C code uses the same size flags, so unused functions (for example the
# miniz PNG functions) are dropped by the linker.
#
# Needs: a C compiler, curl or wget, tar, unzip, and network access for the
# first run. make is needed for the zlib-ng comparison.
#
# Environment:
#   ASMZIP_SIZE_WORK   work directory (default: build/<target>/size-compare)
#   ASMZIP_SPEED_REPS  timed runs per library (default: 10)
#   CC                 C compiler (default: cc)
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$SCRIPT_DIR/common.sh"
cd "$ROOT"

while [ $# -gt 0 ]; do
    case "$1" in
    --help|-h)
        sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'
        exit 0
        ;;
    *) die "unknown argument: $1 (see --help)" ;;
    esac
done

detect_host_target
build_libs

for c in tar unzip; do
    command -v "$c" >/dev/null 2>&1 || die "missing tool: $c"
done

WORK=${ASMZIP_SIZE_WORK:-$ROOT/build/$TARGET/size-compare}
case $WORK in
/*) ;;
*) WORK="$(pwd)/$WORK" ;;
esac
SRC="$WORK/src"
OUT="$WORK/out"
mkdir -p "$SRC"
rm -rf "$OUT"
mkdir -p "$OUT"

MINIZ_URL=https://github.com/richgel999/miniz/releases/download/3.1.2/miniz-3.1.2.zip
KUBAZIP_URL=https://github.com/kuba--/zip/archive/de93e26c61d9899e6c415264122fabcb7aefb160.tar.gz
ZLIB_URL=https://github.com/madler/zlib/archive/refs/tags/v1.3.1.tar.gz
ZLIB_NG_URL=https://github.com/zlib-ng/zlib-ng/archive/refs/tags/2.3.3.tar.gz
CANADA_URL=https://raw.githubusercontent.com/serde-rs/json-benchmark/17b13dd2d7a5e5fdd5594e847077932f955b5e2b/data/canada.json
CANADA_SIZE=2251051

# Smallest-executable flags, the same for every target.
# Use -Oz (clang) when available, else -Os.
SIZE_OPT=-Os
if printf 'int x;\n' | "$CC" $TARGET_FLAGS -Oz -x c -c -o /dev/null - 2>/dev/null; then
    SIZE_OPT=-Oz
fi
SIZE_CFLAGS="$SIZE_OPT -ffunction-sections -fdata-sections -fno-asynchronous-unwind-tables -fno-unwind-tables -fno-ident -fno-stack-protector -fmerge-all-constants"
case "$OS_LABEL" in
macos)
    SIZE_LDFLAGS="-Wl,-dead_strip -Wl,-x -Wl,-bind_at_load -Wl,-rename_section,__TEXT,__const,__DATA_CONST,__const -Wl,-rename_section,__TEXT,__cstring,__DATA_CONST,__cstring"
    ;;
*)
    SIZE_LDFLAGS="-Wl,--gc-sections -Wl,--build-id=none -Wl,--as-needed -Wl,-z,noseparate-code -Wl,--no-eh-frame-hdr -s"
    ;;
esac
WARN="-Wall -Wextra"

say "== target: $TARGET (CC=$CC) =="
say "== sources =="
fetch() {
    url=$1
    dest=$2
    if [ ! -s "$dest" ]; then
        say "download $dest"
        download_file "$url" "$dest" || { rm -f "$dest.tmp"; die "download failed: $url"; }
    fi
}

fetch "$MINIZ_URL" "$SRC/miniz-3.1.2.zip"
if [ ! -f "$SRC/miniz-3.1.2/miniz.c" ]; then
    mkdir -p "$SRC/miniz-3.1.2"
    unzip -q -o "$SRC/miniz-3.1.2.zip" -d "$SRC/miniz-3.1.2"
fi
fetch "$KUBAZIP_URL" "$SRC/kubazip.tar.gz"
if [ ! -f "$SRC/kubazip/src/zip.c" ]; then
    mkdir -p "$SRC/kubazip"
    tar xzf "$SRC/kubazip.tar.gz" -C "$SRC/kubazip" --strip-components=1
fi
fetch "$ZLIB_URL" "$SRC/zlib-1.3.1.tar.gz"
if [ ! -f "$SRC/zlib-1.3.1/zlib.h" ]; then
    mkdir -p "$SRC/zlib-1.3.1"
    tar xzf "$SRC/zlib-1.3.1.tar.gz" -C "$SRC/zlib-1.3.1" --strip-components=1
fi
fetch "$ZLIB_NG_URL" "$SRC/zlib-ng-2.3.3.tar.gz"
if [ ! -f "$SRC/zlib-ng-2.3.3/configure" ]; then
    mkdir -p "$SRC/zlib-ng-2.3.3"
    tar xzf "$SRC/zlib-ng-2.3.3.tar.gz" -C "$SRC/zlib-ng-2.3.3" --strip-components=1
fi
fetch "$CANADA_URL" "$SRC/canada.json"
[ "$(file_size "$SRC/canada.json")" = "$CANADA_SIZE" ] || die "canada.json size"

compile_obj() {
    obj=$1
    src=$2
    shift 2
    "$CC" ${CFLAGS:-} $TARGET_FLAGS $SIZE_CFLAGS "$@" -c -o "$obj" "$src"
}

link_exe() {
    out=$1
    shift
    "$CC" ${CFLAGS:-} $TARGET_FLAGS $SIZE_CFLAGS "$@" $SIZE_LDFLAGS -o "$out"
}

say "== build (CFLAGS: $SIZE_CFLAGS) =="
LIB="$ASMZIP_LIB"

# asmzip
link_exe "$OUT/asmzip_zip" $WARN -I"$ROOT/src" \
    examples/zip.c "$LIB"
link_exe "$OUT/asmzip_unzip" $WARN -I"$ROOT/src" \
    examples/unzip.c "$LIB"

# miniz alone (release 3.1.2, mz_zip_* API)
compile_obj "$OUT/miniz.o" "$SRC/miniz-3.1.2/miniz.c" -I"$SRC/miniz-3.1.2"
link_exe "$OUT/miniz_zip" $WARN -I"$SRC/miniz-3.1.2" \
    tests/size_compare/miniz_zip.c "$OUT/miniz.o"
link_exe "$OUT/miniz_unzip" $WARN -I"$SRC/miniz-3.1.2" \
    tests/size_compare/miniz_unzip.c "$OUT/miniz.o"

# miniz + kubazip (kubazip bundles miniz in src/miniz.h)
# Force unistd.h for ftruncate/symlink/unlink declarations.
compile_obj "$OUT/kubazip.o" "$SRC/kubazip/src/zip.c" \
    -include unistd.h -I"$SRC/kubazip/src"
link_exe "$OUT/kubazip_zip" $WARN -I"$SRC/kubazip/src" \
    tests/size_compare/kubazip_zip.c "$OUT/kubazip.o"
link_exe "$OUT/kubazip_unzip" $WARN -I"$SRC/kubazip/src" \
    tests/size_compare/kubazip_unzip.c "$OUT/kubazip.o"

# zlib + minizip (compile zlib directly, so no configure/make is needed)
ZLIB_SRCS="adler32 compress crc32 deflate gzclose gzlib gzread gzwrite infback inffast inflate inftrees trees uncompr zutil"
ZLIB_OBJS=
for f in $ZLIB_SRCS; do
    compile_obj "$OUT/zlib_$f.o" "$SRC/zlib-1.3.1/$f.c" -DHAVE_UNISTD_H -I"$SRC/zlib-1.3.1"
    ZLIB_OBJS="$ZLIB_OBJS $OUT/zlib_$f.o"
done
ar rcs "$OUT/libz.a" $ZLIB_OBJS

MZ=zlib-1.3.1/contrib/minizip
build_minizip() {
    prefix=$1
    inc1=$2
    inc2=$3
    libz=$4
    for f in zip unzip ioapi; do
        compile_obj "$OUT/${prefix}_$f.o" "$SRC/$MZ/$f.c" "$inc1" "$inc2"
    done
    link_exe "$OUT/${prefix}_zip" $WARN "$inc1" "$inc2" \
        tests/size_compare/minizip_zip.c "$OUT/${prefix}_zip.o" "$OUT/${prefix}_ioapi.o" "$libz"
    link_exe "$OUT/${prefix}_unzip" $WARN "$inc1" "$inc2" \
        tests/size_compare/minizip_unzip.c "$OUT/${prefix}_unzip.o" "$OUT/${prefix}_ioapi.o" "$libz"
}

build_minizip minizip "-I$SRC/zlib-1.3.1" "-I$SRC/$MZ" "$OUT/libz.a"

LIBS="asmzip miniz kubazip minizip"
if command -v make >/dev/null 2>&1; then
    # zlib-ng + minizip (zlib-compat library; minizip from zlib 1.3.1)
    make -C "$SRC/zlib-ng-2.3.3" -s distclean >/dev/null 2>&1 || true
    (cd "$SRC/zlib-ng-2.3.3" && CC="$CC" CFLAGS="$TARGET_FLAGS $SIZE_CFLAGS" \
        ./configure --static --zlib-compat >/dev/null)
    make -C "$SRC/zlib-ng-2.3.3" -s libz.a >/dev/null
    build_minizip zlibng "-I$SRC/zlib-ng-2.3.3" "-I$SRC/$MZ" "$SRC/zlib-ng-2.3.3/libz.a"
    LIBS="$LIBS zlibng"
else
    say "make not found; skip zlib-ng+minizip"
fi

# Portable timer for the speed test.
"$CC" ${CFLAGS:-} $TARGET_FLAGS -O2 -Wall -Wextra \
    -o "$OUT/timer" tests/size_compare/timer.c

lib_name() {
    case $1 in
    asmzip) printf 'asmzip' ;;
    miniz) printf 'miniz' ;;
    kubazip) printf 'miniz+kubazip' ;;
    minizip) printf 'zlib+minizip' ;;
    zlibng) printf 'zlib-ng+minizip' ;;
    esac
}

say "== round trip checks =="
for lib in $LIBS; do
    RT="$WORK/rt/$lib"
    rm -rf "$RT"
    mkdir -p "$RT/in" "$RT/out"
    printf 'hello size compare\n' > "$RT/in/a.txt"
    head -c 65536 /dev/urandom > "$RT/in/b.bin"
    (cd "$RT/in" && "$OUT/${lib}_zip" "$RT/t.zip" a.txt b.bin) \
        || die "$lib zip failed"
    (cd "$RT/out" && "$OUT/${lib}_unzip" "$RT/t.zip") >/dev/null \
        || die "$lib unzip failed"
    cmp "$RT/in/a.txt" "$RT/out/a.txt" || die "$lib a.txt mismatch"
    cmp "$RT/in/b.bin" "$RT/out/b.bin" || die "$lib b.bin mismatch"
    unzip -tq "$RT/t.zip" >/dev/null || die "$lib archive failed unzip -t"
    rm -rf "$RT"
done
say "all ${LIBS} zip/unzip pairs round-trip and pass unzip -t"

say ""
say "== canada.json speed test (default compression levels, ms per run) =="
SPEED_REPS=${ASMZIP_SPEED_REPS:-10}
case $SPEED_REPS in
''|*[!0-9]*|0) die "ASMZIP_SPEED_REPS must be a positive number" ;;
esac
SP="$WORK/speed"
rm -rf "$SP"
mkdir -p "$SP/in" "$SP/out"
cp "$SRC/canada.json" "$SP/in/canada.json"
printf '%-15s %12s %12s %12s %10s\n' library "zip ms" "unzip ms" "archive B" "ratio"
for lib in $LIBS; do
    name=$(lib_name "$lib")
    rm -f "$SP/t.zip" "$SP/out/canada.json"
    zip_ms=$("$OUT/timer" "$SPEED_REPS" "$SP/in" \
        "$OUT/${lib}_zip" "$SP/t.zip" "$SP/in/canada.json")
    unzip_ms=$("$OUT/timer" "$SPEED_REPS" "$SP/out" \
        "$OUT/${lib}_unzip" "$SP/t.zip")
    cmp "$SP/in/canada.json" "$SP/out/canada.json" || die "$lib speed content mismatch"
    asize=$(file_size "$SP/t.zip")
    rx10=$(( CANADA_SIZE * 10 / asize ))
    ratio=$(printf '%d.%dx' "$((rx10 / 10))" "$((rx10 % 10))")
    printf '%-15s %12s %12s %12s %10s\n' "$name" "$zip_ms" "$unzip_ms" "$asize" "$ratio"
done
rm -rf "$SP"

say ""
say "== executable sizes (bytes, smallest flags, stripped) =="
printf '%-15s %12s %12s %12s\n' library zip unzip total
for lib in $LIBS; do
    name=$(lib_name "$lib")
    zs=$(file_size "$OUT/${lib}_zip")
    us=$(file_size "$OUT/${lib}_unzip")
    printf '%-15s %12s %12s %12s\n' "$name" "$zs" "$us" "$((zs + us))"
done
say ""
say "binaries are in $OUT"
say "PASS: size comparison done"
