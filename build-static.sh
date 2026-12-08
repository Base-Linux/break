#!/usr/bin/env bash
#
# Build a fully static, library-independent break binary with musl.
#
#   ./build-static.sh
#
# The result is written to ./break-static. It has no runtime shared
# library dependencies (not even libc), so it can be copied to a broken system
# and run there.
#
# All dependencies are built into a private prefix under
# ${STATIC_BUILD_DIR:-$TMPDIR/break-static-build}; the host system is never
# modified. Re-running the script reuses finished dependencies.
#
#   FORCE=1 ./build-static.sh   # rebuild dependencies too
#   STATIC_BUILD_DIR=/path ./build-static.sh
#
# Requirements: gcc, make, perl, pkg-config, meson, ninja, curl, bsdtar
# (or tar with zstd support) and pacman. If the host has no musl toolchain,
# the musl and kernel-headers-musl packages are downloaded and unpacked into
# the private prefix instead of being installed.
#
# Translations are disabled in this build: musl does not provide libintl.
# The normal break package keeps translations.

set -euo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
WORK=${STATIC_BUILD_DIR:-"${TMPDIR:-/tmp}/break-static-build"}
SRC=$WORK/src
DL=$WORK/dl
PREFIX=$WORK/prefix
TOOL=$WORK/toolchain
BUILD=$WORK/build-break
OUT=$ROOT/break-static
JOBS=${JOBS:-$(nproc)}

ZLIB_VER=1.4
ZSTD_VER=1.6.0
XZ_VER=5.8.5
BZIP2_VER=1.0.8
OPENSSL_VER=4.1.1
LIBARCHIVE_VER=3.8.11
CURL_VER=8.23.0
GPGERROR_VER=1.61
LIBASSUAN_VER=3.0.0
GPGME_VER=2.3.1

