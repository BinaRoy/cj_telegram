#!/usr/bin/env bash
# ──────────────────────────────────────────────────────────────────────
# build_tg_owt.sh  –  Cross-compile tg_owt (WebRTC) for OHOS aarch64
# ──────────────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TG_OWT_SRC="$SCRIPT_DIR/tg_owt"
BUILD_DIR="$SCRIPT_DIR/ohos_deps/build/tg_owt"
PREFIX="$SCRIPT_DIR/ohos_deps/install"
TOOLCHAIN_FILE="$SCRIPT_DIR/../tgcalls_ohos/ohos_aarch64.toolchain.cmake"
JOBS=$(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 4)

mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

echo "━━━ Configuring tg_owt for OHOS aarch64 ━━━"

cmake "$TG_OWT_SRC" \
    -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN_FILE" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$PREFIX" \
    \
    -DTG_OWT_SPECIAL_TARGET="ohos" \
    -DTG_OWT_USE_X11=OFF \
    -DTG_OWT_USE_PIPEWIRE=OFF \
    -DTG_OWT_BUILD_AUDIO_BACKENDS=OFF \
    \
    -DTG_OWT_OPENSSL_INCLUDE_PATH="$PREFIX/include" \
    -DTG_OWT_OPUS_INCLUDE_PATH="$PREFIX/include/opus" \
    -DTG_OWT_FFMPEG_INCLUDE_PATH="$PREFIX/include" \
    -DTG_OWT_LIBVPX_INCLUDE_PATH="$PREFIX/include" \
    -DTG_OWT_LIBJPEG_INCLUDE_PATH="$PREFIX/include" \
    -DTG_OWT_OPENH264_INCLUDE_PATH="$PREFIX/include/wels" \
    \
    -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
    -DCMAKE_CXX_STANDARD=20 \
    2>&1 | tail -40

echo ""
echo "━━━ Building tg_owt (this will take a while) ━━━"
cmake --build . -j"$JOBS" 2>&1

echo ""
echo "━━━ Installing tg_owt ━━━"
cmake --install . 2>&1 | tail -20

echo "✓ tg_owt build complete"
ls -la "$BUILD_DIR"/libtg_owt.a 2>/dev/null || ls -la "$PREFIX/lib"/libtg_owt.a 2>/dev/null || echo "Warning: libtg_owt.a not found"
