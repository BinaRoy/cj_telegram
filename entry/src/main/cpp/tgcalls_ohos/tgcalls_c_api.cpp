/**
 * tgcalls_c_api.cpp — C wrapper implementation for tgcalls
 *
 * Two compilation modes:
 *
 * 1. Stub mode (default): simulates call state transitions.
 * 2. Full mode (TGCALLS_HAS_WEBRTC): wraps real tgcalls::Instance + WebRTC.
 *
 * Phase K7 — VoIP Media Layer
 */

#include "tgcalls_c_api.h"

#include <stdlib.h>
#include <string.h>
#include <stdio.h>

/* OHOS Hilog — visible in device log (unlike fprintf(stderr)) */
#include <hilog/log.h>
#define TGCALLS_LOG_DOMAIN 0
#define TGCALLS_LOG_TAG "tgcalls"
#define TGLOG(fmt, ...) OH_LOG_Print(LOG_APP, LOG_INFO, TGCALLS_LOG_DOMAIN, TGCALLS_LOG_TAG, fmt, ##__VA_ARGS__)

/* ==================== Stub Implementation ==================== */

#ifndef TGCALLS_HAS_WEBRTC
/* Stub mode: simulate call behavior without real WebRTC */

#include <pthread.h>
#include <unistd.h>

struct TgCallsInstance {
    TgCallsCallbacks callbacks;
    TgCallsConfig config_copy;
    bool is_running;
    bool is_muted;
    TgCallsState current_state;
    pthread_t state_thread;
    uint8_t encryption_key[256];
};

static void* state_transition_thread(void* arg) {
    TgCallsInstance* inst = (TgCallsInstance*)arg;

    inst->current_state = TGCALLS_STATE_WAIT_INIT;
    if (inst->callbacks.state_cb)
        inst->callbacks.state_cb(inst->callbacks.user_data, TGCALLS_STATE_WAIT_INIT);

    usleep(500000);
    if (!inst->is_running) return NULL;

    inst->current_state = TGCALLS_STATE_WAIT_INIT_ACK;
    if (inst->callbacks.state_cb)
        inst->callbacks.state_cb(inst->callbacks.user_data, TGCALLS_STATE_WAIT_INIT_ACK);

    usleep(1000000);
    if (!inst->is_running) return NULL;

    inst->current_state = TGCALLS_STATE_ESTABLISHED;
    if (inst->callbacks.state_cb)
        inst->callbacks.state_cb(inst->callbacks.user_data, TGCALLS_STATE_ESTABLISHED);

    if (inst->callbacks.signal_bars_cb)
        inst->callbacks.signal_bars_cb(inst->callbacks.user_data, 4);

    while (inst->is_running) {
        usleep(2000000);
    }
    return NULL;
}

TgCallsInstance* tgcalls_create(const TgCallsConfig* config,
                                 const TgCallsCallbacks* callbacks) {
    if (!config || !callbacks || !config->encryption_key) return NULL;

    TgCallsInstance* inst = (TgCallsInstance*)calloc(1, sizeof(TgCallsInstance));
    if (!inst) return NULL;

    inst->callbacks = *callbacks;
    inst->is_running = true;
    inst->is_muted = false;
    inst->current_state = TGCALLS_STATE_WAIT_INIT;

    if (config->encryption_key_size >= 256)
        memcpy(inst->encryption_key, config->encryption_key, 256);

    fprintf(stderr, "[tgcalls_stub] Created (outgoing=%d, version=%s, "
            "rtc=%d, ep=%d, layer=%d)\n",
            config->is_outgoing,
            config->version ? config->version : "?",
            config->rtc_server_count, config->endpoint_count, config->max_layer);

    pthread_create(&inst->state_thread, NULL, state_transition_thread, inst);
    return inst;
}

void tgcalls_destroy(TgCallsInstance* instance) {
    if (!instance) return;
    instance->is_running = false;
    pthread_join(instance->state_thread, NULL);
    fprintf(stderr, "[tgcalls_stub] Destroyed\n");
    free(instance);
}

void tgcalls_receive_signaling(TgCallsInstance* instance,
                                const uint8_t* data, int size) {
    if (!instance || !data) return;
    fprintf(stderr, "[tgcalls_stub] Signaling %d bytes (discarded)\n", size);
}

void tgcalls_set_mute(TgCallsInstance* instance, bool muted) {
    if (instance) instance->is_muted = muted;
}

void tgcalls_set_network_type(TgCallsInstance* instance, TgCallsNetworkType type) {
    (void)instance; (void)type;
}

void tgcalls_set_low_battery(TgCallsInstance* instance, bool is_low) {
    (void)instance; (void)is_low;
}

void tgcalls_set_input_volume(TgCallsInstance* instance, float volume) {
    (void)instance; (void)volume;
}

void tgcalls_set_output_volume(TgCallsInstance* instance, float volume) {
    (void)instance; (void)volume;
}

