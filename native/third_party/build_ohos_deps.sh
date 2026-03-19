#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────
# build_ohos_deps.sh  –  Cross-compile all tg_owt dependencies for
#                        OpenHarmony aarch64
#
# Usage:  ./build_ohos_deps.sh [all|openssl|opus|vpx|ffmpeg|openh264|jpeg]
# ──────────────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_DIR="$SCRIPT_DIR/ohos_deps/src"
BUILD_DIR="$SCRIPT_DIR/ohos_deps/build"
PREFIX="$SCRIPT_DIR/ohos_deps/install"
JOBS=$(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 4)

# ── OHOS NDK ──
OHOS_NDK="${OHOS_NDK_HOME:-/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/native}"
SYSROOT="$OHOS_NDK/sysroot"
LLVM_BIN="$OHOS_NDK/llvm/bin"
CC="$LLVM_BIN/aarch64-unknown-linux-ohos-clang"
CXX="$LLVM_BIN/aarch64-unknown-linux-ohos-clang++"
AR="$LLVM_BIN/llvm-ar"
RANLIB="$LLVM_BIN/llvm-ranlib"
STRIP="$LLVM_BIN/llvm-strip"
NM="$LLVM_BIN/llvm-nm"
export CC CXX AR RANLIB STRIP NM

COMMON_CFLAGS="--sysroot=$SYSROOT -fPIC -O2 -DNDEBUG"
COMMON_LDFLAGS="--sysroot=$SYSROOT -fuse-ld=lld"
TOOLCHAIN_FILE="$SCRIPT_DIR/../tgcalls_ohos/ohos_aarch64.toolchain.cmake"

if [ ! -x "$CC" ]; then
    echo "ERROR: OHOS NDK compiler not found at $CC"
    echo "Set OHOS_NDK_HOME to your OH NDK root."
    exit 1
fi

mkdir -p "$SRC_DIR" "$BUILD_DIR" "$PREFIX"/{lib,include}

# ══════════════════════════════════════════════════════════════════════
# 1. OpenSSL 1.1.1w
# ══════════════════════════════════════════════════════════════════════
build_openssl() {
    local VER="1.1.1w"
    echo "━━━ Building OpenSSL $VER for OHOS aarch64 ━━━"
    cd "$SRC_DIR"
    if [ ! -d "openssl-$VER" ]; then
        curl -L "https://www.openssl.org/source/openssl-$VER.tar.gz" -o "openssl-$VER.tar.gz"
        tar xzf "openssl-$VER.tar.gz"
    fi
    cd "openssl-$VER"
    # Clean previous build
    make clean 2>/dev/null || true

    ./Configure linux-aarch64 \
        --prefix="$PREFIX" \
        --openssldir="$PREFIX/ssl" \
        --sysroot="$SYSROOT" \
        no-shared no-tests no-ui-console no-engine \
        -fPIC -O2 -DNDEBUG \
        CC="$CC" \
        CXX="$CXX" \
        AR="$AR" \
        RANLIB="$RANLIB"

    make -j"$JOBS" 2>&1 | tail -5
    make install_sw 2>&1 | tail -3
    echo "✓ OpenSSL installed: $(ls $PREFIX/lib/libssl.a $PREFIX/lib/libcrypto.a 2>/dev/null)"
}

# ══════════════════════════════════════════════════════════════════════
# 2. libopus 1.5.2
# ══════════════════════════════════════════════════════════════════════
build_opus() {
    local VER="1.5.2"
    echo "━━━ Building libopus $VER for OHOS aarch64 ━━━"
    cd "$SRC_DIR"
    if [ ! -d "opus-$VER" ]; then
        curl -L "https://downloads.xiph.org/releases/opus/opus-$VER.tar.gz" -o "opus-$VER.tar.gz"
        tar xzf "opus-$VER.tar.gz"
    fi
    mkdir -p "$BUILD_DIR/opus" && cd "$BUILD_DIR/opus"
    cmake "$SRC_DIR/opus-$VER" \
        -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN_FILE" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DOPUS_BUILD_SHARED_LIBRARY=OFF \
        -DOPUS_BUILD_TESTING=OFF \
        -DOPUS_BUILD_PROGRAMS=OFF \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON

    cmake --build . -j"$JOBS" 2>&1 | tail -5
    cmake --install . 2>&1 | tail -3
    echo "✓ libopus installed: $(ls $PREFIX/lib/libopus.a 2>/dev/null)"
}

