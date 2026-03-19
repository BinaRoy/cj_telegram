cmake_minimum_required(VERSION 3.16)
project(tgcalls_ohos C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

# ==================== Options ====================

option(TGCALLS_STUB_MODE "Build stub without real WebRTC" ON)
option(BUILD_SHARED_LIBS "Build shared library" ON)

# Paths for full-mode dependencies (set by build_ohos.sh)
set(OHOS_DEPS_PREFIX "" CACHE PATH "Prefix where OHOS deps are installed")
set(TGCALLS_SRC_DIR "" CACHE PATH "Path to tgcalls source")
set(TG_OWT_SRC_DIR "" CACHE PATH "Path to tg_owt source")

# ==================== Sources ====================

set(TGCALLS_C_API_SOURCES
    tgcalls_c_api.cpp
    ohos_audio_device.cpp
)

if(NOT TGCALLS_STUB_MODE)
    # Add OHOS ADM + Platform Interface + Video Capturer
    list(APPEND TGCALLS_C_API_SOURCES ohos_adm.cpp ohos_platform_interface.cpp ohos_video_capturer.cpp)

    # Add tgcalls C++ sources (1:1 call engine)
    set(TGCALLS_CPP_DIR "${TGCALLS_SRC_DIR}/tgcalls")
    set(TGCALLS_CPP_SOURCES
        # Core
        ${TGCALLS_CPP_DIR}/Instance.cpp
        ${TGCALLS_CPP_DIR}/InstanceImpl.cpp
        ${TGCALLS_CPP_DIR}/Manager.cpp
        ${TGCALLS_CPP_DIR}/MediaManager.cpp
        ${TGCALLS_CPP_DIR}/NetworkManager.cpp
        ${TGCALLS_CPP_DIR}/EncryptedConnection.cpp
        ${TGCALLS_CPP_DIR}/CryptoHelper.cpp
        ${TGCALLS_CPP_DIR}/CodecSelectHelper.cpp
        ${TGCALLS_CPP_DIR}/ChannelManager.cpp
        ${TGCALLS_CPP_DIR}/AudioDeviceHelper.cpp
        ${TGCALLS_CPP_DIR}/FakeAudioDeviceModule.cpp
        ${TGCALLS_CPP_DIR}/FakeVideoTrackSource.cpp
        ${TGCALLS_CPP_DIR}/LogSinkImpl.cpp
        ${TGCALLS_CPP_DIR}/StaticThreads.cpp
        ${TGCALLS_CPP_DIR}/ThreadLocalObject.cpp
        ${TGCALLS_CPP_DIR}/TurnCustomizerImpl.cpp
        ${TGCALLS_CPP_DIR}/VideoCaptureInterface.cpp
        ${TGCALLS_CPP_DIR}/VideoCaptureInterfaceImpl.cpp
        ${TGCALLS_CPP_DIR}/FieldTrialsConfig.cpp
        ${TGCALLS_CPP_DIR}/SctpDataChannelProviderInterfaceImpl.cpp
        ${TGCALLS_CPP_DIR}/Message.cpp

        # v2 implementation (used by newer protocol versions)
        ${TGCALLS_CPP_DIR}/v2/InstanceV2Impl.cpp
        ${TGCALLS_CPP_DIR}/v2/InstanceV2ReferenceImpl.cpp
        ${TGCALLS_CPP_DIR}/v2/ContentNegotiation.cpp
        ${TGCALLS_CPP_DIR}/v2/DirectNetworkingImpl.cpp
        ${TGCALLS_CPP_DIR}/v2/ExternalSignalingConnection.cpp
        ${TGCALLS_CPP_DIR}/v2/NativeNetworkingImpl.cpp
        ${TGCALLS_CPP_DIR}/v2/RawTcpSocket.cpp
        ${TGCALLS_CPP_DIR}/v2/ReflectorPort.cpp
        ${TGCALLS_CPP_DIR}/v2/ReflectorRelayPortFactory.cpp
        ${TGCALLS_CPP_DIR}/v2/Signaling.cpp
        ${TGCALLS_CPP_DIR}/v2/SignalingConnection.cpp
        ${TGCALLS_CPP_DIR}/v2/SignalingEncryption.cpp
        ${TGCALLS_CPP_DIR}/v2/SignalingSctpConnection.cpp

        # v2_4_0_0
        ${TGCALLS_CPP_DIR}/v2_4_0_0/Signaling_4_0_0.cpp

        # Utility
        ${TGCALLS_CPP_DIR}/utils/gzip.cpp

        # Third-party (json11)
        ${TGCALLS_CPP_DIR}/third-party/json11.cpp
    )
    list(APPEND TGCALLS_C_API_SOURCES ${TGCALLS_CPP_SOURCES})
endif()

# ==================== Library ====================

add_library(tgcalls_ohos ${TGCALLS_C_API_SOURCES})

target_include_directories(tgcalls_ohos
    PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}
)