void tgcalls_set_speaker(bool speaker) {
    (void)speaker;
}

void tgcalls_stop(TgCallsInstance* instance) {
    if (!instance) return;
    instance->is_running = false;
    if (instance->callbacks.state_cb)
        instance->callbacks.state_cb(instance->callbacks.user_data, TGCALLS_STATE_FAILED);
}

void tgcalls_set_video_enabled(TgCallsInstance*, bool) {}
void tgcalls_set_video_aspect(TgCallsInstance*, float) {}
void tgcalls_set_video_output(TgCallsInstance*, TgCallsVideoFrameCallback, void*) {}
void tgcalls_switch_camera(TgCallsInstance*, const char*) {}
void tgcalls_set_remote_media_state_cb(TgCallsInstance*, TgCallsRemoteMediaStateCallback, void*) {}
void tgcalls_set_local_video_output(TgCallsInstance*, TgCallsVideoFrameCallback, void*) {}

char* tgcalls_get_debug_info(TgCallsInstance*) {
    const char* s = "{\"mode\":\"stub\"}";
    char* r = (char*)malloc(strlen(s) + 1);
    if (r) strcpy(r, s);
    return r;
}

char* tgcalls_get_last_error(TgCallsInstance*) { return NULL; }
void  tgcalls_free_string(char* s) { free(s); }

char* tgcalls_get_versions(void) {
    const char* v = "12.0.0,11.0.0,10.0.0";
    char* r = (char*)malloc(strlen(v) + 1);
    if (r) strcpy(r, v);
    return r;
}

int32_t tgcalls_get_max_layer(void) { return 92; }

#else
/* ==================== Real WebRTC Implementation ==================== */

#include "ohos_adm.h"
#include "ohos_audio_device.h"

#include "tgcalls/Instance.h"
#include "tgcalls/InstanceImpl.h"
#include "tgcalls/StaticThreads.h"
#include "tgcalls/VideoCaptureInterface.h"
#include "v2/InstanceV2Impl.h"
#include "v2/InstanceV2ReferenceImpl.h"

#include "api/scoped_refptr.h"
#include "api/video/video_frame.h"
#include "api/video/video_sink_interface.h"
#include "api/video/i420_buffer.h"
#include "rtc_base/logging.h"
#include "rtc_base/thread.h"

#include <mutex>
#include <memory>
#include <array>
#include <thread>
#include <chrono>
#include <future>
#include <pthread.h>

#include "libyuv/convert_argb.h"
#include "libyuv/rotate_argb.h"

/* Register ALL protocol versions — matching Telegram-iOS
 * (OngoingCallThreadLocalContext.mm ensureRegisteredImplementations)
 *
 * InstanceImpl             → "2.7.7", "5.0.0"          (legacy v1)
 * InstanceV2Impl           → "7.0.0" ~ "13.0.0"        (modern v2)
 * InstanceV2ReferenceImpl  → "10.0.0", "11.0.0"        (reference impl)
 *
 * The .so is now loaded via dlopen at runtime (not as DT_NEEDED at startup),
 * so the large relocation count no longer causes musl linker crashes.
 */
namespace tgcalls {
    static bool _reg1 = Register<InstanceImpl>();
    static bool _reg2 = Register<InstanceV2Impl>();
    static bool _reg3 = Register<InstanceV2ReferenceImpl>();
}

/**
 * VideoFrameSinkAdapter — bridges WebRTC VideoSinkInterface to C callback.
 *
 * Receives webrtc::VideoFrame (I420), converts to BGRA8888 via libyuv,
 * and forwards the BGRA pixel data to the registered callback.
 * The Cangjie side can create a PixelMap directly without any conversion.
 */
class VideoFrameSinkAdapter : public rtc::VideoSinkInterface<webrtc::VideoFrame> {
public:
    VideoFrameSinkAdapter(TgCallsVideoFrameCallback cb, void* ud, const char* tag)
        : callback_(cb), userData_(ud), tag_(tag ? tag : "unknown") {}