# ══════════════════════════════════════════════════════════════════════
# 3. libvpx (latest stable)
# ══════════════════════════════════════════════════════════════════════
build_vpx() {
    echo "━━━ Building libvpx for OHOS aarch64 ━━━"
    cd "$SRC_DIR"
    if [ ! -d "libvpx" ]; then
        git clone --depth 1 https://chromium.googlesource.com/webm/libvpx.git
    fi
    mkdir -p "$BUILD_DIR/vpx" && cd "$BUILD_DIR/vpx"

    # libvpx uses its own configure (not cmake/autotools)
    CROSS="$LLVM_BIN/aarch64-unknown-linux-ohos-" \
    "$SRC_DIR/libvpx/configure" \
        --target=arm64-linux-gcc \
        --prefix="$PREFIX" \
        --disable-examples \
        --disable-tools \
        --disable-docs \
        --disable-unit-tests \
        --enable-pic \
        --enable-static \
        --disable-shared \
        --enable-vp8 \
        --enable-vp9 \
        --extra-cflags="--sysroot=$SYSROOT -fPIC -O2" \
        --extra-cxxflags="--sysroot=$SYSROOT -fPIC -O2" \
        --libc="$SYSROOT"

    make -j"$JOBS" 2>&1 | tail -5
    make install 2>&1 | tail -3
    echo "✓ libvpx installed: $(ls $PREFIX/lib/libvpx.a 2>/dev/null)"
}

# ══════════════════════════════════════════════════════════════════════
# 4. FFmpeg (minimal: avcodec + avformat + avutil + swresample + swscale)
# ══════════════════════════════════════════════════════════════════════
build_ffmpeg() {
    echo "━━━ Building FFmpeg (minimal) for OHOS aarch64 ━━━"
    cd "$SRC_DIR"
    if [ ! -d "ffmpeg" ]; then
        git clone --depth 1 -b n6.1 https://github.com/FFmpeg/FFmpeg.git ffmpeg
    fi
    mkdir -p "$BUILD_DIR/ffmpeg" && cd "$BUILD_DIR/ffmpeg"

    "$SRC_DIR/ffmpeg/configure" \
        --prefix="$PREFIX" \
        --cross-prefix="$LLVM_BIN/aarch64-unknown-linux-ohos-" \
        --sysroot="$SYSROOT" \
        --target-os=linux \
        --arch=aarch64 \
        --enable-cross-compile \
        --cc="$CC" \
        --cxx="$CXX" \
        --ar="$AR" \
        --ranlib="$RANLIB" \
        --strip="$STRIP" \
        --nm="$NM" \
        --extra-cflags="--sysroot=$SYSROOT -fPIC -O2" \
        --extra-ldflags="--sysroot=$SYSROOT -fuse-ld=lld" \
        --disable-programs \
        --disable-doc \
        --disable-network \
        --disable-everything \
        --enable-avcodec \
        --enable-avformat \
        --enable-avutil \
        --enable-swresample \
        --enable-swscale \
        --enable-decoder=h264 \
        --enable-decoder=hevc \
        --enable-decoder=vp8 \
        --enable-decoder=vp9 \
        --enable-parser=h264 \
        --enable-parser=hevc \
        --enable-parser=vp8 \
        --enable-parser=vp9 \
        --disable-asm \
        --disable-vulkan \
        --disable-hwaccels \
        --enable-pic \
        --enable-static \
        --disable-shared

    make -j"$JOBS" 2>&1 | tail -5
    make install 2>&1 | tail -3
    echo "✓ FFmpeg installed: $(ls $PREFIX/lib/libavcodec.a $PREFIX/lib/libavutil.a 2>/dev/null)"
}

