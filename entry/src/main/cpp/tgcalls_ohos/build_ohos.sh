#!/bin/bash
###############################################################################
# build_ohos.sh — Cross-compile libtgcalls_ohos.so for OpenHarmony
#
# Usage:
#   ./build_ohos.sh              # Build stub (no WebRTC)
#   ./build_ohos.sh --full       # Build with real tgcalls+WebRTC
#   ./build_ohos.sh --clean      # Clean build artifacts
#
# Phase K7 — VoIP Media Layer
###############################################################################

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$SCRIPT_DIR/build_aarch64"
OHOS_NDK_HOME="${OHOS_NDK_HOME:-/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/native}"
TOOLCHAIN_FILE="$SCRIPT_DIR/ohos_aarch64.toolchain.cmake"

# Third-party paths
THIRD_PARTY="$SCRIPT_DIR/../third_party"
OHOS_DEPS_PREFIX="$THIRD_PARTY/ohos_deps/install"
TGCALLS_SRC="$THIRD_PARTY/tgcalls"
TG_OWT_SRC="$THIRD_PARTY/tg_owt"

# Real build directory for HAP packaging
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REAL_OUTPUT_DIR="$SCRIPT_DIR/../../../../libs/arm64-v8a"

MODE="${1:---stub}"

echo "======================================"
echo "  tgcalls OHOS Build"
echo "  Mode: $MODE"
echo "  NDK: $OHOS_NDK_HOME"
echo "======================================"

case "$MODE" in
    --clean)
        echo "[*] Cleaning build artifacts..."
        rm -rf "$BUILD_DIR"
        echo "[*] Done"
        exit 0
        ;;
    --full)
        STUB_MODE=OFF
        echo "[*] Building FULL mode (real WebRTC)"
        # Verify deps
        for lib in libtg_owt.a libopus.a libssl.a libcrypto.a libvpx.a; do
            if [ ! -f "$OHOS_DEPS_PREFIX/lib/$lib" ]; then
                echo "ERROR: Missing $lib — run build_ohos_deps.sh and build_tg_owt.sh first"
                exit 1
            fi
        done
        if [ ! -d "$TGCALLS_SRC/tgcalls" ]; then
            echo "ERROR: tgcalls source not found at $TGCALLS_SRC"
            exit 1
        fi
        ;;
    *)
        STUB_MODE=ON
        echo "[*] Building STUB mode (simulated VoIP)"
        ;;
esac

# Verify NDK
if [ ! -f "$OHOS_NDK_HOME/llvm/bin/aarch64-unknown-linux-ohos-clang" ]; then
    echo "ERROR: OHOS NDK not found at $OHOS_NDK_HOME"
    exit 1
fi

# Clean and recreate build directory for full mode to avoid CMake cache issues
if [ "$MODE" = "--full" ]; then
    rm -rf "$BUILD_DIR"
fi
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

JOBS=$(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 4)

# Configure
echo "[*] Configuring CMake..."
CMAKE_ARGS=(
    -DCMAKE_TOOLCHAIN_FILE="$TOOLCHAIN_FILE"
    -DCMAKE_BUILD_TYPE=Release
    -DTGCALLS_STUB_MODE=$STUB_MODE
    -DBUILD_SHARED_LIBS=ON
)

if [ "$STUB_MODE" = "OFF" ]; then
    CMAKE_ARGS+=(
        -DOHOS_DEPS_PREFIX="$OHOS_DEPS_PREFIX"
        -DTGCALLS_SRC_DIR="$TGCALLS_SRC"
        -DTG_OWT_SRC_DIR="$TG_OWT_SRC"
    )
fi

cmake "$SCRIPT_DIR" "${CMAKE_ARGS[@]}"

# Build
echo "[*] Building..."
cmake --build . --config Release -j"$JOBS" 2>&1

# Copy to real build directory for HAP packaging
echo "[*] Installing to $REAL_OUTPUT_DIR..."
mkdir -p "$REAL_OUTPUT_DIR"
cp -v libtgcalls_ohos.so "$REAL_OUTPUT_DIR/"

# Verify
echo ""
echo "[*] Library info:"
ls -lh libtgcalls_ohos.so
"$OHOS_NDK_HOME/llvm/bin/llvm-readelf" -d libtgcalls_ohos.so 2>/dev/null | grep SONAME || true

echo ""
echo "======================================"
echo "  BUILD SUCCESSFUL"
echo "  Output: $REAL_OUTPUT_DIR/libtgcalls_ohos.so"
echo "======================================"
