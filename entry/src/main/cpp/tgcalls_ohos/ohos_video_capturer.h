/**
 * ohos_video_capturer.h — OpenHarmony Video Capturer for tgcalls
 *
 * Implements VideoCapturerInterface using OHOS Camera Kit (via dlopen).
 * Falls back to generating test pattern frames when camera is unavailable.
 *
 * Architecture mirrors ohos_audio_device.h/cpp:
 *   - Camera API loaded at runtime via dlopen("libohcamera.so")
 *   - No link-time dependency on camera libraries
 *   - Stub mode generates colored test patterns for pipeline testing
 *
 * VCALL-1 — Video Call Feature
 */

#ifndef OHOS_VIDEO_CAPTURER_H
#define OHOS_VIDEO_CAPTURER_H

#ifdef TGCALLS_HAS_WEBRTC

#include "VideoCapturerInterface.h"
#include "VideoCaptureInterface.h"
#include "platform/PlatformInterface.h"
#include "api/video/video_frame.h"
#include "api/video/i420_buffer.h"
#include "api/media_stream_interface.h"
#include "pc/video_track_source.h"
#include "media/base/video_broadcaster.h"

#include <thread>
#include <mutex>
#include <atomic>
#include <string>
#include <functional>

namespace tgcalls {

/**
 * OhosVideoTrackSource — Video track source that receives frames from capturer.
 *
 * Uses rtc::VideoBroadcaster to distribute frames to all WebRTC sinks
 * (encoder, local preview, etc.). Follows the TDesktop pattern.
 */
class OhosVideoTrackSource : public webrtc::VideoTrackSource {
public:
    OhosVideoTrackSource();
    ~OhosVideoTrackSource() override;

    rtc::VideoSinkInterface<webrtc::VideoFrame>* sink() {
        return &broadcaster_;
    }

protected:
    rtc::VideoSourceInterface<webrtc::VideoFrame>* source() override {
        return &broadcaster_;
    }

private:
    rtc::VideoBroadcaster broadcaster_;
};

/**
 * OhosVideoCapturerInterface — Platform video capturer for OHOS.
 *
 * Tries to use OHOS Camera Kit via dlopen. When camera is unavailable
 * (emulator, missing permissions, missing library), generates I420 test
 * pattern frames (colored vertical bars with moving indicator).
 *
 * Implements tgcalls::VideoCapturerInterface.
 */
class OhosVideoCapturerInterface : public VideoCapturerInterface {
public:
    OhosVideoCapturerInterface(
        rtc::VideoSinkInterface<webrtc::VideoFrame>* sink,
        std::string deviceId,
        std::function<void(VideoState)> stateUpdated,
        std::function<void(PlatformCaptureInfo)> captureInfoUpdated);

    ~OhosVideoCapturerInterface() override;

    void setState(VideoState state) override;
    void setPreferredCaptureAspectRatio(float aspectRatio) override;
    void setUncroppedOutput(
        std::shared_ptr<rtc::VideoSinkInterface<webrtc::VideoFrame>> sink) override;
    int getRotation() override;

    void switchDevice(const std::string& deviceId);

    static void onImageAvailable(void* receiver);

private:
    void startCaptureThread();
    void stopCaptureThread();
    void captureLoop();
    void generateTestFrame(int frameIndex);
    bool tryInitCamera(const std::string& deviceId);
    void destroyCamera();

    void processCameraFrame();

    rtc::VideoSinkInterface<webrtc::VideoFrame>* sink_;
    std::function<void(VideoState)> stateUpdated_;
    std::function<void(PlatformCaptureInfo)> captureInfoUpdated_;

    std::shared_ptr<rtc::VideoSinkInterface<webrtc::VideoFrame>> uncroppedSink_;

    std::atomic<bool> running_{false};
    std::atomic<bool> active_{false};
    std::thread captureThread_;
    std::mutex mutex_;

    std::string currentDeviceId_;
    int rotation_ = 0;
    float preferredAspectRatio_ = 0.0f;

    bool cameraAvailable_ = false;
    bool isFrontCamera_ = true;

    // Camera session objects (opaque pointers, managed via dlsym'd functions)
    void* cameraManager_ = nullptr;
    void* cameraInput_ = nullptr;
    void* captureSession_ = nullptr;
    void* previewOutput_ = nullptr;
    void* imageReceiver_ = nullptr;

    std::atomic<int> cameraFrameCount_{0};

    static constexpr int kCaptureWidth = 640;
    static constexpr int kCaptureHeight = 480;
    static constexpr int kCaptureFps = 30;
};

}  // namespace tgcalls

#endif /* TGCALLS_HAS_WEBRTC */

#endif /* OHOS_VIDEO_CAPTURER_H */