    void OnFrame(const webrtc::VideoFrame& frame) override {
        if (!callback_) return;

        auto buffer = frame.video_frame_buffer()->ToI420();
        if (!buffer) return;

        int srcW = buffer->width();
        int srcH = buffer->height();
        int rotation = static_cast<int>(frame.rotation());

        frameCount_++;

        int bgraSize = srcW * srcH * 4;
        bgraData_.resize(bgraSize);

        int ret = libyuv::I420ToARGB(
            buffer->DataY(), buffer->StrideY(),
            buffer->DataU(), buffer->StrideU(),
            buffer->DataV(), buffer->StrideV(),
            bgraData_.data(), srcW * 4,
            srcW, srcH);

        if (ret != 0) return;

        int outW = srcW, outH = srcH;
        const uint8_t* outData = bgraData_.data();
        int outSize = bgraSize;

        if (rotation != 0) {
            if (rotation == 90 || rotation == 270) {
                outW = srcH;
                outH = srcW;
            }
            outSize = outW * outH * 4;
            rotatedData_.resize(outSize);

            libyuv::ARGBRotate(
                bgraData_.data(), srcW * 4,
                rotatedData_.data(), outW * 4,
                srcW, srcH,
                static_cast<libyuv::RotationMode>(rotation));

            outData = rotatedData_.data();
        }

        // Diagnostic: paint a 10x10 RED block at top-left and a 10x10 GREEN block at (outW-10, 0)
        // If PiP shows red top-left and green top-right → PixelMap stride is correct
        // If they appear elsewhere → stride/dimension mismatch
        if (frameCount_ <= 200) {
            uint8_t* out = const_cast<uint8_t*>(outData);
            for (int dy = 0; dy < 10 && dy < outH; dy++) {
                for (int dx = 0; dx < 10 && dx < outW; dx++) {
                    int idx = (dy * outW + dx) * 4;
                    out[idx] = 0; out[idx+1] = 0; out[idx+2] = 255; out[idx+3] = 255;
                }
                for (int dx = outW - 10; dx < outW; dx++) {
                    int idx = (dy * outW + dx) * 4;
                    out[idx] = 0; out[idx+1] = 255; out[idx+2] = 0; out[idx+3] = 255;
                }
            }
        }

        callback_(userData_, outData, outSize, outW, outH);
    }

private:
    TgCallsVideoFrameCallback callback_;
    void* userData_;
    std::string tag_;
    int frameCount_ = 0;
    std::vector<uint8_t> bgraData_;
    std::vector<uint8_t> rotatedData_;
};

struct TgCallsInstance {
    std::unique_ptr<tgcalls::Instance> instance;
    TgCallsCallbacks callbacks;
    std::mutex mutex;
    bool stopped = false;
    std::atomic<bool> first_state_received{false};

    std::shared_ptr<tgcalls::VideoCaptureInterface> videoCapture;
    std::shared_ptr<VideoFrameSinkAdapter> remoteVideoSink;
    std::shared_ptr<VideoFrameSinkAdapter> localVideoSink;

    TgCallsRemoteMediaStateCallback remoteMediaStateCb = nullptr;
    void* remoteMediaStateUd = nullptr;
};

/* ── Map C enums to tgcalls enums ─────────────────────────────── */

static tgcalls::NetworkType mapNetworkType(TgCallsNetworkType t) {
    switch (t) {
        case TGCALLS_NETWORK_GPRS: return tgcalls::NetworkType::Gprs;
        case TGCALLS_NETWORK_EDGE: return tgcalls::NetworkType::Edge;
        case TGCALLS_NETWORK_3G:   return tgcalls::NetworkType::ThirdGeneration;
        case TGCALLS_NETWORK_HSPA: return tgcalls::NetworkType::Hspa;
        case TGCALLS_NETWORK_LTE:  return tgcalls::NetworkType::Lte;
        case TGCALLS_NETWORK_WIFI: return tgcalls::NetworkType::WiFi;
        default: return tgcalls::NetworkType::WiFi;
    }
}

static tgcalls::DataSaving mapDataSaving(TgCallsDataSaving ds) {
    switch (ds) {
        case TGCALLS_DATA_SAVING_MOBILE: return tgcalls::DataSaving::Mobile;
        case TGCALLS_DATA_SAVING_ALWAYS: return tgcalls::DataSaving::Always;
        default: return tgcalls::DataSaving::Never;
    }
}

/* ── Create / Destroy ─────────────────────────────────────────── */

