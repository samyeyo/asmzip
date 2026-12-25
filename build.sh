#!/bin/sh
# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$ROOT"

case "$(uname -s 2>/dev/null || true)" in
MINGW*|MSYS*|CYGWIN*)
    if [ -f build.bat ]; then
        exec cmd //c build.bat "$@"
    fi
    ;;
esac

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

AS=${AS:-as}
AR=${AR:-ar}
CC=${CC:-cc}
OBJ_NAMES="asmzip_util asmzip_writer asmzip_reader asmzip_file asmzip_filew"
CLEAN=0
TARGET_ARG=${TARGET:-}

usage() {
    cat <<'EOF'
usage: ./build.sh [options]

Options:
  --target NAME  select target (default: host target)
                 linux-x86_64, linux-i686, linux-arm64, macos-arm64,
                 ios-arm64, android-arm64, win32, win64, winarm64
  --clean        remove build outputs for the selected target
  --help, -h     print this help

Environment:
  AS, AR, CC     override tools
  TARGET         default value for --target
  ASMGZ_LIB      path or folder of libasmgz.a (default: ../asmgz/build/<target>/libasmgz.a)
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
    --target)
        [ $# -ge 2 ] || die "--target needs a value"
        TARGET_ARG=$2
        shift 2
        ;;
    --target=*)
        TARGET_ARG=${1#--target=}
        [ -n "$TARGET_ARG" ] || die "--target needs a value"
        shift
        ;;
    --clean) CLEAN=1; shift ;;
    --help|-h) usage; exit 0 ;;
    *) die "unknown argument: $1 (see --help)" ;;
    esac
done

UNAME_S=$(uname -s 2>/dev/null || echo unknown)
MACHINE=$(uname -m 2>/dev/null || echo unknown)

if [ -z "$TARGET_ARG" ]; then
    case "$UNAME_S" in
    Darwin)
        case "$MACHINE" in
        arm64) TARGET_ARG=macos-arm64 ;;
        *) die "no target for macOS $MACHINE (use --target=NAME)" ;;
        esac
        ;;
    Linux)
        if [ "$(uname -o 2>/dev/null || true)" = Android ]; then
            case "$MACHINE" in
            aarch64|arm64) TARGET_ARG=android-arm64 ;;
            *) die "no target for Android $MACHINE" ;;
            esac
        else
            case "$MACHINE" in
            x86_64|amd64) TARGET_ARG=linux-x86_64 ;;
            i386|i486|i586|i686) TARGET_ARG=linux-i686 ;;
            aarch64|arm64) TARGET_ARG=linux-arm64 ;;
            *) die "no target for Linux $MACHINE (use --target=NAME)" ;;
            esac
        fi
        ;;
    *) die "cannot detect a target for $UNAME_S (use --target=NAME)" ;;
    esac
fi

case "$TARGET_ARG" in
linux-x86_64)
    OUT=build/linux-x86_64
    SRC_DIR=src/x86_64
    USE_AS=1
    USE_CPP=0
    TARGET_FLAGS=
    ;;
linux-i686)
    OUT=build/linux-i686
    SRC_DIR=src/i686
    USE_AS=0
    USE_CPP=0
    if [ "$UNAME_S" = Linux ]; then
        TARGET_FLAGS="-m32"
    elif "$CC" --version 2>/dev/null | grep -qi clang; then
        TARGET_FLAGS="-target ${LINUX_I686_TRIPLE:-i386-linux-gnu}"
    else
        TARGET_FLAGS=
    fi
    ;;
linux-arm64)
    OUT=build/linux-arm64
    SRC_DIR=src/arm64
    USE_AS=0
    USE_CPP=1
    TARGET_FLAGS=
    if [ -n "${LINUX_ARM64_TRIPLE:-}" ]; then
        TARGET_FLAGS="-target $LINUX_ARM64_TRIPLE"
    fi
    ;;
macos-arm64)
    OUT=build/macos-arm64
    SRC_DIR=src/arm64
    USE_AS=0
    USE_CPP=1
    TARGET_FLAGS="-target ${MACOS_TRIPLE:-arm64-apple-macos11}"
    ;;
