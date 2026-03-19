/**
 * ohos_video_capturer.cpp — OpenHarmony Video Capturer for tgcalls
 *
 * VCALL-1: Implements VideoCapturerInterface with:
 *   1. OHOS Camera Kit integration (when libohcamera.so available)
 *   2. Test pattern generator as fallback
 *
 * Camera frames arrive via ImageReceiver callback → NV21/NV12 → I420 → WebRTC.
 * Test pattern mode is used when camera libraries are unavailable.
 */

#ifdef TGCALLS_HAS_WEBRTC

#include "ohos_video_capturer.h"

#include <hilog/log.h>
#include <dlfcn.h>
#include <cstring>
#include <chrono>
#include <cmath>
#include <pthread.h>

#include "libyuv/convert.h"

#define VCAP_LOG_DOMAIN 0
#define VCAP_LOG_TAG "OhosVideoCap"
#define VCLOG(fmt, ...) OH_LOG_Print(LOG_APP, LOG_INFO, VCAP_LOG_DOMAIN, VCAP_LOG_TAG, fmt, ##__VA_ARGS__)

namespace tgcalls {

/* ==================== Camera API (dlopen/dlsym) ==================== */

/*
 * We use opaque void* for all OHOS camera/image types to avoid including
 * OHOS headers (which have availability attributes that complicate cross-compile).
 * Struct layouts for Camera_Device, Camera_Profile, Camera_OutputCapability,
 * Image_Size are defined here matching the OHOS NDK definitions.
 */

namespace {

enum {
    CAM_OK = 0,
    CAM_INVALID_ARGUMENT = 7400101,
};

enum CamPosition { CAM_POS_UNSPECIFIED = 0, CAM_POS_BACK = 1, CAM_POS_FRONT = 2 };
enum CamType { CAM_TYPE_DEFAULT = 0 };
enum CamConnection { CAM_CONN_BUILTIN = 0 };
enum CamFormat { CAM_FMT_RGBA_8888 = 3, CAM_FMT_YUV_420_SP = 1003, CAM_FMT_JPEG = 2000 };

struct CamSize { uint32_t width; uint32_t height; };

struct CamProfile {
    int32_t format;   // CamFormat
    CamSize size;
};

struct CamDevice {
    char* cameraId;
    int32_t cameraPosition;  // CamPosition
    int32_t cameraType;      // CamType
    int32_t connectionType;  // CamConnection
};

struct CamOutputCapability {
    CamProfile** previewProfiles;
    uint32_t previewProfilesSize;
    CamProfile** photoProfiles;
    uint32_t photoProfilesSize;
    void** videoProfiles;
    uint32_t videoProfilesSize;
    void** supportedMetadataObjectTypes;
    uint32_t metadataProfilesSize;
};

struct ImgSize { uint32_t width; uint32_t height; };

// ---- Function pointer types ----

// Camera Manager
typedef int32_t (*fn_GetCameraManager)(void**);
typedef int32_t (*fn_DeleteCameraManager)(void*);
typedef int32_t (*fn_GetSupportedCameras)(void*, CamDevice**, uint32_t*);
typedef int32_t (*fn_DeleteSupportedCameras)(void*, CamDevice*, uint32_t);
typedef int32_t (*fn_GetOutputCapability)(void*, const CamDevice*, CamOutputCapability**);
typedef int32_t (*fn_DeleteOutputCapability)(void*, CamOutputCapability*);
typedef int32_t (*fn_CreateCameraInput)(void*, const CamDevice*, void**);
typedef int32_t (*fn_CreatePreviewOutput)(void*, const CamProfile*, const char*, void**);
typedef int32_t (*fn_CreateCaptureSession)(void*, void**);

// Camera Input
typedef int32_t (*fn_InputOpen)(void*);
typedef int32_t (*fn_InputClose)(void*);
typedef int32_t (*fn_InputRelease)(void*);

// Capture Session
typedef int32_t (*fn_SessionBeginConfig)(void*);
typedef int32_t (*fn_SessionAddInput)(void*, void*);
typedef int32_t (*fn_SessionAddPreviewOutput)(void*, void*);
typedef int32_t (*fn_SessionCommitConfig)(void*);
typedef int32_t (*fn_SessionStart)(void*);
typedef int32_t (*fn_SessionStop)(void*);
typedef int32_t (*fn_SessionRelease)(void*);

// Preview Output
typedef int32_t (*fn_PreviewOutputRelease)(void*);

// Image Receiver Options
typedef int32_t (*fn_RecvOptionsCreate)(void**);
typedef int32_t (*fn_RecvOptionsSetSize)(void*, ImgSize);
typedef int32_t (*fn_RecvOptionsSetCapacity)(void*, int32_t);
typedef int32_t (*fn_RecvOptionsRelease)(void*);

// Image Receiver
typedef int32_t (*fn_RecvCreate)(void*, void**);
typedef int32_t (*fn_RecvGetSurfaceId)(void*, uint64_t*);
typedef int32_t (*fn_RecvOn)(void*, void(*)(void*));
typedef int32_t (*fn_RecvReadLatest)(void*, void**);
typedef int32_t (*fn_RecvRelease)(void*);

// Image Native
typedef int32_t (*fn_ImgGetSize)(void*, ImgSize*);
typedef int32_t (*fn_ImgGetComponentTypes)(void*, uint32_t**, size_t*);
typedef int32_t (*fn_ImgGetByteBuffer)(void*, uint32_t, void**);
typedef int32_t (*fn_ImgGetBufferSize)(void*, uint32_t, size_t*);
typedef int32_t (*fn_ImgGetRowStride)(void*, uint32_t, int32_t*);
typedef int32_t (*fn_ImgGetPixelStride)(void*, uint32_t, int32_t*);
typedef int32_t (*fn_ImgRelease)(void*);

// Native Buffer
typedef int32_t (*fn_BufMap)(void*, void**);
typedef int32_t (*fn_BufUnmap)(void*);
typedef int32_t (*fn_BufUnref)(void*);

struct OhosCamAPI {
    bool tried = false;
    bool loaded = false;