TgCallsInstance* tgcalls_create(const TgCallsConfig* config,
                                 const TgCallsCallbacks* callbacks) {
    if (!config || !callbacks || !config->encryption_key) return NULL;
    if (config->encryption_key_size < 256) {
        TGLOG("[tgcalls] Key too short: %{public}d", config->encryption_key_size);
        return NULL;
    }

    auto inst = new TgCallsInstance();
    inst->callbacks = *callbacks;

    /* Build encryption key */
    auto key = std::make_shared<std::array<uint8_t, 256>>();
    memcpy(key->data(), config->encryption_key, 256);

    /* Build Descriptor (EncryptionKey has no default ctor, init inline) */
    tgcalls::Descriptor desc{
        .encryptionKey = tgcalls::EncryptionKey(key, config->is_outgoing),
    };
    desc.version = config->version ? config->version : "12.0.0";

    /* Config */
    desc.config.initializationTimeout = config->init_timeout > 0 ? config->init_timeout : 30.0;
    desc.config.receiveTimeout = config->recv_timeout > 0 ? config->recv_timeout : 10.0;
    desc.config.dataSaving = mapDataSaving(config->data_saving);
    desc.config.enableP2P = config->allow_p2p;
    desc.config.allowTCP = config->allow_tcp;
    desc.config.enableStunMarking = config->enable_stun_marking;
    desc.config.enableAEC = true;
    desc.config.enableNS = true;
    desc.config.enableAGC = true;
    desc.config.maxApiLayer = config->max_layer > 0 ? config->max_layer : 92;
    if (config->log_path)
        desc.config.logPath.data = config->log_path;

    /*
     * CRITICAL FIX: Disable SCTP signaling for V3 (version 12.0.0 / 13.0.0).
     *
     * V3 defaults to SignalingSctpConnection which wraps signaling data in SCTP
     * framing over the MTProto channel. However, the peer (standard Telegram iOS/
     * Android client) may use ExternalSignalingConnection (no SCTP framing),
     * This is no longer needed: signalingProtocolVersion now returns V2 for
     * all versions >= 8.0.0, which uses prepareForSendingRawMessage/
     * handleIncomingRawPacket and ExternalSignalingConnection (no SCTP).
     * The custom parameter is kept empty.
     */
    desc.config.customParameters = "";

    /* Network type */
    desc.initialNetworkType = mapNetworkType(config->initial_network_type);

    /* RTC servers */
    for (int i = 0; i < config->rtc_server_count; i++) {
        auto& s = config->rtc_servers[i];
        tgcalls::RtcServer rs;
        rs.id = static_cast<uint8_t>(s.id & 0xFF);
        rs.host = s.host ? s.host : "";
        rs.port = s.port;
        rs.login = s.username ? s.username : "";
        rs.password = s.password ? s.password : "";
        rs.isTurn = s.is_turn;
        rs.isTcp = s.is_tcp;
        desc.rtcServers.push_back(rs);
    }

    /* Legacy endpoints */
    for (int i = 0; i < config->endpoint_count; i++) {
        auto& e = config->endpoints[i];
        tgcalls::Endpoint ep;
        ep.endpointId = e.id;
        ep.host.ipv4 = e.ip ? e.ip : "";
        ep.host.ipv6 = e.ipv6 ? e.ipv6 : "";
        ep.port = e.port;
        ep.type = tgcalls::EndpointType::UdpRelay;
        memcpy(ep.peerTag, e.peer_tag, 16);
        desc.endpoints.push_back(ep);
    }

    /* Callbacks */
    void* ud = callbacks->user_data;

    desc.stateUpdated = [inst, ud](tgcalls::State state) {
        inst->first_state_received.store(true);
        std::lock_guard<std::mutex> lock(inst->mutex);
        if (inst->stopped) {
            TGLOG("[tgcalls] stateUpdated: instance stopped, skipping callback");
            return;
        }
        if (inst->callbacks.state_cb) {
            inst->callbacks.state_cb(ud, static_cast<TgCallsState>(state));
        } else {
            TGLOG("[tgcalls] stateUpdated: state_cb is NULL!");
        }
    };

    desc.signalBarsUpdated = [inst, ud](int bars) {
        TGLOG("[tgcalls] signalBarsUpdated: %{public}d", bars);
        std::lock_guard<std::mutex> lock(inst->mutex);
        if (inst->stopped) return;
        if (inst->callbacks.signal_bars_cb)
            inst->callbacks.signal_bars_cb(ud, bars);
    };

    desc.audioLevelUpdated = [inst, ud](float level) {
        /* Only log significant levels to avoid spam */
        std::lock_guard<std::mutex> lock(inst->mutex);
        if (inst->stopped) return;
        if (inst->callbacks.audio_level_cb)
            inst->callbacks.audio_level_cb(ud, level);
    };

    desc.signalingDataEmitted = [inst, ud](const std::vector<uint8_t>& data) {
        TGLOG("[tgcalls] signalingDataEmitted: %{public}zu bytes", data.size());
        std::lock_guard<std::mutex> lock(inst->mutex);
        if (inst->stopped) {
            TGLOG("[tgcalls] signalingDataEmitted: instance stopped, skipping");
            return;
        }
        if (inst->callbacks.signaling_data_cb) {
            TGLOG("[tgcalls] signalingDataEmitted: calling CJ callback (cb=%{public}p)", (void*)inst->callbacks.signaling_data_cb);
            inst->callbacks.signaling_data_cb(ud, data.data(), (int)data.size());
            TGLOG("[tgcalls] signalingDataEmitted: CJ callback returned");
        } else {
            TGLOG("[tgcalls] signalingDataEmitted: signaling_data_cb is NULL!");
        }
    };

    desc.remoteBatteryLevelIsLowUpdated = [inst, ud](bool isLow) {
        TGLOG("[tgcalls] remoteBatteryLow: %{public}d", isLow);
        std::lock_guard<std::mutex> lock(inst->mutex);
        if (inst->stopped) return;
        if (inst->callbacks.remote_battery_cb)
            inst->callbacks.remote_battery_cb(ud, isLow);
    };

    desc.remoteMediaStateUpdated = [inst](tgcalls::AudioState audio, tgcalls::VideoState video) {
        std::lock_guard<std::mutex> lock(inst->mutex);
        if (inst->stopped) return;
        if (inst->remoteMediaStateCb) {
            inst->remoteMediaStateCb(inst->remoteMediaStateUd,
                static_cast<TgCallsAudioState>(audio),
                static_cast<TgCallsVideoState>(video));
        }
    };

    /* OHOS AudioDeviceModule */
    desc.createAudioDeviceModule = ohos_adm::CreateFactory();

    /* Video capture — must be in Descriptor so the initial SDP offer includes video.
     * This mirrors Telegram-iOS which passes videoCapturer to the Descriptor. */
    if (config->is_video) {
        inst->videoCapture = tgcalls::VideoCaptureInterface::Create(
            tgcalls::StaticThreads::getThreads(),
            std::string(),
            false,
            nullptr);
        desc.videoCapture = inst->videoCapture;
    }

    /* Log all registered versions for diagnostics */
    {
        auto versions = tgcalls::Meta::Versions();
        std::string verStr;
        for (auto& v : versions) { verStr += " " + v; }
        TGLOG("[tgcalls] Registered versions (%{public}zu):%{public}s", versions.size(), verStr.c_str());
    }

    TGLOG("[tgcalls] *** BUILD=2026-02-21-FIX-10MS-CHUNK ***");
    TGLOG("[tgcalls] Creating real instance (outgoing=%{public}d, version=%{public}s, "
            "rtc=%{public}d, ep=%{public}d, layer=%{public}d)",
            config->is_outgoing, desc.version.c_str(),
            config->rtc_server_count, config->endpoint_count, config->max_layer);

    /* Log RTC server details — including username/password for field-swap diagnosis */
    for (int i = 0; i < config->rtc_server_count; i++) {
        auto& s = config->rtc_servers[i];
        TGLOG("[tgcalls]   rtc[%{public}d]: host='%{public}s' port=%{public}d turn=%{public}d tcp=%{public}d user='%{public}s' pass='%{public}.8s...'",
                i, s.host ? s.host : "?", s.port, s.is_turn, s.is_tcp,
                s.username ? s.username : "?",
                s.password ? s.password : "?");
    }
    for (int i = 0; i < config->endpoint_count; i++) {
        auto& e = config->endpoints[i];
        char tagHex[33] = {};
        for (int j = 0; j < 16; j++) snprintf(tagHex + j*2, 3, "%02x", e.peer_tag[j]);
        TGLOG("[tgcalls]   ep[%{public}d]: ip='%{public}s' ipv6='%{public}s' port=%{public}d id=%{public}lld peerTag=%{public}s",
                i, e.ip ? e.ip : "?", e.ipv6 ? e.ipv6 : "", e.port, (long long)e.id, tagHex);
    }

    /* Create real tgcalls Instance via Meta registry */
    std::string reqVersion = desc.version;
    inst->instance = tgcalls::Meta::Create(reqVersion, std::move(desc));

    if (!inst->instance) {
        std::string avail;
        for (auto& v : tgcalls::Meta::Versions()) { avail += " '" + v + "'"; }
        TGLOG("[tgcalls] FATAL: Failed to create Instance for version '%{public}s'! Available:%{public}s",
                reqVersion.c_str(), avail.c_str());
        delete inst;
        return NULL;
    }

    TGLOG("[tgcalls] Real WebRTC instance created successfully (state_cb=%{public}p, signaling_cb=%{public}p)",
          (void*)inst->callbacks.state_cb, (void*)inst->callbacks.signaling_data_cb);

    /* Watchdog: detect if start() hangs on the media thread.
     * If no stateUpdated callback fires within 5s, the media thread is likely
     * deadlocked in one of the BlockingCall operations inside start(). */
    std::thread([inst]() {
        std::this_thread::sleep_for(std::chrono::seconds(5));
        if (!inst->first_state_received.load()) {
            TGLOG("[tgcalls] WATCHDOG: no stateUpdated after 5s! start() likely hung on media thread");
            TGLOG("[tgcalls] WATCHDOG: check [OHOS-SIG] logs for last completed STEP");
        } else {
            TGLOG("[tgcalls] WATCHDOG: state callback received OK within 5s");
        }
    }).detach();

    return inst;
}