# ==================== Symbol Visibility ====================
# CRITICAL: Hide all internal symbols. Only export our C API via version script.
# Without this, the .so exports 34,000+ symbols which crashes the OHOS emulator's
# musl linker during dlopen (too many dynamic symbols / relocations).
#
# Strategy:
#   -fvisibility-inlines-hidden: hide C++ inline functions (safe, no effect on C API)
#   -ffunction-sections/-fdata-sections + --gc-sections: strip unused code
#   --version-script: only export symbols listed as "global:" in tgcalls_ohos.version
#   --exclude-libs,ALL: hide all symbols from static .a archives (tg_owt, openssl, etc.)
target_compile_options(tgcalls_ohos PRIVATE
    -fvisibility-inlines-hidden
    -ffunction-sections
    -fdata-sections
)
target_link_options(tgcalls_ohos PRIVATE
    -Wl,--gc-sections
    -Wl,--version-script=${CMAKE_CURRENT_SOURCE_DIR}/tgcalls_ohos.version
    -Wl,--exclude-libs,ALL
)

if(NOT TGCALLS_STUB_MODE)
    target_compile_definitions(tgcalls_ohos PRIVATE TGCALLS_HAS_WEBRTC)

    # tgcalls headers (need both base and tgcalls/ subdirectory)
    target_include_directories(tgcalls_ohos PRIVATE
        ${TGCALLS_SRC_DIR}
        ${TGCALLS_SRC_DIR}/tgcalls
        ${TGCALLS_SRC_DIR}/tgcalls/third-party
    )

    # tg_owt / WebRTC headers (installed by tg_owt cmake install)
    target_include_directories(tgcalls_ohos PRIVATE
        ${OHOS_DEPS_PREFIX}/include/tg_owt
        ${TG_OWT_SRC_DIR}/src
        ${TG_OWT_SRC_DIR}/src/third_party/abseil-cpp
        ${TG_OWT_SRC_DIR}/src/third_party/libyuv/include
        ${TG_OWT_SRC_DIR}/src/third_party/libsrtp/include
        ${TG_OWT_SRC_DIR}/src/third_party/libsrtp/crypto/include
    )

    # tg_owt compile definitions (same as libwebrtcbuild)
    target_compile_definitions(tgcalls_ohos PRIVATE
        __OHOS__
        WEBRTC_POSIX
        WEBRTC_LINUX
        WEBRTC_ARCH_ARM64
        WEBRTC_HAS_NEON
        WEBRTC_ENABLE_PROTOBUF=0
        WEBRTC_APM_DEBUG_DUMP=0
        WEBRTC_USE_BUILTIN_ISAC_FLOAT
        WEBRTC_OPUS_VARIABLE_COMPLEXITY=0
        WEBRTC_OPUS_SUPPORT_120MS_PTIME=1
        WEBRTC_INCLUDE_INTERNAL_AUDIO_DEVICE
        WEBRTC_USE_H264
        WEBRTC_LIBRARY_IMPL
        WEBRTC_NON_STATIC_TRACE_EVENT_HANDLERS=1
        WEBRTC_HAVE_DCSCTP
        WEBRTC_HAVE_SCTP
        WEBRTC_DUMMY_AUDIO_BUILD
        HAVE_WEBRTC_VIDEO
        RTC_ENABLE_H265
        RTC_ENABLE_VP9
        RTC_DISABLE_TRACE_EVENTS
        BWE_TEST_LOGGING_COMPILE_TIME_ENABLE=0
        NO_MAIN_THREAD_WRAPPING
        HAVE_SCTP
        ABSL_ALLOCATOR_NOTHROW=1
        HAVE_NETINET_IN_H
        NDEBUG
    )

    # External dependency headers
    target_include_directories(tgcalls_ohos PRIVATE
        ${OHOS_DEPS_PREFIX}/include        # OpenSSL, opus, vpx, ffmpeg, jpeg, openh264
        ${OHOS_DEPS_PREFIX}/include/opus   # opus headers are in include/opus/
    )

    # Compiler flags
    target_compile_options(tgcalls_ohos PRIVATE
        -Wno-deprecated-declarations
        -Wno-attributes
        -Wno-narrowing
        -Wno-return-type
    )

    # Link all static libraries
    target_link_libraries(tgcalls_ohos PRIVATE
        # tg_owt (WebRTC)
        ${OHOS_DEPS_PREFIX}/lib/libtg_owt.a
        # Codec libraries
        ${OHOS_DEPS_PREFIX}/lib/libopus.a
        ${OHOS_DEPS_PREFIX}/lib/libvpx.a
        ${OHOS_DEPS_PREFIX}/lib/libopenh264.a
        # FFmpeg
        ${OHOS_DEPS_PREFIX}/lib/libavcodec.a
        ${OHOS_DEPS_PREFIX}/lib/libavformat.a
        ${OHOS_DEPS_PREFIX}/lib/libavutil.a
        ${OHOS_DEPS_PREFIX}/lib/libswresample.a
        ${OHOS_DEPS_PREFIX}/lib/libswscale.a
        # TLS/Crypto
        ${OHOS_DEPS_PREFIX}/lib/libssl.a
        ${OHOS_DEPS_PREFIX}/lib/libcrypto.a
        # Image
        ${OHOS_DEPS_PREFIX}/lib/libjpeg.a
    )
