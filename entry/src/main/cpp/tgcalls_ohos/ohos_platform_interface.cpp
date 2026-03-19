/**
 * ohos_platform_interface.cpp — OHOS PlatformInterface for tgcalls
 *
 * Provides the mandatory tgcalls::CreatePlatformInterface() factory.
 * VCALL-1: Now returns real OhosVideoCapturerInterface + OhosVideoTrackSource
 * instead of nullptr, enabling video capture during calls.
 */

#include "platform/PlatformInterface.h"
#include "media/engine/internal_encoder_factory.h"
#include "media/engine/internal_decoder_factory.h"
#include "ohos_video_capturer.h"

#include <hilog/log.h>

#define PLAT_LOG_DOMAIN 0
#define PLAT_LOG_TAG "OhosPlatform"
#define PLOG(fmt, ...) OH_LOG_Print(LOG_APP, LOG_INFO, PLAT_LOG_DOMAIN, PLAT_LOG_TAG, fmt, ##__VA_ARGS__)

namespace tgcalls {

class OhosPlatformInterface : public PlatformInterface {
public:
    std::unique_ptr<webrtc::VideoEncoderFactory> makeVideoEncoderFactory(
            bool /*preferHardwareEncoding*/, bool /*isScreencast*/) override {
        return std::make_unique<webrtc::InternalEncoderFactory>();
    }

    std::unique_ptr<webrtc::VideoDecoderFactory> makeVideoDecoderFactory() override {
        return std::make_unique<webrtc::InternalDecoderFactory>();
    }

    bool supportsEncoding(const std::string& codecName) override {
        return codecName == "VP8" || codecName == "VP9" || codecName == "H264";
    }

    webrtc::scoped_refptr<webrtc::VideoTrackSourceInterface> makeVideoSource(
            rtc::Thread* /*signalingThread*/, rtc::Thread* /*workerThread*/) override {
        PLOG("makeVideoSource: creating OhosVideoTrackSource");
        return rtc::make_ref_counted<OhosVideoTrackSource>();
    }

    void adaptVideoSource(
            webrtc::scoped_refptr<webrtc::VideoTrackSourceInterface> /*videoSource*/,
            int /*width*/, int /*height*/, int /*fps*/) override {
    }

    std::unique_ptr<VideoCapturerInterface> makeVideoCapturer(
            webrtc::scoped_refptr<webrtc::VideoTrackSourceInterface> source,
            std::string deviceId,
            std::function<void(VideoState)> stateUpdated,
            std::function<void(PlatformCaptureInfo)> captureInfoUpdated,
            std::shared_ptr<PlatformContext> /*platformContext*/,
            std::pair<int, int>& outResolution) override {

        PLOG("makeVideoCapturer (deviceId='%{public}s')", deviceId.c_str());

        outResolution = {640, 480};

        auto* trackSource = static_cast<OhosVideoTrackSource*>(source.get());
        auto* sink = trackSource->sink();

        auto capturer = std::make_unique<OhosVideoCapturerInterface>(
            sink,
            std::move(deviceId),
            std::move(stateUpdated),
            std::move(captureInfoUpdated));

        PLOG("makeVideoCapturer: OhosVideoCapturerInterface created");
        return capturer;
    }
};

std::unique_ptr<PlatformInterface> CreatePlatformInterface() {
    PLOG("Creating OHOS PlatformInterface (with video capturer support)");
    return std::make_unique<OhosPlatformInterface>();
}

}  // namespace tgcalls
