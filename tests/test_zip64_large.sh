#!/bin/sh
# asmzip large ZIP64 test
#
# Checks:
#   1. 7-Zip makes a ZIP64 archive larger than 4 GiB with DEFLATE; asmzip reads it.
#   2. 7-Zip makes a ZIP64 archive with more than 65,535 entries; asmzip reads it.
#   3. asmzip makes ZIP64 archives larger than 4 GiB (header patch and data
#      descriptor modes); asmzip, unzip and 7-Zip read them.
#
# Needs: 7-Zip (7zz, 7z or 7za; set SEVENZ=/path/to/7zz; downloaded if missing),
# unzip (optional), a C compiler, and about 9 GiB of free space in the work
# directory. Large files are removed after each step.
#
# Environment:
#   SEVENZ              7-Zip binary (default: first in PATH, or downloaded)
#   ASMZIP_BIG_WORK     work directory (default: build/<target>/zip64-large)
#   ASMZIP_BIG_MB       uncompressed size of the big entry in MiB (default: 4380)
#   ASMZIP_MANY_ENTRIES entry count for the many-entries archive (default: 66000)
#   ASMZIP_MIN_BYTES    minimum archive size to check (default: 4294967297, > 4 GiB)
#   ASMZIP_SKIP_DISK_CHECK=1  skip the free space check
#   ASMZIP_KEEP=1       keep the work directory
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$SCRIPT_DIR/common.sh"
cd "$ROOT"

while [ $# -gt 0 ]; do
    case "$1" in
    --help|-h)
        sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'
        exit 0
        ;;
    *) die "unknown argument: $1 (see --help)" ;;
    esac
done

detect_host_target
build_libs
find_7zip