endif()

# Link pthread + zlib + hilog + dl
# zlib is needed by tgcalls/utils/gzip.cpp (deflateInit2_, inflate, etc.)
# hilog_ndk.z provides OH_LOG_Print for OHOS device-visible logging
# When loaded via standalone dlopen (not as CJ NEEDED), we must explicitly depend on these
target_link_libraries(tgcalls_ohos PRIVATE pthread z hilog_ndk.z)

# libohaudio.so is loaded at runtime via dlopen (no link-time NEEDED dependency)
# This avoids SIGSEGV during dlopen on emulators that lack libohaudio.so
if(CMAKE_SYSTEM_NAME STREQUAL "Linux" AND CMAKE_SYSTEM_PROCESSOR STREQUAL "aarch64")
    target_link_libraries(tgcalls_ohos PRIVATE dl)
endif()

# SONAME = libtgcalls_ohos.so (no version suffix)
set_target_properties(tgcalls_ohos PROPERTIES
    OUTPUT_NAME "tgcalls_ohos"
)

# ==================== Install ====================

install(TARGETS tgcalls_ohos
    LIBRARY DESTINATION lib
    ARCHIVE DESTINATION lib
)
install(FILES tgcalls_c_api.h ohos_audio_device.h ohos_adm.h ohos_video_capturer.h DESTINATION include)