    void* lib_camera = nullptr;
    void* lib_img_receiver = nullptr;
    void* lib_img_native = nullptr;
    void* lib_native_buffer = nullptr;

    // Camera Manager
    fn_GetCameraManager getCameraManager = nullptr;
    fn_DeleteCameraManager deleteCameraManager = nullptr;
    fn_GetSupportedCameras getSupportedCameras = nullptr;
    fn_DeleteSupportedCameras deleteSupportedCameras = nullptr;
    fn_GetOutputCapability getOutputCapability = nullptr;
    fn_DeleteOutputCapability deleteOutputCapability = nullptr;
    fn_CreateCameraInput createCameraInput = nullptr;
    fn_CreatePreviewOutput createPreviewOutput = nullptr;
    fn_CreateCaptureSession createCaptureSession = nullptr;

    // Camera Input
    fn_InputOpen inputOpen = nullptr;
    fn_InputClose inputClose = nullptr;
    fn_InputRelease inputRelease = nullptr;

    // Capture Session
    fn_SessionBeginConfig sessionBeginConfig = nullptr;
    fn_SessionAddInput sessionAddInput = nullptr;
    fn_SessionAddPreviewOutput sessionAddPreviewOutput = nullptr;
    fn_SessionCommitConfig sessionCommitConfig = nullptr;
    fn_SessionStart sessionStart = nullptr;
    fn_SessionStop sessionStop = nullptr;
    fn_SessionRelease sessionRelease = nullptr;

    // Preview Output
    fn_PreviewOutputRelease previewOutputRelease = nullptr;

    // Image Receiver Options
    fn_RecvOptionsCreate recvOptionsCreate = nullptr;
    fn_RecvOptionsSetSize recvOptionsSetSize = nullptr;
    fn_RecvOptionsSetCapacity recvOptionsSetCapacity = nullptr;
    fn_RecvOptionsRelease recvOptionsRelease = nullptr;

    // Image Receiver
    fn_RecvCreate recvCreate = nullptr;
    fn_RecvGetSurfaceId recvGetSurfaceId = nullptr;
    fn_RecvOn recvOn = nullptr;
    fn_RecvReadLatest recvReadLatest = nullptr;
    fn_RecvRelease recvRelease = nullptr;

    // Image Native
    fn_ImgGetSize imgGetSize = nullptr;
    fn_ImgGetComponentTypes imgGetComponentTypes = nullptr;
    fn_ImgGetByteBuffer imgGetByteBuffer = nullptr;
    fn_ImgGetBufferSize imgGetBufferSize = nullptr;
    fn_ImgGetRowStride imgGetRowStride = nullptr;
    fn_ImgGetPixelStride imgGetPixelStride = nullptr;
    fn_ImgRelease imgRelease = nullptr;

