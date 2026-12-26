#!/bin/sh
# asmzip test runner
# Copyright (c) 2027 Tine Samir
# MIT License
#
# Runs the unit tests, the size comparison test, and the large ZIP64 test for
# the host target. Use --skip-size or --skip-zip64 to skip the slow tests.
set -eu

case "$(uname -s 2>/dev/null || true)" in
MINGW*|MSYS*|CYGWIN*)
    exec cmd //c "tests\\test.bat" "$@"
    ;;
esac

TESTS_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
. "$TESTS_DIR/common.sh"
cd "$ROOT"

FUZZ=0
SKIP_SIZE=0
SKIP_ZIP64=0

usage() {
    cat <<'EOF'
usage: ./tests/test.sh [options]

Options:
  --fuzz [N]      also build and run the reader fuzz harness (default 100000)
  --skip-size     skip tests/test_size_compare.sh
  --skip-zip64    skip tests/test_zip64_large.sh
  --help, -h      print this help

Environment:
  CC              override the C compiler
  ASMGZ_LIB       path or folder of libasmgz.a (default: ../asmgz/build/<target>/)
  SEVENZ          existing 7-Zip binary (downloaded if missing)
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
    --fuzz)
        FUZZ=100000
        if [ $# -ge 2 ] && [ "${2#-}" = "$2" ]; then
            FUZZ=$2
            shift
        fi
        shift
        ;;
    --skip-size) SKIP_SIZE=1; shift ;;
    --skip-zip64) SKIP_ZIP64=1; shift ;;
    --help|-h) usage; exit 0 ;;
    *) die "unknown argument: $1 (see --help)" ;;
    esac
done

case "$FUZZ" in
''|*[!0-9]*) die "--fuzz needs a number" ;;
esac

detect_host_target
build_libs

OUT="$ROOT/build/$TARGET"
WORK="$OUT/test"
BIN="$OUT/test_asmzip"
rm -rf "$WORK"
mkdir -p "$WORK"

say "== unit tests ($TARGET) =="
"$CC" ${CFLAGS:-} $TARGET_FLAGS -Wall -Wextra -I"$ROOT/src" \
    -o "$BIN" "$ROOT/tests/test_asmzip.c" "$ASMZIP_LIB"
(cd "$WORK" && "$BIN")

say "== example unzip validation =="
EX_BIN="$OUT/unzip_example"
"$CC" ${CFLAGS:-} $TARGET_FLAGS -Wall -Wextra -I"$ROOT/src" \
    -o "$EX_BIN" "$ROOT/examples/unzip.c" "$ASMZIP_LIB"
EX_WORK="$OUT/example_test"
rm -rf "$EX_WORK"
mkdir -p "$EX_WORK/dest"
(
    cd "$EX_WORK/dest"
    python3 -c "import zipfile; z=zipfile.ZipFile('../evil.zip','w'); z.writestr('../evil_dir/x.txt','X'); z.close()"
    if "$EX_BIN" ../evil.zip >/dev/null 2>&1; then
        echo "example accepted an unsafe entry" >&2
        exit 1
    fi
    [ ! -e "$EX_WORK/evil_dir" ]
    python3 -c "import zipfile; z=zipfile.ZipFile('../good.zip','w'); z.writestr('sub/ok.txt','OK'); z.close()"
    "$EX_BIN" ../good.zip >/dev/null
    [ "$(cat sub/ok.txt)" = "OK" ]
)

if [ "$FUZZ" -gt 0 ]; then
    say "== fuzz ($FUZZ iterations) =="
    FUZZ_BIN="$OUT/fuzz_reader"
    "$CC" ${CFLAGS:-} $TARGET_FLAGS -O2 -Wall -Wextra -I"$ROOT/src" \
        -o "$FUZZ_BIN" "$ROOT/tests/fuzz_reader.c" "$ASMZIP_LIB"
    (cd "$WORK" && "$FUZZ_BIN" "$FUZZ")
fi

if [ "$SKIP_SIZE" -eq 0 ]; then
    say ""
    say "== size comparison =="
    "$ROOT/tests/test_size_compare.sh"
fi

if [ "$SKIP_ZIP64" -eq 0 ]; then
    say ""
    say "== large ZIP64 =="
    "$ROOT/tests/test_zip64_large.sh"
fi

say ""
say "all selected tests passed"