# ══════════════════════════════════════════════════════════════════════
# 5. openh264 (Cisco)
# ══════════════════════════════════════════════════════════════════════
build_openh264() {
    echo "━━━ Building openh264 for OHOS aarch64 ━━━"
    cd "$SRC_DIR"
    if [ ! -d "openh264" ]; then
        git clone --depth 1 -b v2.4.1 https://github.com/cisco/openh264.git
    fi
    cd "openh264"
    make clean 2>/dev/null || true

    # openh264 uses Makefile-based build
    make -j"$JOBS" \
        OS=linux \
        ARCH=aarch64 \
        CC="$CC" \
        CXX="$CXX" \
        AR="$AR" \
        PREFIX="$PREFIX" \
        CFLAGS="--sysroot=$SYSROOT -fPIC -O2 -DNDEBUG" \
        CXXFLAGS="--sysroot=$SYSROOT -fPIC -O2 -DNDEBUG -std=c++17" \
        LDFLAGS="--sysroot=$SYSROOT -fuse-ld=lld" \
        BUILDTYPE=Release \
        libraries 2>&1 | tail -5

    # Install headers and static lib
    make install-static \
        OS=linux \
        ARCH=aarch64 \
        PREFIX="$PREFIX" 2>&1 | tail -3

    echo "✓ openh264 installed: $(ls $PREFIX/lib/libopenh264.a 2>/dev/null)"
}

# ══════════════════════════════════════════════════════════════════════
# 6. libjpeg-turbo
# ══════════════════════════════════════════════════════════════════════
build_jpeg() {
    echo "━━━ Building libjpeg-turbo for OHOS aarch64 ━━━"
    cd "$SRC_DIR"
    if [ ! -d "libjpeg-turbo" ]; then
        git clone --depth 1 -b 3.0.3 https://github.com/libjpeg-turbo/libjpeg-turbo.git
    fi
    mkdir -p "$BUILD_DIR/jpeg" && cd "$BUILD_DIR/jpeg"

    cmake "$SRC_DIR/libjpeg-turbo" \
        -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN_FILE" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DENABLE_SHARED=OFF \
        -DENABLE_STATIC=ON \
        -DWITH_TURBOJPEG=OFF \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON

    cmake --build . -j"$JOBS" 2>&1 | tail -5
    cmake --install . 2>&1 | tail -3
    echo "✓ libjpeg-turbo installed: $(ls $PREFIX/lib/libjpeg.a 2>/dev/null)"
}

# ══════════════════════════════════════════════════════════════════════
# Main dispatch
# ══════════════════════════════════════════════════════════════════════
TARGET="${1:-all}"

case "$TARGET" in
    openssl)  build_openssl  ;;
    opus)     build_opus     ;;
    vpx)      build_vpx      ;;
    ffmpeg)   build_ffmpeg   ;;
    openh264) build_openh264 ;;
    jpeg)     build_jpeg     ;;
    all)
        build_openssl
        build_opus
        build_vpx
        build_ffmpeg
        build_openh264
        build_jpeg
        echo ""
        echo "══════════════════════════════════════════════"
        echo "All OHOS aarch64 dependencies built!"
        echo "Install prefix: $PREFIX"
        echo "Libraries:"
        ls -la "$PREFIX/lib/"*.a 2>/dev/null
        echo "══════════════════════════════════════════════"
        ;;
    *)
        echo "Usage: $0 [all|openssl|opus|vpx|ffmpeg|openh264|jpeg]"
        exit 1
        ;;
esac