    // Native Buffer
    fn_BufMap bufMap = nullptr;
    fn_BufUnmap bufUnmap = nullptr;
    fn_BufUnref bufUnref = nullptr;
};

static OhosCamAPI g_cam;
static pthread_mutex_t g_cam_mutex = PTHREAD_MUTEX_INITIALIZER;

// Global back-pointer so the static ImageReceiver callback can reach the capturer
static OhosVideoCapturerInterface* g_activeCapturer = nullptr;
static pthread_mutex_t g_capturer_mutex = PTHREAD_MUTEX_INITIALIZER;

#define LOAD_CAM_SYM(lib, field, sym) do { \
    g_cam.field = (decltype(g_cam.field))dlsym(lib, sym); \
    if (!g_cam.field) { \
        VCLOG("  Missing: %{public}s", sym); \
        missing++; \
    } \
} while(0)

static bool loadCameraAPI() {
    pthread_mutex_lock(&g_cam_mutex);
    if (g_cam.tried) {
        bool ok = g_cam.loaded;
        pthread_mutex_unlock(&g_cam_mutex);
        return ok;
    }
    g_cam.tried = true;

    VCLOG("=== Loading Camera API ===");

    g_cam.lib_camera = dlopen("libohcamera.so", RTLD_LAZY);
    if (!g_cam.lib_camera) {
        VCLOG("Cannot load libohcamera.so: %{public}s", dlerror());
        pthread_mutex_unlock(&g_cam_mutex);
        return false;
    }
    VCLOG("  libohcamera.so loaded");

    g_cam.lib_img_receiver = dlopen("libimage_receiver.so", RTLD_LAZY);
    if (!g_cam.lib_img_receiver) {
        VCLOG("Cannot load libimage_receiver.so: %{public}s", dlerror());
        pthread_mutex_unlock(&g_cam_mutex);
        return false;
    }
    VCLOG("  libimage_receiver.so loaded");

    g_cam.lib_img_native = dlopen("libohimage.so", RTLD_LAZY);
    if (!g_cam.lib_img_native) {
        VCLOG("Cannot load libohimage.so: %{public}s", dlerror());
        pthread_mutex_unlock(&g_cam_mutex);
        return false;
    }
    VCLOG("  libohimage.so loaded");

    g_cam.lib_native_buffer = dlopen("libnative_buffer.so", RTLD_LAZY);
    if (!g_cam.lib_native_buffer) {
        VCLOG("Cannot load libnative_buffer.so: %{public}s — trying libnative_buffer_ndk.z.so", dlerror());
        g_cam.lib_native_buffer = dlopen("libnative_buffer_ndk.z.so", RTLD_LAZY);
    }
    if (!g_cam.lib_native_buffer) {
        VCLOG("Cannot load native buffer lib: %{public}s", dlerror());
        pthread_mutex_unlock(&g_cam_mutex);
        return false;
    }
    VCLOG("  native_buffer loaded");

    int missing = 0;

    // Camera Manager
    LOAD_CAM_SYM(g_cam.lib_camera, getCameraManager, "OH_Camera_GetCameraManager");
    LOAD_CAM_SYM(g_cam.lib_camera, deleteCameraManager, "OH_Camera_DeleteCameraManager");
    LOAD_CAM_SYM(g_cam.lib_camera, getSupportedCameras, "OH_CameraManager_GetSupportedCameras");
    LOAD_CAM_SYM(g_cam.lib_camera, deleteSupportedCameras, "OH_CameraManager_DeleteSupportedCameras");
    LOAD_CAM_SYM(g_cam.lib_camera, getOutputCapability, "OH_CameraManager_GetSupportedCameraOutputCapability");
    LOAD_CAM_SYM(g_cam.lib_camera, deleteOutputCapability, "OH_CameraManager_DeleteSupportedCameraOutputCapability");
    LOAD_CAM_SYM(g_cam.lib_camera, createCameraInput, "OH_CameraManager_CreateCameraInput");
    LOAD_CAM_SYM(g_cam.lib_camera, createPreviewOutput, "OH_CameraManager_CreatePreviewOutput");
    LOAD_CAM_SYM(g_cam.lib_camera, createCaptureSession, "OH_CameraManager_CreateCaptureSession");

    // Camera Input
    LOAD_CAM_SYM(g_cam.lib_camera, inputOpen, "OH_CameraInput_Open");
    LOAD_CAM_SYM(g_cam.lib_camera, inputClose, "OH_CameraInput_Close");
    LOAD_CAM_SYM(g_cam.lib_camera, inputRelease, "OH_CameraInput_Release");

    // Capture Session
    LOAD_CAM_SYM(g_cam.lib_camera, sessionBeginConfig, "OH_CaptureSession_BeginConfig");
    LOAD_CAM_SYM(g_cam.lib_camera, sessionAddInput, "OH_CaptureSession_AddInput");
    LOAD_CAM_SYM(g_cam.lib_camera, sessionAddPreviewOutput, "OH_CaptureSession_AddPreviewOutput");
    LOAD_CAM_SYM(g_cam.lib_camera, sessionCommitConfig, "OH_CaptureSession_CommitConfig");
    LOAD_CAM_SYM(g_cam.lib_camera, sessionStart, "OH_CaptureSession_Start");
    LOAD_CAM_SYM(g_cam.lib_camera, sessionStop, "OH_CaptureSession_Stop");
    LOAD_CAM_SYM(g_cam.lib_camera, sessionRelease, "OH_CaptureSession_Release");

    // Preview Output
    LOAD_CAM_SYM(g_cam.lib_camera, previewOutputRelease, "OH_PreviewOutput_Release");

    // Image Receiver Options
    LOAD_CAM_SYM(g_cam.lib_img_receiver, recvOptionsCreate, "OH_ImageReceiverOptions_Create");
    LOAD_CAM_SYM(g_cam.lib_img_receiver, recvOptionsSetSize, "OH_ImageReceiverOptions_SetSize");
    LOAD_CAM_SYM(g_cam.lib_img_receiver, recvOptionsSetCapacity, "OH_ImageReceiverOptions_SetCapacity");
    LOAD_CAM_SYM(g_cam.lib_img_receiver, recvOptionsRelease, "OH_ImageReceiverOptions_Release");

    // Image Receiver
    LOAD_CAM_SYM(g_cam.lib_img_receiver, recvCreate, "OH_ImageReceiverNative_Create");
    LOAD_CAM_SYM(g_cam.lib_img_receiver, recvGetSurfaceId, "OH_ImageReceiverNative_GetReceivingSurfaceId");
    LOAD_CAM_SYM(g_cam.lib_img_receiver, recvOn, "OH_ImageReceiverNative_On");
    LOAD_CAM_SYM(g_cam.lib_img_receiver, recvReadLatest, "OH_ImageReceiverNative_ReadLatestImage");
    LOAD_CAM_SYM(g_cam.lib_img_receiver, recvRelease, "OH_ImageReceiverNative_Release");

    // Image Native
    LOAD_CAM_SYM(g_cam.lib_img_native, imgGetSize, "OH_ImageNative_GetImageSize");
    LOAD_CAM_SYM(g_cam.lib_img_native, imgGetComponentTypes, "OH_ImageNative_GetComponentTypes");
    LOAD_CAM_SYM(g_cam.lib_img_native, imgGetByteBuffer, "OH_ImageNative_GetByteBuffer");
    LOAD_CAM_SYM(g_cam.lib_img_native, imgGetBufferSize, "OH_ImageNative_GetBufferSize");
    LOAD_CAM_SYM(g_cam.lib_img_native, imgGetRowStride, "OH_ImageNative_GetRowStride");
    LOAD_CAM_SYM(g_cam.lib_img_native, imgGetPixelStride, "OH_ImageNative_GetPixelStride");
    LOAD_CAM_SYM(g_cam.lib_img_native, imgRelease, "OH_ImageNative_Release");

    // Native Buffer
    LOAD_CAM_SYM(g_cam.lib_native_buffer, bufMap, "OH_NativeBuffer_Map");
    LOAD_CAM_SYM(g_cam.lib_native_buffer, bufUnmap, "OH_NativeBuffer_Unmap");
    LOAD_CAM_SYM(g_cam.lib_native_buffer, bufUnref, "OH_NativeBuffer_Unreference");

    if (missing > 0) {
        VCLOG("Camera API: %{public}d symbols missing, will use test pattern", missing);
        pthread_mutex_unlock(&g_cam_mutex);
        return false;
    }

    g_cam.loaded = true;
    VCLOG("=== Camera API loaded successfully ===");
    pthread_mutex_unlock(&g_cam_mutex);
    return true;
}

}  // anonymous namespace