void tgcalls_destroy(TgCallsInstance* instance) {
    if (!instance) return;
    TGLOG("[tgcalls] tgcalls_destroy BEGIN (tid=%{public}lu)", (unsigned long)pthread_self());
    {
        std::lock_guard<std::mutex> lock(instance->mutex);
        instance->stopped = true;
    }

    auto oldThreads = tgcalls::StaticThreads::getThreads();
    TGLOG("[tgcalls] oldThreads captured, calling instance.reset()...");

    instance->instance.reset();
    TGLOG("[tgcalls] instance.reset() returned (destructor posted to media thread)");
    delete instance;
    TGLOG("[tgcalls] TgCallsInstance deleted, starting drain...");

    if (oldThreads) {
        /* Drain media thread: wait for ~InstanceV2ImplInternal to finish. */
        TGLOG("[tgcalls] drain: posting marker to media thread...");
        auto p1 = std::make_shared<std::promise<void>>();
        auto f1 = p1->get_future();
        oldThreads->getMediaThread()->PostTask([p1]() {
            TGLOG("[tgcalls] drain: media thread marker executed (tid=%{public}lu)",
                  (unsigned long)pthread_self());
            p1->set_value();
        });
        auto status1 = f1.wait_for(std::chrono::seconds(5));
        if (status1 == std::future_status::timeout) {
            TGLOG("[tgcalls] *** DRAIN FAIL: media thread timed out (5s)! Destructor likely hung ***");
        } else {
            TGLOG("[tgcalls] drain: media thread OK");
        }

        /* Drain worker thread: wait for audio device PostTask cleanup. */
        TGLOG("[tgcalls] drain: posting marker to worker thread...");
        auto p2 = std::make_shared<std::promise<void>>();
        auto f2 = p2->get_future();
        oldThreads->getWorkerThread()->PostTask([p2]() {
            TGLOG("[tgcalls] drain: worker thread marker executed (tid=%{public}lu)",
                  (unsigned long)pthread_self());
            p2->set_value();
        });
        auto status2 = f2.wait_for(std::chrono::seconds(5));
        if (status2 == std::future_status::timeout) {
            TGLOG("[tgcalls] *** DRAIN FAIL: worker thread timed out (5s)! Audio cleanup likely hung ***");
        } else {
            TGLOG("[tgcalls] drain: worker thread OK");
        }

        /* Also drain network thread for completeness */
        TGLOG("[tgcalls] drain: posting marker to network thread...");
        auto p3 = std::make_shared<std::promise<void>>();
        auto f3 = p3->get_future();
        oldThreads->getNetworkThread()->PostTask([p3]() { p3->set_value(); });
        auto status3 = f3.wait_for(std::chrono::seconds(3));
        if (status3 == std::future_status::timeout) {
            TGLOG("[tgcalls] drain: network thread timed out (3s)");
        } else {
            TGLOG("[tgcalls] drain: network thread OK");
        }
    } else {
        TGLOG("[tgcalls] WARNING: oldThreads is null, skipping drain");
    }

    TGLOG("[tgcalls] drain complete, resetting StaticThreads...");
    tgcalls::StaticThreads::reset();
    TGLOG("[tgcalls] tgcalls_destroy END — fresh threads ready for next call");
}