ios-arm64)
    OUT=build/ios-arm64
    SRC_DIR=src/arm64
    USE_AS=0
    USE_CPP=1
    IOS_SDK_PATH=${IOS_SDK:-}
    if [ -z "$IOS_SDK_PATH" ]; then
        IOS_SDK_PATH=$(xcrun --sdk iphoneos --show-sdk-path 2>/dev/null || true)
    fi
    [ -n "$IOS_SDK_PATH" ] || die "iOS SDK not found (set IOS_SDK to the SDK path)"
    TARGET_FLAGS="-target ${IOS_TRIPLE:-arm64-apple-ios11} -isysroot $IOS_SDK_PATH"
    ;;
android-arm64)
    OUT=build/android-arm64
    SRC_DIR=src/arm64
    USE_AS=0
    USE_CPP=1
    TARGET_FLAGS=
    if [ -n "${ANDROID_TRIPLE:-}" ]; then
        TARGET_FLAGS="-target $ANDROID_TRIPLE"
    fi
    ;;
win32|win64)
    OUT=build/$TARGET_ARG
    SRC_DIR=src/$TARGET_ARG
    USE_AS=0
    USE_CPP=0
    if [ "$CC" = cc ] && ! cc --version 2>/dev/null | grep -qi clang; then
        if command -v clang >/dev/null 2>&1; then
            CC=clang
        fi
    fi
    if "$CC" --version 2>/dev/null | grep -qi clang; then
        if [ "$TARGET_ARG" = win64 ]; then
            TARGET_FLAGS="-target ${WIN64_TRIPLE:-x86_64-w64-windows-gnu}"
        else
            TARGET_FLAGS="-target ${WIN32_TRIPLE:-i686-w64-windows-gnu}"
        fi
    elif "$CC" -dumpmachine 2>/dev/null | grep -qi mingw; then
        TARGET_FLAGS=
    else
        die "$TARGET_ARG needs clang or a MinGW compiler (set CC)"
    fi
    ;;
winarm64)
    die "target winarm64 needs Windows MSVC armasm64 (run build.bat --target winarm64)"
    ;;
*)
    die "unknown target: $TARGET_ARG (use linux-x86_64, linux-i686, linux-arm64, macos-arm64, ios-arm64, android-arm64, win32, win64, or winarm64)"
    ;;
esac

if [ "$CLEAN" -eq 1 ]; then
    rm -rf "$OUT"
    exit 0
fi

ASMGZ_LIB=${ASMGZ_LIB:-}
if [ -z "$ASMGZ_LIB" ]; then
    ASMGZ_LIB="$ROOT/../asmgz/build/$TARGET_ARG/libasmgz.a"
elif [ -d "$ASMGZ_LIB" ]; then
    ASMGZ_LIB="$ASMGZ_LIB/libasmgz.a"
fi
[ -f "$ASMGZ_LIB" ] || die "asmgz library not found: $ASMGZ_LIB (build asmgz first, or set ASMGZ_LIB)"

mkdir -p "$OUT"
OBJECTS=
for name in $OBJ_NAMES; do
    if [ "$USE_AS" -eq 1 ]; then
        ASFLAGS_TARGET=${ASFLAGS:-}
        [ -n "$ASFLAGS_TARGET" ] || ASFLAGS_TARGET="--64 --noexecstack"
        "$AS" $ASFLAGS_TARGET -o "$OUT/$name.o" "$SRC_DIR/$name.s"
    elif [ "$USE_CPP" -eq 1 ]; then
        "$CC" ${CFLAGS:-} -x assembler-with-cpp $TARGET_FLAGS \
            -c "$SRC_DIR/$name.s" -o "$OUT/$name.o"
    else
        "$CC" ${CFLAGS:-} $TARGET_FLAGS \
            -c "$SRC_DIR/$name.s" -o "$OUT/$name.o"
    fi
    OBJECTS="$OBJECTS $OUT/$name.o"
done
rm -f "$OUT/libasmzip.a"
"$AR" rcs "$OUT/libasmzip.a" $OBJECTS
rm -rf "$OUT/merge"
mkdir -p "$OUT/merge"
(cd "$OUT/merge" && "$AR" x "$ASMGZ_LIB")
"$AR" rcs "$OUT/libasmzip.a" "$OUT/merge"/*.o
rm -rf "$OUT/merge"
printf 'built %s/libasmzip.a\n' "$OUT"