/* ==================== OhosVideoTrackSource ==================== */

OhosVideoTrackSource::OhosVideoTrackSource()
    : webrtc::VideoTrackSource(/* remote= */ false) {
    VCLOG("OhosVideoTrackSource created");
}

OhosVideoTrackSource::~OhosVideoTrackSource() {
    VCLOG("OhosVideoTrackSource destroyed");
}

/* ==================== OhosVideoCapturerInterface ==================== */

OhosVideoCapturerInterface::OhosVideoCapturerInterface(
    rtc::VideoSinkInterface<webrtc::VideoFrame>* sink,
    std::string deviceId,
    std::function<void(VideoState)> stateUpdated,
    std::function<void(PlatformCaptureInfo)> captureInfoUpdated)
    : sink_(sink),
      stateUpdated_(std::move(stateUpdated)),
      captureInfoUpdated_(std::move(captureInfoUpdated)),
      currentDeviceId_(std::move(deviceId)) {

    isFrontCamera_ = currentDeviceId_.empty() || currentDeviceId_ != "back";

    VCLOG("OhosVideoCapturerInterface created (device='%{public}s', front=%{public}d)",
          currentDeviceId_.c_str(), isFrontCamera_);

    cameraAvailable_ = tryInitCamera(currentDeviceId_);
    if (!cameraAvailable_) {
        VCLOG("Camera unavailable, will use test pattern generator");
    }

    if (captureInfoUpdated_) {
        PlatformCaptureInfo info;
        info.shouldBeAdaptedToReceiverAspectRate = true;
        info.rotation = 0;
        captureInfoUpdated_(info);
    }
}

OhosVideoCapturerInterface::~OhosVideoCapturerInterface() {
    VCLOG("~OhosVideoCapturerInterface");
    stopCaptureThread();
    destroyCamera();
}

void OhosVideoCapturerInterface::setState(VideoState state) {
    VCLOG("setState: %{public}d (cameraAvailable=%{public}d)", static_cast<int>(state), cameraAvailable_);

    bool shouldBeActive = (state == VideoState::Active);

    if (shouldBeActive && !active_.load()) {
        active_.store(true);
        if (cameraAvailable_) {
            // Start camera capture session
            if (captureSession_ && g_cam.loaded) {
                int32_t ret = g_cam.sessionStart(captureSession_);
                VCLOG("Camera session start: %{public}d", ret);
            }
            // Register ourselves as the active capturer for callbacks
            pthread_mutex_lock(&g_capturer_mutex);
            g_activeCapturer = this;
            pthread_mutex_unlock(&g_capturer_mutex);
        } else {
            startCaptureThread();
        }
        if (stateUpdated_) stateUpdated_(VideoState::Active);
    } else if (!shouldBeActive && active_.load()) {
        active_.store(false);
        if (cameraAvailable_) {
            if (captureSession_ && g_cam.loaded) {
                int32_t ret = g_cam.sessionStop(captureSession_);
                VCLOG("Camera session stop: %{public}d", ret);
            }
            pthread_mutex_lock(&g_capturer_mutex);
            if (g_activeCapturer == this) g_activeCapturer = nullptr;
            pthread_mutex_unlock(&g_capturer_mutex);
        } else {
            stopCaptureThread();
        }
        if (stateUpdated_) stateUpdated_(state);
    }
}

void OhosVideoCapturerInterface::setPreferredCaptureAspectRatio(float aspectRatio) {
    preferredAspectRatio_ = aspectRatio;
}

void OhosVideoCapturerInterface::setUncroppedOutput(
    std::shared_ptr<rtc::VideoSinkInterface<webrtc::VideoFrame>> sink) {
    std::lock_guard<std::mutex> lock(mutex_);
    uncroppedSink_ = std::move(sink);
}

int OhosVideoCapturerInterface::getRotation() {
    return rotation_;
}

void OhosVideoCapturerInterface::switchDevice(const std::string& deviceId) {
    VCLOG("switchDevice: '%{public}s'", deviceId.c_str());

    bool wasActive = active_.load();
    if (wasActive) {
        setState(VideoState::Inactive);
    }

    destroyCamera();
    currentDeviceId_ = deviceId;
    isFrontCamera_ = deviceId.empty() || deviceId != "back";

    VCLOG("Switched to %{public}s camera", isFrontCamera_ ? "front" : "back");

    cameraAvailable_ = tryInitCamera(currentDeviceId_);
    if (!cameraAvailable_) {
        VCLOG("Camera still unavailable after switch, using test pattern");
    }

    if (wasActive) {
        setState(VideoState::Active);
    }
}