/* ── Control ──────────────────────────────────────────────────── */

void tgcalls_receive_signaling(TgCallsInstance* instance,
                                const uint8_t* data, int size) {
    if (!instance || !data || size <= 0) return;
    TGLOG("[tgcalls] receiveSignalingData: %{public}d bytes", size);
    std::vector<uint8_t> vec(data, data + size);
    instance->instance->receiveSignalingData(vec);
}

void tgcalls_set_mute(TgCallsInstance* instance, bool muted) {
    if (instance) instance->instance->setMuteMicrophone(muted);
}

void tgcalls_set_network_type(TgCallsInstance* instance, TgCallsNetworkType type) {
    if (instance) instance->instance->setNetworkType(mapNetworkType(type));
}

void tgcalls_set_low_battery(TgCallsInstance* instance, bool is_low) {
    if (instance) instance->instance->setIsLowBatteryLevel(is_low);
}

void tgcalls_set_input_volume(TgCallsInstance* instance, float volume) {
    if (instance) instance->instance->setInputVolume(volume);
}

void tgcalls_set_output_volume(TgCallsInstance* instance, float volume) {
    if (instance) instance->instance->setOutputVolume(volume);
}

void tgcalls_set_speaker(bool speaker) {
    TGLOG("[tgcalls] tgcalls_set_speaker: %{public}s", speaker ? "SPEAKER" : "EARPIECE");
    ohos_audio_set_speaker(NULL, speaker);
}

void tgcalls_stop(TgCallsInstance* instance) {
    if (!instance) return;
    TGLOG("[tgcalls] tgcalls_stop called");
    instance->instance->stop([](tgcalls::FinalState state) {
        TGLOG("[tgcalls] stop completed, finalState.isRatingSuggested=%{public}d",
                state.isRatingSuggested);
    });
}

/* ── Video ────────────────────────────────────────────────────── */

void tgcalls_set_video_enabled(TgCallsInstance* instance, bool enabled) {
    if (!instance || !instance->instance) return;

    if (enabled) {
        if (!instance->videoCapture) {
            instance->videoCapture = tgcalls::VideoCaptureInterface::Create(
                tgcalls::StaticThreads::getThreads(),
                std::string(),
                false,
                nullptr);
        }
        instance->videoCapture->setState(tgcalls::VideoState::Active);
        instance->instance->setVideoCapture(instance->videoCapture);
    } else {
        if (instance->videoCapture) {
            instance->videoCapture->setState(tgcalls::VideoState::Inactive);
        }
        instance->instance->setVideoCapture(nullptr);
    }
}

