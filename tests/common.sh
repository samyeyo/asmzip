#!/bin/sh
# asmzip test helpers (sourced by tests/*.sh)
# Copyright (c) 2027 Tine Samir
# MIT License

COMMON_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$COMMON_DIR/.." && pwd)

die() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

say() {
    printf '%s\n' "$*"
}

file_size() {
    LC_ALL=C wc -c < "$1" | tr -d '[:space:]'
}

detect_host_target() {
    UNAME_S=$(uname -s 2>/dev/null || echo unknown)
    MACHINE=$(uname -m 2>/dev/null || echo unknown)
    CC=${CC:-cc}
    TARGET=
    TARGET_FLAGS=
    OS_LABEL=

    case "$UNAME_S:$MACHINE" in
    Darwin:arm64)
        OS_LABEL=macos
        TARGET=macos-arm64
        TARGET_FLAGS="-target ${MACOS_TRIPLE:-arm64-apple-macos11}"
        ;;
    Linux:x86_64|Linux:amd64)
        OS_LABEL=linux
        TARGET=linux-x86_64
        ;;
    Linux:i386|Linux:i486|Linux:i586|Linux:i686)
        OS_LABEL=linux
        TARGET=linux-i686
        TARGET_FLAGS="-m32"
        ;;
    Linux:aarch64|Linux:arm64)
        if [ "$(uname -o 2>/dev/null || true)" = Android ]; then
            OS_LABEL=android
            TARGET=android-arm64
        else
            OS_LABEL=linux
            TARGET=linux-arm64
        fi
        ;;
    *)
        die "no host test target for $UNAME_S $MACHINE (use tests/test.bat on Windows)"
        ;;
    esac

    command -v "$CC" >/dev/null 2>&1 || die "C compiler not found: $CC"
    command -v ar >/dev/null 2>&1 || die "ar not found"
}

build_libs() {
    if [ -z "${ASMGZ_LIB:-}" ] && [ -f "$ROOT/../asmgz/build.sh" ]; then
        (cd "$ROOT/../asmgz" && ./build.sh --target="$TARGET" >/dev/null) \
            || die "failed to build asmgz for $TARGET"
    fi
    "$ROOT/build.sh" --target="$TARGET" >/dev/null \
        || die "failed to build asmzip for $TARGET"
    ASMZIP_LIB=$ROOT/build/$TARGET/libasmzip.a
    [ -f "$ASMZIP_LIB" ] || die "missing $ASMZIP_LIB"
}

download_file() {
    url=$1
    dest=$2
    mkdir -p "$(dirname "$dest")"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL -o "$dest.tmp" "$url" && mv "$dest.tmp" "$dest"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$dest.tmp" "$url" && mv "$dest.tmp" "$dest"
    else
        rm -f "$dest.tmp"
        die "curl or wget is needed to download $url"
    fi
}

find_7zip() {
    SEVENZ=${SEVENZ:-}
    if [ -n "$SEVENZ" ]; then
        [ -x "$SEVENZ" ] || die "7-Zip is not executable: $SEVENZ"
        return 0
    fi

    for c in 7zz 7z 7za; do
        if command -v "$c" >/dev/null 2>&1; then
            SEVENZ=$(command -v "$c")
            return 0
        fi
    done

    version=26.06
    case "$OS_LABEL:$MACHINE" in
    macos:arm64|macos:x86_64) pkg="7z2606-mac.tar.xz" ;;
    linux:x86_64|linux:amd64) pkg="7z2606-linux-x64.tar.xz" ;;
    linux:i386|linux:i486|linux:i586|linux:i686) pkg="7z2606-linux-x86.tar.xz" ;;
    linux:aarch64|linux:arm64|android:aarch64|android:arm64) pkg="7z2606-linux-arm64.tar.xz" ;;
    *) die "no 7-Zip download for $OS_LABEL $MACHINE (set SEVENZ=/path/to/7zz)" ;;
    esac

    dir="$ROOT/build/tools/7zip-$version-$pkg"
    bin="$dir/7zz"
    if [ ! -x "$bin" ]; then
        arc="$ROOT/build/tools/$pkg"
        if [ ! -s "$arc" ]; then
            say "download 7-Zip $version ($pkg)"
            download_file "https://github.com/ip7z/7zip/releases/download/$version/$pkg" "$arc" \
                || die "7-Zip download failed: $pkg"
        fi
        rm -rf "$dir"
        mkdir -p "$dir"
        if ! tar -xf "$arc" -C "$dir" 2>/dev/null; then
            if command -v xz >/dev/null 2>&1 && xz -dc "$arc" | tar -xf - -C "$dir"; then
                :
            else
                die "could not extract $arc"
            fi
        fi
        [ -f "$dir/7zz" ] || die "7-Zip archive did not contain 7zz"
        chmod +x "$dir/7zz"
    fi
    SEVENZ=$bin
}