/* ==================== Camera Frame Processing ==================== */

void OhosVideoCapturerInterface::onImageAvailable(void* receiver) {
    pthread_mutex_lock(&g_capturer_mutex);
    OhosVideoCapturerInterface* capturer = g_activeCapturer;
    pthread_mutex_unlock(&g_capturer_mutex);

    if (!capturer || !capturer->active_.load()) return;
    capturer->processCameraFrame();
}

void OhosVideoCapturerInterface::processCameraFrame() {
    if (!g_cam.loaded || !imageReceiver_) return;

    void* image = nullptr;
    int32_t ret = g_cam.recvReadLatest(imageReceiver_, &image);
    if (ret != 0 || !image) {
        return;
    }

    int count = cameraFrameCount_.fetch_add(1) + 1;

    ImgSize imgSize = {0, 0};
    ret = g_cam.imgGetSize(image, &imgSize);
    if (ret != 0) {
        if (count <= 3) VCLOG("processCameraFrame: GetImageSize failed ret=%{public}d", ret);
        g_cam.imgRelease(image);
        return;
    }
    int width = static_cast<int>(imgSize.width);
    int height = static_cast<int>(imgSize.height);

    if (width <= 0 || height <= 0 || width > 8192 || height > 8192) {
        if (count <= 3) VCLOG("processCameraFrame: invalid size %{public}dx%{public}d", width, height);
        g_cam.imgRelease(image);
        return;
    }

    if (count == 1 || count % 100 == 0) {
        VCLOG("processCameraFrame #%{public}d: %{public}dx%{public}d", count, width, height);
    }

    /*
     * OHOS YUV_420_SP component type constants (from image_common.h):
     *   1 = OHOS_IMAGE_COMPONENT_FORMAT_YUV_Y
     *   2 = OHOS_IMAGE_COMPONENT_FORMAT_YUV_U  (UV interleaved for NV12)
     *   3 = OHOS_IMAGE_COMPONENT_FORMAT_YUV_V  (VU interleaved for NV21)
     *
     * We skip OH_ImageNative_GetComponentTypes() as it crashes on some devices
     * with CFI-enabled libohimage.so. Instead, use the known constants directly.
     * OHOS CAM_FMT_YUV_420_SP (1003) = NV21 format (VU interleaved).
     */
    static constexpr uint32_t COMP_Y = 1;
    static constexpr uint32_t COMP_UV = 2;

    void* yNativeBuffer = nullptr;
    void* uvNativeBuffer = nullptr;
    ret = g_cam.imgGetByteBuffer(image, COMP_Y, &yNativeBuffer);
    if (ret != 0 || !yNativeBuffer) {
        if (count <= 3) VCLOG("processCameraFrame: Y buffer failed ret=%{public}d", ret);
        g_cam.imgRelease(image);
        return;
    }
    ret = g_cam.imgGetByteBuffer(image, COMP_UV, &uvNativeBuffer);
    if (ret != 0 || !uvNativeBuffer) {
        if (count <= 3) VCLOG("processCameraFrame: UV buffer failed ret=%{public}d", ret);
        g_cam.imgRelease(image);
        return;
    }

    int32_t yRowStride = width, uvRowStride = width;
    g_cam.imgGetRowStride(image, COMP_Y, &yRowStride);
    g_cam.imgGetRowStride(image, COMP_UV, &uvRowStride);

    int32_t uvPixelStride = 0;
    g_cam.imgGetPixelStride(image, COMP_UV, &uvPixelStride);

    size_t yBufSize = 0, uvBufSize = 0;
    g_cam.imgGetBufferSize(image, COMP_Y, &yBufSize);
    g_cam.imgGetBufferSize(image, COMP_UV, &uvBufSize);

    void* yData = nullptr;
    ret = g_cam.bufMap(yNativeBuffer, &yData);
    if (ret != 0 || !yData) {
        if (count <= 3) VCLOG("processCameraFrame: Y Map failed ret=%{public}d", ret);
        g_cam.imgRelease(image);
        return;
    }

    void* uvData = nullptr;
    bool sameBuf = (yNativeBuffer == uvNativeBuffer);
    if (sameBuf) {
        // Y and UV share the same native buffer — UV data starts after Y plane
        uvData = static_cast<uint8_t*>(yData) + yRowStride * height;
    } else {
        ret = g_cam.bufMap(uvNativeBuffer, &uvData);
        if (ret != 0 || !uvData) {
            if (count <= 3) VCLOG("processCameraFrame: UV Map failed ret=%{public}d", ret);
            g_cam.bufUnmap(yNativeBuffer);
            g_cam.imgRelease(image);
            return;
        }
    }

    const uint8_t* yBytes = static_cast<const uint8_t*>(yData);
    const uint8_t* uvBytes = static_cast<const uint8_t*>(uvData);

    auto i420Buffer = webrtc::I420Buffer::Create(width, height);

    // OHOS CAM_FMT_YUV_420_SP (1003) is NV21 (VU interleaved).
    // Confirmed: UV bytes alternate V,U (high,low around 128).
    // Using NV12ToI420 caused blue tint because U/V were swapped.
    libyuv::NV21ToI420(
        yBytes, yRowStride,
        uvBytes, uvRowStride,
        i420Buffer->MutableDataY(), i420Buffer->StrideY(),
        i420Buffer->MutableDataU(), i420Buffer->StrideU(),
        i420Buffer->MutableDataV(), i420Buffer->StrideV(),
        width, height);

    g_cam.bufUnmap(yNativeBuffer);
    if (!sameBuf) {
        g_cam.bufUnmap(uvNativeBuffer);
    }
    g_cam.imgRelease(image);

    // Scale down if camera outputs larger frames than target
    rtc::scoped_refptr<webrtc::I420Buffer> outputBuffer = i420Buffer;
    if (width > kCaptureWidth || height > kCaptureHeight) {
        auto scaledBuffer = webrtc::I420Buffer::Create(kCaptureWidth, kCaptureHeight);
        scaledBuffer->ScaleFrom(*i420Buffer);
        outputBuffer = scaledBuffer;
        if (count == 1) {
            VCLOG("Scaled %{public}dx%{public}d -> %{public}dx%{public}d", width, height, kCaptureWidth, kCaptureHeight);
        }
    }

    // Build WebRTC frame
    auto timestamp = std::chrono::duration_cast<std::chrono::microseconds>(
        std::chrono::steady_clock::now().time_since_epoch()).count();

    webrtc::VideoRotation rotation = webrtc::kVideoRotation_0;
    if (isFrontCamera_) {
        rotation = webrtc::kVideoRotation_270;
    } else {
        rotation = webrtc::kVideoRotation_90;
    }

    webrtc::VideoFrame frame = webrtc::VideoFrame::Builder()
        .set_video_frame_buffer(outputBuffer)
        .set_timestamp_us(timestamp)
        .set_rotation(rotation)
        .build();

    if (sink_) {
        sink_->OnFrame(frame);
    }

    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (uncroppedSink_) {
            uncroppedSink_->OnFrame(frame);
        }
    }
}