void tgcalls_set_video_aspect(TgCallsInstance* instance, float aspect) {
    if (instance && instance->instance) {
        instance->instance->setRequestedVideoAspect(aspect);
    }
}

void tgcalls_set_video_output(TgCallsInstance* instance,
    TgCallsVideoFrameCallback callback, void* user_data) {
    if (!instance || !instance->instance) return;

    if (callback) {
        instance->remoteVideoSink = std::make_shared<VideoFrameSinkAdapter>(callback, user_data, "remote");
        std::shared_ptr<rtc::VideoSinkInterface<webrtc::VideoFrame>> baseSink = instance->remoteVideoSink;
        instance->instance->setIncomingVideoOutput(baseSink);
    } else {
        instance->remoteVideoSink.reset();
        instance->instance->setIncomingVideoOutput(
            std::weak_ptr<rtc::VideoSinkInterface<webrtc::VideoFrame>>());
    }
}

void tgcalls_switch_camera(TgCallsInstance* instance, const char* device_id) {
    if (!instance || !instance->videoCapture) return;
    std::string devId = device_id ? device_id : "";
    TGLOG("[tgcalls] tgcalls_switch_camera: '%{public}s'", devId.c_str());
    instance->videoCapture->switchToDevice(devId, false);
}

void tgcalls_set_remote_media_state_cb(TgCallsInstance* instance,
    TgCallsRemoteMediaStateCallback callback, void* user_data) {
    if (!instance) return;
    instance->remoteMediaStateCb = callback;
    instance->remoteMediaStateUd = user_data;
    TGLOG("[tgcalls] tgcalls_set_remote_media_state_cb: cb=%{public}p", (void*)callback);
}

void tgcalls_set_local_video_output(TgCallsInstance* instance,
    TgCallsVideoFrameCallback callback, void* user_data) {
    if (!instance || !instance->videoCapture) return;
    TGLOG("[tgcalls] tgcalls_set_local_video_output: cb=%{public}p", (void*)callback);

    if (callback) {
        instance->localVideoSink = std::make_shared<VideoFrameSinkAdapter>(callback, user_data, "local");
        std::shared_ptr<rtc::VideoSinkInterface<webrtc::VideoFrame>> baseSink = instance->localVideoSink;
        instance->videoCapture->setOutput(baseSink);
        TGLOG("[tgcalls] Local video output registered");
    } else {
        instance->localVideoSink.reset();
        instance->videoCapture->setOutput(
            std::shared_ptr<rtc::VideoSinkInterface<webrtc::VideoFrame>>());
        TGLOG("[tgcalls] Local video output cleared");
    }
}

/* ── Debug ────────────────────────────────────────────────────── */

char* tgcalls_get_debug_info(TgCallsInstance* instance) {
    if (!instance) return NULL;
    std::string info = instance->instance->getDebugInfo();
    char* r = (char*)malloc(info.size() + 1);
    if (r) { memcpy(r, info.data(), info.size()); r[info.size()] = 0; }
    return r;
}

char* tgcalls_get_last_error(TgCallsInstance* instance) {
    if (!instance) return NULL;
    std::string err = instance->instance->getLastError();
    if (err.empty()) return NULL;
    char* r = (char*)malloc(err.size() + 1);
    if (r) { memcpy(r, err.data(), err.size()); r[err.size()] = 0; }
    return r;
}

void tgcalls_free_string(char* s) { free(s); }

char* tgcalls_get_versions(void) {
    auto versions = tgcalls::Meta::Versions();
    std::string result;
    for (size_t i = 0; i < versions.size(); i++) {
        if (i > 0) result += ",";
        result += versions[i];
    }
    char* r = (char*)malloc(result.size() + 1);
    if (r) { memcpy(r, result.data(), result.size()); r[result.size()] = 0; }
    return r;
}

int32_t tgcalls_get_max_layer(void) {
    return tgcalls::Meta::MaxLayer();
}

#endif /* TGCALLS_HAS_WEBRTC */

/* ==================== Builder API (common to both modes) ==================== */

#include <vector>
#include <string>
#include <list>

struct TgCallsBuilder {
    std::vector<uint8_t> encryption_key;
    bool is_outgoing = false;
    bool is_video = false;
    std::string version = "12.0.0";
    int32_t max_layer = 92;
    bool allow_p2p = true;
    bool allow_tcp = true;
    bool enable_stun_marking = true;

    std::vector<TgCallsRtcServer> rtc_servers;
    std::vector<TgCallsEndpoint> endpoints;

    // CRITICAL FIX: use std::list instead of std::vector to hold owned strings.
    // std::vector::emplace_back may reallocate, invalidating ALL previously returned
    // c_str() pointers — causing host/username/password to become dangling pointers.
    // std::list NEVER invalidates existing element references/pointers on insertion.
    std::list<std::string> owned_strings;

    const char* ownString(const char* s) {
        if (!s) return "";
        owned_strings.emplace_back(s);
        return owned_strings.back().c_str();
    }
};