WORK=${ASMZIP_BIG_WORK:-$ROOT/build/$TARGET/zip64-large}
case $WORK in
/*) ;;
*) WORK="$(pwd)/$WORK" ;;
esac
BIG_MB=${ASMZIP_BIG_MB:-4380}
MANY=${ASMZIP_MANY_ENTRIES:-66000}
MIN_BYTES=${ASMZIP_MIN_BYTES:-4294967297}
KEEP=${ASMZIP_KEEP:-0}

mkdir -p "$WORK"

TMP_ITEMS="src.bin zip7z_big.zip zip7z_many.zip asmzip_big_patch.zip
asmzip_big_desc.zip many zip64_tool gen.txt out_7z_big.txt out_7z_many.txt
write_patch.txt write_desc.txt out_asm_patch.txt out_asm_desc.txt
unzip_patch.txt unzip_desc.txt 7z_patch.txt 7z_desc.txt"
cleanup() {
    for f in $TMP_ITEMS; do rm -rf "$WORK/$f"; done
}
cleanup
if [ "$KEEP" != "1" ]; then
    trap 'cleanup; rmdir "$WORK" 2>/dev/null || true' EXIT
fi

UNZIP=$(command -v unzip 2>/dev/null || true)

say "7-Zip: $SEVENZ"
"$SEVENZ" i 2>/dev/null | grep -m1 '7-Zip' || true

# Build the test tool against the current library.
TOOL="$WORK/zip64_tool"
"$CC" ${CFLAGS:-} $TARGET_FLAGS -O2 -Wall -Wextra -I"$ROOT/src" \
    -o "$TOOL" "$ROOT/tests/zip64_tool.c" "$ASMZIP_LIB"

if [ "${ASMZIP_SKIP_DISK_CHECK:-0}" != "1" ]; then
    if AVAIL=$(df -Pm "$WORK" 2>/dev/null | awk 'NR==2 {print $4}'); then
        NEED=$((BIG_MB * 2 + 300))
        if [ -n "$AVAIL" ] && [ "$AVAIL" -lt "$NEED" ]; then
            die "not enough free space in $WORK: need ${NEED} MiB, have ${AVAIL} MiB (ASMZIP_BIG_WORK=... to change the directory)"
        fi
    fi
fi

SIZE=$((BIG_MB * 1024 * 1024))

# -----| 1. 7-Zip ZIP64 DEFLATE archive larger than 4 GiB, read by asmzip
say ""
say "== 1. 7-Zip archive > 4 GiB with DEFLATE, read by asmzip =="
"$TOOL" gen "$WORK/src.bin" "$SIZE" > "$WORK/gen.txt"
HASH=$(sed -n 's/^fnv=//p' "$WORK/gen.txt")
[ -n "$HASH" ] || die "gen did not print a hash"
say "source: $SIZE bytes, fnv=$HASH"

(cd "$WORK" && "$SEVENZ" a -tzip -mm=Deflate -mx=1 -bso0 -bsp0 zip7z_big.zip src.bin) \
    || die "7-Zip could not make zip7z_big.zip"
ZSIZE=$(file_size "$WORK/zip7z_big.zip")
say "7-Zip archive: $ZSIZE bytes"
[ "$ZSIZE" -ge "$MIN_BYTES" ] || die "7-Zip archive is too small: $ZSIZE < $MIN_BYTES"
rm -f "$WORK/src.bin"

"$TOOL" asmread "$WORK/zip7z_big.zip" > "$WORK/out_7z_big.txt" \
    || die "asmzip failed to read the 7-Zip big archive"
grep -q '^count=1 ' "$WORK/out_7z_big.txt" || die "expected 1 entry in the 7-Zip big archive"
grep -q '^entry idx=0 .* method=8 .* comp=[0-9]* uncomp='"$SIZE"' ' "$WORK/out_7z_big.txt" \
    || die "7-Zip big entry is not DEFLATE with the expected size"
grep -q '^entry idx=0 .* zip64=1 .* fnv='"$HASH"' ' "$WORK/out_7z_big.txt" \
    || die "7-Zip big entry is not ZIP64 or the data hash mismatches"
grep -q '^summary=ok$' "$WORK/out_7z_big.txt" || die "7-Zip big archive verify failed"
say "asmzip read the 7-Zip DEFLATE ZIP64 archive: size and hash match"
rm -f "$WORK/zip7z_big.zip"

# -----| 2. 7-Zip ZIP64 archive with more than 65,535 entries, read by asmzip
say ""
say "== 2. 7-Zip archive with $MANY entries, read by asmzip =="
"$TOOL" mkmany "$WORK/many" "$MANY" > /dev/null
(cd "$WORK/many" && "$SEVENZ" a -tzip -mx=1 -bso0 -bsp0 "$WORK/zip7z_many.zip" '*.txt') \
    || die "7-Zip could not make zip7z_many.zip"
MZSIZE=$(file_size "$WORK/zip7z_many.zip")
say "7-Zip archive: $MZSIZE bytes, $MANY entries"
rm -rf "$WORK/many"

"$TOOL" asmread "$WORK/zip7z_many.zip" --sample > "$WORK/out_7z_many.txt" \
    || die "asmzip failed to read the 7-Zip many-entries archive"
grep -q '^count='"$MANY"' ' "$WORK/out_7z_many.txt" \
    || die "expected $MANY entries in the 7-Zip many-entries archive"
[ "$(grep -c 'pattern=ok$' "$WORK/out_7z_many.txt")" -eq 3 ] \
    || die "sample entry contents do not match in the many-entries archive"
grep -q '^summary=ok$' "$WORK/out_7z_many.txt" || die "7-Zip many archive verify failed"
say "asmzip read the 7-Zip archive with $MANY entries; sample entries match"
rm -f "$WORK/zip7z_many.zip"

# -----| 3. asmzip ZIP64 archives larger than 4 GiB, read by asmzip, unzip and 7-Zip
say ""
say "== 3. asmzip ZIP64 archives > 4 GiB, read by asmzip, unzip and 7-Zip =="
for mode in patch desc; do
    ZIP="$WORK/asmzip_big_$mode.zip"
    "$TOOL" asmwrite "$ZIP" "$SIZE" "$mode" > "$WORK/write_$mode.txt" \
        || die "asmzip could not write the $mode archive"
    WHASH=$(sed -n 's/^fnv=//p' "$WORK/write_$mode.txt")
    [ "$WHASH" = "$HASH" ] || die "asmzip write hash mismatch ($mode)"
    ASIZE=$(file_size "$ZIP")
    say "asmzip $mode archive: $ASIZE bytes"
    [ "$ASIZE" -ge "$MIN_BYTES" ] || die "asmzip $mode archive is too small: $ASIZE < $MIN_BYTES"

    "$TOOL" asmread "$ZIP" > "$WORK/out_asm_$mode.txt" \
        || die "asmzip failed to read its own $mode archive"
    grep -q '^count=2 ' "$WORK/out_asm_$mode.txt" || die "expected 2 entries ($mode)"
    grep -q '^entry idx=0 name=big.bin method=0 .* comp='"$SIZE"' uncomp='"$SIZE"' .* zip64=1 .* fnv='"$HASH"' ' "$WORK/out_asm_$mode.txt" \
        || die "asmzip $mode big entry mismatch"
    grep -q '^entry idx=1 name=small.txt method=8 ' "$WORK/out_asm_$mode.txt" \
        || die "asmzip $mode small entry is not DEFLATE"
    grep -q '^verify idx=1 small=ok$' "$WORK/out_asm_$mode.txt" \
        || die "asmzip $mode small entry mismatch"
    grep -q '^summary=ok$' "$WORK/out_asm_$mode.txt" || die "asmzip $mode self read failed"

    if [ -n "$UNZIP" ]; then
        "$UNZIP" -tq "$ZIP" > "$WORK/unzip_$mode.txt" 2>&1 \
            || { cat "$WORK/unzip_$mode.txt" >&2; die "unzip rejects the asmzip $mode archive"; }
        grep -q 'No errors detected' "$WORK/unzip_$mode.txt" \
            || { cat "$WORK/unzip_$mode.txt" >&2; die "unzip did not report an OK result ($mode)"; }
        say "unzip -t: $(cat "$WORK/unzip_$mode.txt")"
    else
        say "unzip not found; skip unzip -t"
    fi

    "$SEVENZ" t "$ZIP" > "$WORK/7z_$mode.txt" 2>&1 \
        || { cat "$WORK/7z_$mode.txt" >&2; die "7-Zip rejects the asmzip $mode archive"; }
    grep -q 'Everything is Ok' "$WORK/7z_$mode.txt" \
        || { cat "$WORK/7z_$mode.txt" >&2; die "7-Zip did not report an OK result ($mode)"; }
    say "7-Zip test: Everything is Ok"
    rm -f "$ZIP"
done

say ""
say "PASS: all large ZIP64 checks passed"