/* ==================== Camera Initialization ==================== */

bool OhosVideoCapturerInterface::tryInitCamera(const std::string& deviceId) {
    if (!loadCameraAPI()) {
        VCLOG("tryInitCamera: Camera API not available, using test pattern");
        return false;
    }

    VCLOG("tryInitCamera: initializing camera (device='%{public}s')", deviceId.c_str());

    // 1. Get Camera Manager
    int32_t ret = g_cam.getCameraManager(&cameraManager_);
    if (ret != CAM_OK || !cameraManager_) {
        VCLOG("  GetCameraManager failed: %{public}d", ret);
        return false;
    }
    VCLOG("  CameraManager obtained");

    // 2. Enumerate cameras and find front/back
    CamDevice* devices = nullptr;
    uint32_t deviceCount = 0;
    ret = g_cam.getSupportedCameras(cameraManager_, &devices, &deviceCount);
    if (ret != CAM_OK || !devices || deviceCount == 0) {
        VCLOG("  GetSupportedCameras failed: ret=%{public}d count=%{public}u", ret, deviceCount);
        destroyCamera();
        return false;
    }

    VCLOG("  Found %{public}u cameras", deviceCount);

    CamDevice* targetDevice = nullptr;
    int targetPosition = isFrontCamera_ ? CAM_POS_FRONT : CAM_POS_BACK;

    for (uint32_t i = 0; i < deviceCount; i++) {
        VCLOG("    Camera[%{public}u]: id=%{public}s pos=%{public}d type=%{public}d",
              i, devices[i].cameraId ? devices[i].cameraId : "(null)",
              devices[i].cameraPosition, devices[i].cameraType);
        if (devices[i].cameraPosition == targetPosition) {
            targetDevice = &devices[i];
        }
    }

    if (!targetDevice && deviceCount > 0) {
        VCLOG("  Target camera position %{public}d not found, using first camera", targetPosition);
        targetDevice = &devices[0];
    }

    if (!targetDevice) {
        VCLOG("  No camera device found");
        g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);
        destroyCamera();
        return false;
    }

    VCLOG("  Selected camera: id=%{public}s pos=%{public}d",
          targetDevice->cameraId ? targetDevice->cameraId : "(null)",
          targetDevice->cameraPosition);

    // 3. Get output capability to find preview profile — pick closest to 640x480
    CamOutputCapability* capability = nullptr;
    ret = g_cam.getOutputCapability(cameraManager_, targetDevice, &capability);
    if (ret != CAM_OK || !capability) {
        VCLOG("  GetOutputCapability failed: %{public}d", ret);
        g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);
        destroyCamera();
        return false;
    }

    VCLOG("  Preview profiles: %{public}u", capability->previewProfilesSize);

    CamProfile* bestProfile = nullptr;
    int bestDist = INT32_MAX;
    for (uint32_t i = 0; i < capability->previewProfilesSize; i++) {
        CamProfile* p = capability->previewProfiles[i];
        if (!p) continue;
        VCLOG("    Profile[%{public}u]: fmt=%{public}d %{public}ux%{public}u",
              i, p->format, p->size.width, p->size.height);
        if (p->format == CAM_FMT_YUV_420_SP) {
            // Pick the profile closest to kCaptureWidth x kCaptureHeight
            // but at least as large (prefer slightly larger over too small)
            int dw = (int)p->size.width - kCaptureWidth;
            int dh = (int)p->size.height - kCaptureHeight;
            int dist = (dw < 0 ? -dw * 4 : dw) + (dh < 0 ? -dh * 4 : dh);
            if (dist < bestDist) {
                bestDist = dist;
                bestProfile = p;
            }
        }
    }

    if (!bestProfile && capability->previewProfilesSize > 0) {
        bestProfile = capability->previewProfiles[0];
        VCLOG("  No YUV_420_SP profile found, using first profile");
    }

    if (!bestProfile) {
        VCLOG("  No preview profiles available");
        g_cam.deleteOutputCapability(cameraManager_, capability);
        g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);
        destroyCamera();
        return false;
    }

    uint32_t profileW = bestProfile->size.width;
    uint32_t profileH = bestProfile->size.height;
    VCLOG("  Using profile: fmt=%{public}d %{public}ux%{public}u", bestProfile->format, profileW, profileH);

    // 4. Create ImageReceiver matching the selected profile size
    void* recvOptions = nullptr;
    ret = g_cam.recvOptionsCreate(&recvOptions);
    if (ret != 0 || !recvOptions) {
        VCLOG("  ReceiverOptions create failed: %{public}d", ret);
        g_cam.deleteOutputCapability(cameraManager_, capability);
        g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);
        destroyCamera();
        return false;
    }

    ImgSize imgSize = { profileW, profileH };
    g_cam.recvOptionsSetSize(recvOptions, imgSize);
    g_cam.recvOptionsSetCapacity(recvOptions, 8);

    ret = g_cam.recvCreate(recvOptions, &imageReceiver_);
    g_cam.recvOptionsRelease(recvOptions);
    if (ret != 0 || !imageReceiver_) {
        VCLOG("  ImageReceiver create failed: %{public}d", ret);
        g_cam.deleteOutputCapability(cameraManager_, capability);
        g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);
        destroyCamera();
        return false;
    }
    VCLOG("  ImageReceiver created (%{public}ux%{public}u)", profileW, profileH);

    ret = g_cam.recvOn(imageReceiver_, OhosVideoCapturerInterface::onImageAvailable);
    if (ret != 0) {
        VCLOG("  ImageReceiver callback registration failed: %{public}d", ret);
    }

    uint64_t surfaceId = 0;
    ret = g_cam.recvGetSurfaceId(imageReceiver_, &surfaceId);
    if (ret != 0) {
        VCLOG("  GetSurfaceId failed: %{public}d", ret);
        g_cam.deleteOutputCapability(cameraManager_, capability);
        g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);
        destroyCamera();
        return false;
    }

    char surfaceIdStr[32];
    snprintf(surfaceIdStr, sizeof(surfaceIdStr), "%lu", (unsigned long)surfaceId);
    VCLOG("  SurfaceId: %{public}s", surfaceIdStr);

    // 5. Create camera input and open
    ret = g_cam.createCameraInput(cameraManager_, targetDevice, &cameraInput_);
    if (ret != CAM_OK || !cameraInput_) {
        VCLOG("  CreateCameraInput failed: %{public}d", ret);
        g_cam.deleteOutputCapability(cameraManager_, capability);
        g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);
        destroyCamera();
        return false;
    }

    ret = g_cam.inputOpen(cameraInput_);
    if (ret != CAM_OK) {
        VCLOG("  CameraInput_Open failed: %{public}d (permission issue?)", ret);
        g_cam.deleteOutputCapability(cameraManager_, capability);
        g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);
        destroyCamera();
        return false;
    }
    VCLOG("  Camera input opened");

    // 6. Create preview output with surfaceId from ImageReceiver
    ret = g_cam.createPreviewOutput(cameraManager_, bestProfile, surfaceIdStr, &previewOutput_);
    if (ret != CAM_OK || !previewOutput_) {
        VCLOG("  CreatePreviewOutput failed: %{public}d", ret);
        g_cam.deleteOutputCapability(cameraManager_, capability);
        g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);
        destroyCamera();
        return false;
    }
    VCLOG("  Preview output created");

    // 7. Create capture session and configure
    ret = g_cam.createCaptureSession(cameraManager_, &captureSession_);
    if (ret != CAM_OK || !captureSession_) {
        VCLOG("  CreateCaptureSession failed: %{public}d", ret);
        g_cam.deleteOutputCapability(cameraManager_, capability);
        g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);
        destroyCamera();
        return false;
    }

    ret = g_cam.sessionBeginConfig(captureSession_);
    if (ret != CAM_OK) {
        VCLOG("  BeginConfig failed: %{public}d", ret);
        g_cam.deleteOutputCapability(cameraManager_, capability);
        g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);
        destroyCamera();
        return false;
    }

    ret = g_cam.sessionAddInput(captureSession_, cameraInput_);
    if (ret != CAM_OK) {
        VCLOG("  AddInput failed: %{public}d", ret);
    }

    ret = g_cam.sessionAddPreviewOutput(captureSession_, previewOutput_);
    if (ret != CAM_OK) {
        VCLOG("  AddPreviewOutput failed: %{public}d", ret);
    }

    ret = g_cam.sessionCommitConfig(captureSession_);
    if (ret != CAM_OK) {
        VCLOG("  CommitConfig failed: %{public}d", ret);
        g_cam.deleteOutputCapability(cameraManager_, capability);
        g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);
        destroyCamera();
        return false;
    }
    VCLOG("  Capture session configured and committed");

    // Clean up device/capability lists (session holds references)
    g_cam.deleteOutputCapability(cameraManager_, capability);
    g_cam.deleteSupportedCameras(cameraManager_, devices, deviceCount);

    VCLOG("=== Camera initialization complete ===");
    return true;
}