void* tgcalls_builder_new(void) { return new TgCallsBuilder(); }

void tgcalls_builder_set_key(void* builder, const uint8_t* key, int key_size) {
    if (!builder || !key || key_size <= 0) return;
    ((TgCallsBuilder*)builder)->encryption_key.assign(key, key + key_size);
}

void tgcalls_builder_set_outgoing(void* builder, bool is_outgoing) {
    if (builder) ((TgCallsBuilder*)builder)->is_outgoing = is_outgoing;
}

void tgcalls_builder_set_version(void* builder, const char* version, int32_t max_layer) {
    if (!builder) return;
    auto* b = (TgCallsBuilder*)builder;
    if (version) b->version = version;
    b->max_layer = max_layer;
}

void tgcalls_builder_set_network_params(void* builder,
    bool allow_p2p, bool allow_tcp, bool enable_stun_marking) {
    if (!builder) return;
    auto* b = (TgCallsBuilder*)builder;
    b->allow_p2p = allow_p2p;
    b->allow_tcp = allow_tcp;
    b->enable_stun_marking = enable_stun_marking;
}

void tgcalls_builder_set_video(void* builder, bool is_video) {
    if (builder) ((TgCallsBuilder*)builder)->is_video = is_video;
}

void tgcalls_builder_add_rtc_server(void* builder,
    int64_t id, const char* host, uint16_t port,
    const char* username, const char* password,
    bool is_turn, bool is_tcp) {
    if (!builder) return;
    auto* b = (TgCallsBuilder*)builder;
    TgCallsRtcServer s;
    s.id = id;
    s.host = b->ownString(host);
    s.port = port;
    s.username = b->ownString(username);
    s.password = b->ownString(password);
    s.is_turn = is_turn;
    s.is_tcp = is_tcp;
    b->rtc_servers.push_back(s);
}

void tgcalls_builder_add_endpoint(void* builder,
    int64_t id, const char* ip, const char* ipv6,
    uint16_t port, const uint8_t* peer_tag, int peer_tag_size) {
    if (!builder) return;
    auto* b = (TgCallsBuilder*)builder;
    TgCallsEndpoint ep;
    memset(&ep, 0, sizeof(ep));
    ep.id = id;
    ep.ip = b->ownString(ip);
    ep.ipv6 = b->ownString(ipv6);
    ep.port = port;
    if (peer_tag && peer_tag_size > 0) {
        int n = peer_tag_size < 16 ? peer_tag_size : 16;
        memcpy(ep.peer_tag, peer_tag, n);
    }
    b->endpoints.push_back(ep);
}

TgCallsInstance* tgcalls_builder_create(void* builder,
    void* user_data,
    void (*state_cb)(void*, int),
    void (*signal_bars_cb)(void*, int32_t),
    void (*audio_level_cb)(void*, float),
    void (*signaling_data_cb)(void*, const uint8_t*, int),
    void (*remote_battery_cb)(void*, bool)) {

    if (!builder) return NULL;
    auto* b = (TgCallsBuilder*)builder;

    TgCallsConfig config;
    memset(&config, 0, sizeof(config));
    config.encryption_key = b->encryption_key.data();
    config.encryption_key_size = (int)b->encryption_key.size();
    config.is_outgoing = b->is_outgoing;
    config.version = b->version.c_str();
    config.max_layer = b->max_layer;
    config.allow_p2p = b->allow_p2p;
    config.allow_tcp = b->allow_tcp;
    config.enable_stun_marking = b->enable_stun_marking;
    config.initial_network_type = TGCALLS_NETWORK_WIFI;
    config.data_saving = TGCALLS_DATA_SAVING_NEVER;
    config.init_timeout = 30.0;
    config.recv_timeout = 10.0;
    config.is_video = b->is_video;

    if (!b->rtc_servers.empty()) {
        config.rtc_servers = b->rtc_servers.data();
        config.rtc_server_count = (int)b->rtc_servers.size();
    }
    if (!b->endpoints.empty()) {
        config.endpoints = b->endpoints.data();
        config.endpoint_count = (int)b->endpoints.size();
    }

    TgCallsCallbacks callbacks;
    memset(&callbacks, 0, sizeof(callbacks));
    callbacks.user_data = user_data;
    callbacks.state_cb = (TgCallsStateCallback)state_cb;
    callbacks.signal_bars_cb = (TgCallsSignalBarsCallback)signal_bars_cb;
    callbacks.audio_level_cb = (TgCallsAudioLevelCallback)audio_level_cb;
    callbacks.signaling_data_cb = (TgCallsSignalingDataCallback)signaling_data_cb;
    callbacks.remote_battery_cb = (TgCallsRemoteBatteryCallback)remote_battery_cb;

    TgCallsInstance* inst = tgcalls_create(&config, &callbacks);
    delete b;
    return inst;
}

void tgcalls_builder_free(void* builder) {
    if (builder) delete (TgCallsBuilder*)builder;
}