msg() { printf '==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

have() { [[ -f "$PREFIX/lib/$1" ]]; }

download() {
    local url=$1 file=$DL/${1##*/}
    [[ -f $file ]] || curl -fsSL --retry 2 -o "$file" "$url"
    printf '%s\n' "$file"
}

unpack() {
    local name=$1 url=$2 file
    file=$(download "$url")
    rm -rf "$SRC/$name"
    bsdtar -xf "$file" -C "$SRC"
}

setup_toolchain() {
    mkdir -p "$TOOL"
    if [[ -x $TOOL/musl-gcc-static && -f $TOOL/musl-gcc.specs && ${FORCE:-0} != 1 ]]; then
        return
    fi

    local specs
    if command -v musl-gcc >/dev/null 2>&1 &&
        [[ -f /usr/lib/musl/lib/musl-gcc.specs && -d /usr/lib/musl/include/linux ]]; then
        msg "Using the installed musl toolchain"
        specs=/usr/lib/musl/lib/musl-gcc.specs
    else
        msg "Fetching musl and kernel-headers-musl"
        local musl_root=$WORK/musl-root url file
        mkdir -p "$musl_root" "$DL"
        while IFS= read -r url; do
            [[ -n $url ]] || continue
            file=$(download "$url")
            bsdtar -xpf "$file" -C "$musl_root"
        done < <(pacman -Sp musl kernel-headers-musl)

        specs=$musl_root/usr/lib/musl/lib/musl-gcc.specs
        [[ -f $specs ]] || die "musl-gcc.specs not found in the musl package"
        cp "$specs" "$TOOL/musl-gcc.specs"
        sed -i "s#/usr/lib/musl#$musl_root/usr/lib/musl#g" "$TOOL/musl-gcc.specs"
        specs=$TOOL/musl-gcc.specs
    fi

    local extra=
    if (( $(gcc -dumpversion | cut -d. -f1) >= 16 )); then
        extra=-fno-link-libatomic
    fi

    {
        printf '#!/bin/sh\n'
        printf 'exec gcc %s -static "$@" -specs "%s"\n' "$extra" "$specs"
    } > "$TOOL/musl-gcc-static"
    chmod +x "$TOOL/musl-gcc-static"
}

build_zlib() {
    if have libz.a; then return 0; fi
    msg "Building zlib $ZLIB_VER"
    unpack "zlib-$ZLIB_VER" "https://zlib.net/zlib-$ZLIB_VER.tar.gz"
    (
        cd "$SRC/zlib-$ZLIB_VER"
        ./configure --prefix="$PREFIX" --static >/dev/null
        make -j"$JOBS" libz.a >/dev/null
        make install >/dev/null
    )
}

build_zstd() {
    if have libzstd.a; then return 0; fi
    msg "Building zstd $ZSTD_VER"
    unpack "zstd-$ZSTD_VER" "https://github.com/facebook/zstd/releases/download/v$ZSTD_VER/zstd-$ZSTD_VER.tar.zst"
    (
        cd "$SRC/zstd-$ZSTD_VER/lib"
        make -j"$JOBS" libzstd.a CC="$CC" CFLAGS="$CFLAGS" >/dev/null
        make PREFIX="$PREFIX" install-static install-includes install-pc >/dev/null
    )
}

build_xz() {
    if have liblzma.a; then return 0; fi
    msg "Building xz $XZ_VER"
    unpack "xz-$XZ_VER" "https://github.com/tukaani-project/xz/releases/download/v$XZ_VER/xz-$XZ_VER.tar.xz"
    (
        cd "$SRC/xz-$XZ_VER"
        ./configure --prefix="$PREFIX" --disable-shared --enable-static \
            --disable-xz --disable-xzdec --disable-lzmadec --disable-lzmainfo \
            --disable-scripts --disable-doc --disable-nls >/dev/null
        make -j"$JOBS" -C src/liblzma >/dev/null
        make -C src/liblzma install >/dev/null
    )
}

build_bzip2() {
    if have libbz2.a; then return 0; fi
    msg "Building bzip2 $BZIP2_VER"
    unpack "bzip2-$BZIP2_VER" "https://sourceware.org/pub/bzip2/bzip2-$BZIP2_VER.tar.gz"
    (
        cd "$SRC/bzip2-$BZIP2_VER"
        sed -i "s|^CC=gcc|CC=$CC|" Makefile
        make -j"$JOBS" libbz2.a >/dev/null
        install -Dm644 bzlib.h "$PREFIX/include/bzlib.h"
        install -Dm644 libbz2.a "$PREFIX/lib/libbz2.a"
    )
    cat > "$PREFIX/lib/pkgconfig/bzip2.pc" <<EOF
prefix=$PREFIX
exec_prefix=\${prefix}
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: bzip2
Description: bzip2 compression library
Version: $BZIP2_VER
Libs: -L\${libdir} -lbz2
Cflags: -I\${includedir}
EOF
}

build_openssl() {
    if have libssl.a && have libcrypto.a; then return 0; fi
    msg "Building OpenSSL $OPENSSL_VER"
    unpack "openssl-$OPENSSL_VER" "https://github.com/openssl/openssl/releases/download/openssl-$OPENSSL_VER/openssl-$OPENSSL_VER.tar.gz"
    (
        cd "$SRC/openssl-$OPENSSL_VER"
        ./Configure --prefix="$PREFIX" --openssldir=/etc/ssl --libdir=lib \
            no-shared no-tests no-ssl3-method linux-x86_64 \
            -Wa,--noexecstack >/dev/null
        make -j"$JOBS" build_libs >/dev/null
        make install_dev >/dev/null
    )
}

build_libarchive() {
    if have libarchive.a; then return 0; fi
    msg "Building libarchive $LIBARCHIVE_VER"
    unpack "libarchive-$LIBARCHIVE_VER" "https://github.com/libarchive/libarchive/releases/download/v$LIBARCHIVE_VER/libarchive-$LIBARCHIVE_VER.tar.xz"
    (
        cd "$SRC/libarchive-$LIBARCHIVE_VER"
        ./configure --prefix="$PREFIX" --disable-shared --enable-static \
            --disable-xattr --disable-acl --without-lz4 --without-openssl \
            --without-xml2 --without-expat --without-nettle \
            --disable-bsdtar --disable-bsdcat --disable-bsdcpio --disable-bsdunzip \
            >/dev/null
        make -j"$JOBS" >/dev/null
        make install >/dev/null
    )
}

build_curl() {
    if have libcurl.a; then return 0; fi
    msg "Building curl $CURL_VER"
    unpack "curl-$CURL_VER" "https://curl.se/download/curl-$CURL_VER.tar.gz"
    (
        cd "$SRC/curl-$CURL_VER"
        ./configure --prefix="$PREFIX" --disable-shared --enable-static \
            --with-ca-bundle=/etc/ssl/certs/ca-certificates.crt \
            --with-openssl="$PREFIX" --with-zlib="$PREFIX" \
            --without-libpsl --without-libidn2 --without-nghttp2 \
            --without-ngtcp2 --without-nghttp3 --without-libssh2 \
            --without-brotli --without-zstd \
            --disable-ldap --disable-ldaps --disable-rtsp --disable-dict \
            --disable-telnet --disable-tftp --disable-pop3 --disable-imap \
            --disable-smb --disable-smtp --disable-gopher --disable-mqtt \
            --disable-manual --disable-libcurl-option --enable-ipv6 \
            --enable-threaded-resolver >/dev/null
        make -j"$JOBS" -C lib >/dev/null
        make install-pkgconfigDATA >/dev/null
        make -C lib install >/dev/null
        make -C include install >/dev/null
    )
}

build_gpg_error() {
    if have libgpg-error.a; then return 0; fi
    msg "Building libgpg-error $GPGERROR_VER"
    unpack "libgpg-error-$GPGERROR_VER" "https://gnupg.org/ftp/gcrypt/libgpg-error/libgpg-error-$GPGERROR_VER.tar.bz2"
    (
        cd "$SRC/libgpg-error-$GPGERROR_VER"
        ./configure --prefix="$PREFIX" --disable-shared --enable-static \
            --disable-nls --disable-doc >/dev/null
        make -j"$JOBS" >/dev/null
        make install >/dev/null
    )
}

build_libassuan() {
    if have libassuan.a; then return 0; fi
    msg "Building libassuan $LIBASSUAN_VER"
    unpack "libassuan-$LIBASSUAN_VER" "https://gnupg.org/ftp/gcrypt/libassuan/libassuan-$LIBASSUAN_VER.tar.bz2"
    (
        cd "$SRC/libassuan-$LIBASSUAN_VER"
        ./configure --prefix="$PREFIX" --disable-shared --enable-static \
            --disable-nls --disable-doc >/dev/null
        make -j"$JOBS" >/dev/null
        make install >/dev/null
    )
}

build_gpgme() {
    if have libgpgme.a; then return 0; fi
    msg "Building gpgme $GPGME_VER"
    unpack "gpgme-$GPGME_VER" "https://gnupg.org/ftp/gcrypt/gpgme/gpgme-$GPGME_VER.tar.bz2"
    (
        cd "$SRC/gpgme-$GPGME_VER"
        ./configure --prefix="$PREFIX" --disable-shared --enable-static \
            --disable-languages --disable-fd-passing --disable-gpgsm-test \
            --disable-nls --disable-doc >/dev/null
        make -j"$JOBS" >/dev/null
        make install >/dev/null
    )
}

main() {
    command -v meson >/dev/null || die "meson is required"
    command -v ninja >/dev/null || die "ninja is required"
    command -v pkg-config >/dev/null || die "pkg-config is required"
    command -v bsdtar >/dev/null || die "bsdtar is required"

    if [[ ${FORCE:-0} = 1 ]]; then
        rm -rf "$PREFIX" "$TOOL" "$SRC" "$DL"
    fi
    mkdir -p "$SRC" "$DL" "$PREFIX/lib/pkgconfig" "$PREFIX/include"

    setup_toolchain

    export CC="$TOOL/musl-gcc-static"
    export CFLAGS="-O2 -D_LARGEFILE64_SOURCE"
    export CPPFLAGS="-I$PREFIX/include"
    export LDFLAGS="-static -L$PREFIX/lib"
    export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig"
    export PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig"
    export PATH="$PREFIX/bin:$PATH"

    build_zlib
    build_zstd
    build_xz
    build_bzip2
    build_openssl
    build_libarchive
    build_curl
    build_gpg_error
    build_libassuan
    build_gpgme

    msg "Configuring break"
    rm -rf "$BUILD"
    meson setup "$BUILD" "$ROOT" \
        --prefix=/usr --buildtype=plain --default-library=static \
        -Dbuildstatic=true -Ddoc=disabled -Di18n=false \
        -Dfile-seccomp=disabled -Dcrypto=openssl \
        -Dscriptlet-shell=/bin/sh -Dldconfig=/sbin/ldconfig \
        >/dev/null
    meson compile -C "$BUILD" >/dev/null

    install -Dm755 "$BUILD/break" "$OUT"
    command -v strip >/dev/null && strip --strip-all "$OUT" || true

    if readelf -d "$OUT" 2>/dev/null | grep -q '(NEEDED)'; then
        die "$OUT still has dynamic library dependencies"
    fi

    msg "Static binary: $OUT"
    file "$OUT"
}

main "$@"