void OhosVideoCapturerInterface::destroyCamera() {
    pthread_mutex_lock(&g_capturer_mutex);
    if (g_activeCapturer == this) g_activeCapturer = nullptr;
    pthread_mutex_unlock(&g_capturer_mutex);

    if (g_cam.loaded) {
        if (captureSession_) {
            g_cam.sessionStop(captureSession_);
            g_cam.sessionRelease(captureSession_);
            captureSession_ = nullptr;
        }
        if (previewOutput_) {
            g_cam.previewOutputRelease(previewOutput_);
            previewOutput_ = nullptr;
        }
        if (cameraInput_) {
            g_cam.inputClose(cameraInput_);
            g_cam.inputRelease(cameraInput_);
            cameraInput_ = nullptr;
        }
        if (imageReceiver_) {
            g_cam.recvRelease(imageReceiver_);
            imageReceiver_ = nullptr;
        }
        if (cameraManager_) {
            g_cam.deleteCameraManager(cameraManager_);
            cameraManager_ = nullptr;
        }
    }
    cameraAvailable_ = false;
    cameraFrameCount_.store(0);
    VCLOG("Camera resources destroyed");
}

/* ==================== Capture Thread (test pattern fallback) ==================== */

void OhosVideoCapturerInterface::startCaptureThread() {
    if (running_.load()) return;

    running_.store(true);
    captureThread_ = std::thread(&OhosVideoCapturerInterface::captureLoop, this);
    VCLOG("Capture thread started (test-pattern mode)");
}

