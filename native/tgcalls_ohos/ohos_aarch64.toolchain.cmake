# OpenHarmony AArch64 Cross-Compilation Toolchain
#
# Usage:
#   cmake -DCMAKE_TOOLCHAIN_FILE=ohos_aarch64.toolchain.cmake ..
#
# Requires:
#   OHOS_NDK_HOME environment variable pointing to the OH NDK root
#   (e.g., /Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/native)

# System
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR aarch64)

# NDK paths
if(NOT DEFINED ENV{OHOS_NDK_HOME})
    set(OHOS_NDK_HOME "/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/native")
else()
    set(OHOS_NDK_HOME "$ENV{OHOS_NDK_HOME}")
endif()

# Sysroot
set(CMAKE_SYSROOT "${OHOS_NDK_HOME}/sysroot")

# Compiler
set(CMAKE_C_COMPILER "${OHOS_NDK_HOME}/llvm/bin/aarch64-unknown-linux-ohos-clang")
set(CMAKE_CXX_COMPILER "${OHOS_NDK_HOME}/llvm/bin/aarch64-unknown-linux-ohos-clang++")
set(CMAKE_AR "${OHOS_NDK_HOME}/llvm/bin/llvm-ar")
set(CMAKE_RANLIB "${OHOS_NDK_HOME}/llvm/bin/llvm-ranlib")
set(CMAKE_STRIP "${OHOS_NDK_HOME}/llvm/bin/llvm-strip")
set(CMAKE_LINKER "${OHOS_NDK_HOME}/llvm/bin/ld.lld")

# Target triple
set(OHOS_ARCH "aarch64-linux-ohos")

# Flags
set(CMAKE_C_FLAGS_INIT "-fPIC -fstack-protector-strong")
set(CMAKE_CXX_FLAGS_INIT "-fPIC -fstack-protector-strong -std=c++17")
set(CMAKE_EXE_LINKER_FLAGS_INIT "-fuse-ld=lld")
set(CMAKE_SHARED_LINKER_FLAGS_INIT "-fuse-ld=lld")

# Search paths
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