void OhosVideoCapturerInterface::stopCaptureThread() {
    if (!running_.load()) return;

    running_.store(false);
    if (captureThread_.joinable()) {
        captureThread_.join();
    }
    VCLOG("Capture thread stopped");
}

void OhosVideoCapturerInterface::captureLoop() {
    VCLOG("captureLoop enter (fps=%{public}d, %{public}dx%{public}d)",
          kCaptureFps, kCaptureWidth, kCaptureHeight);

    const auto frameInterval = std::chrono::microseconds(1000000 / kCaptureFps);
    int frameIndex = 0;

    while (running_.load()) {
        auto start = std::chrono::steady_clock::now();

        if (active_.load()) {
            generateTestFrame(frameIndex);
            frameIndex++;
        }

        auto elapsed = std::chrono::steady_clock::now() - start;
        auto sleepTime = frameInterval - elapsed;
        if (sleepTime > std::chrono::microseconds(0)) {
            std::this_thread::sleep_for(sleepTime);
        }
    }

    VCLOG("captureLoop exit (generated %{public}d frames)", frameIndex);
}

/* ==================== Test Pattern Generator ==================== */

void OhosVideoCapturerInterface::generateTestFrame(int frameIndex) {
    if (frameIndex == 0 || frameIndex % 100 == 0) {
        VCLOG("generateTestFrame #%{public}d (%{public}dx%{public}d @%{public}dfps, sink=%{public}p)",
              frameIndex, kCaptureWidth, kCaptureHeight, kCaptureFps, (void*)sink_);
    }
    const int width = kCaptureWidth;
    const int height = kCaptureHeight;

    auto i420Buffer = webrtc::I420Buffer::Create(width, height);

    uint8_t* yPlane = i420Buffer->MutableDataY();
    uint8_t* uPlane = i420Buffer->MutableDataU();
    uint8_t* vPlane = i420Buffer->MutableDataV();
    int yStride = i420Buffer->StrideY();
    int uStride = i420Buffer->StrideU();
    int vStride = i420Buffer->StrideV();

    struct YUVColor { uint8_t y, u, v; };
    static const YUVColor bars[] = {
        {235, 128, 128},  // white
        {210, 16,  146},  // yellow
        {170, 166, 16},   // cyan
        {145, 54,  34},   // green
        {106, 202, 222},  // magenta
        {81,  90,  240},  // red
        {41,  240, 110},  // blue
    };
    static const int numBars = sizeof(bars) / sizeof(bars[0]);

    int barWidth = width / numBars;
    int indicatorY = (frameIndex * 4) % height;
    bool mirror = !isFrontCamera_;

    for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
            int drawX = mirror ? (width - 1 - x) : x;
            int barIdx = drawX / barWidth;
            if (barIdx >= numBars) barIdx = numBars - 1;

            bool isIndicator = (y >= indicatorY && y < indicatorY + 4);

            uint8_t yVal, uVal, vVal;
            if (isIndicator) {
                yVal = 235; uVal = 128; vVal = 128;
            } else {
                yVal = bars[barIdx].y;
                uVal = bars[barIdx].u;
                vVal = bars[barIdx].v;
            }

            yPlane[y * yStride + x] = yVal;
            if ((y & 1) == 0 && (x & 1) == 0) {
                int uvY = y / 2;
                int uvX = x / 2;
                uPlane[uvY * uStride + uvX] = uVal;
                vPlane[uvY * vStride + uvX] = vVal;
            }
        }
    }

    auto timestamp = std::chrono::duration_cast<std::chrono::microseconds>(
        std::chrono::steady_clock::now().time_since_epoch()).count();

    webrtc::VideoFrame frame = webrtc::VideoFrame::Builder()
        .set_video_frame_buffer(i420Buffer)
        .set_timestamp_us(timestamp)
        .set_rotation(webrtc::kVideoRotation_0)
        .build();

    if (sink_) {
        sink_->OnFrame(frame);
    }

    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (uncroppedSink_) {
            uncroppedSink_->OnFrame(frame);
        }
    }
}

}  // namespace tgcalls

#endif /* TGCALLS_HAS_WEBRTC */
