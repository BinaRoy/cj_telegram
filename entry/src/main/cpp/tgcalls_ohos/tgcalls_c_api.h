/**
 * tgcalls_c_api.h — C wrapper for tgcalls C++ Instance
 *
 * Provides a pure C interface for Cangjie FFI bridging.
 * Maps to tgcalls::Instance, tgcalls::Descriptor, tgcalls::Meta.
 *
 * Reference: Telegram-iOS tgcalls/tgcalls/Instance.h
 *            Telegram-iOS OngoingCallThreadLocalContext.mm
 *
 * Phase K7 — VoIP Media Layer
 */

#ifndef TGCALLS_C_API_H
#define TGCALLS_C_API_H

#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ==================== Opaque handle ==================== */

typedef struct TgCallsInstance TgCallsInstance;

/* ==================== Enums ==================== */

typedef enum {
    TGCALLS_STATE_WAIT_INIT = 0,
    TGCALLS_STATE_WAIT_INIT_ACK = 1,
    TGCALLS_STATE_ESTABLISHED = 2,
    TGCALLS_STATE_FAILED = 3,
    TGCALLS_STATE_RECONNECTING = 4
} TgCallsState;

typedef enum {
    TGCALLS_NETWORK_UNKNOWN = 0,
    TGCALLS_NETWORK_GPRS = 1,
    TGCALLS_NETWORK_EDGE = 2,
    TGCALLS_NETWORK_3G = 3,
    TGCALLS_NETWORK_HSPA = 4,
    TGCALLS_NETWORK_LTE = 5,
    TGCALLS_NETWORK_WIFI = 6
} TgCallsNetworkType;

typedef enum {
    TGCALLS_DATA_SAVING_NEVER = 0,
    TGCALLS_DATA_SAVING_MOBILE = 1,
    TGCALLS_DATA_SAVING_ALWAYS = 2
} TgCallsDataSaving;

typedef enum {
    TGCALLS_AUDIO_STATE_MUTED = 0,
    TGCALLS_AUDIO_STATE_ACTIVE = 1
} TgCallsAudioState;

typedef enum {
    TGCALLS_VIDEO_STATE_INACTIVE = 0,
    TGCALLS_VIDEO_STATE_ACTIVE = 1,
    TGCALLS_VIDEO_STATE_PAUSED = 2
} TgCallsVideoState;

/* ==================== Structs ==================== */

/**
 * RTC server (STUN/TURN relay)
 * Maps to tgcalls::RtcServer
 */
typedef struct {
    int64_t id;            /* reflector ID */
    const char* host;      /* server hostname/IP */
    uint16_t port;         /* server port */
    const char* username;  /* TURN username (or empty) */
    const char* password;  /* TURN password (or empty) */
    bool is_turn;          /* true = TURN, false = STUN */
    bool is_tcp;           /* true = TCP, false = UDP */
} TgCallsRtcServer;

/**
 * Legacy endpoint (reflector)
 * Maps to tgcalls::Endpoint
 */
typedef struct {
    int64_t id;
    const char* ip;
    const char* ipv6;
    uint16_t port;
    uint8_t peer_tag[16];
} TgCallsEndpoint;

/**
 * Proxy server
 */
typedef struct {
    const char* host;
    uint16_t port;
    const char* username;
    const char* password;
} TgCallsProxy;

/**
 * Configuration for creating a tgcalls instance
 * Maps to tgcalls::Descriptor + tgcalls::Config
 */
typedef struct {
    /* Encryption key (256 bytes, required) */
    const uint8_t* encryption_key;
    int encryption_key_size;       /* must be 256 */
    bool is_outgoing;

    /* Version string, e.g. "12.0.0" */
    const char* version;

    /* RTC servers (WebRTC reflectors) */
    TgCallsRtcServer* rtc_servers;
    int rtc_server_count;

    /* Legacy endpoints (reflectors with peer_tag) */
    TgCallsEndpoint* endpoints;
    int endpoint_count;

    /* Protocol parameters */
    int32_t max_layer;
    bool allow_p2p;
    bool allow_tcp;
    bool enable_stun_marking;

    /* Network */
    TgCallsNetworkType initial_network_type;
    TgCallsDataSaving data_saving;

    /* Timeouts (seconds) */
    double init_timeout;       /* default: 30.0 */
    double recv_timeout;       /* default: 10.0 */

    /* Log path (optional, can be NULL) */
    const char* log_path;

    /* Proxy (optional, can be NULL) */
    TgCallsProxy* proxy;

    /* Custom parameters (JSON string, optional) */
    const char* custom_parameters;

    /* Preferred video codec (optional, e.g. "H264") */
    const char* preferred_video_codec;

    /* If true, create VideoCaptureInterface at instance creation time
     * so the initial SDP offer includes video tracks. */
    bool is_video;
} TgCallsConfig;

/* ==================== Callbacks ==================== */

/** Called when call state changes */
typedef void (*TgCallsStateCallback)(void* user_data, TgCallsState state);

/** Called when signal bars change (0-4) */
typedef void (*TgCallsSignalBarsCallback)(void* user_data, int32_t bars);

/** Called when audio level changes (0.0 - 1.0) */
typedef void (*TgCallsAudioLevelCallback)(void* user_data, float level);

/** Called when remote media state changes */
typedef void (*TgCallsRemoteMediaStateCallback)(void* user_data,
    TgCallsAudioState audio, TgCallsVideoState video);

/** Called when signaling data needs to be sent via MTProto */
typedef void (*TgCallsSignalingDataCallback)(void* user_data,
    const uint8_t* data, int size);

/** Called when remote battery level is low */
typedef void (*TgCallsRemoteBatteryCallback)(void* user_data, bool is_low);

/**
 * All callbacks bundled together
 */
typedef struct {
    void* user_data;                              /* passed to all callbacks */
    TgCallsStateCallback state_cb;
    TgCallsSignalBarsCallback signal_bars_cb;
    TgCallsAudioLevelCallback audio_level_cb;
    TgCallsRemoteMediaStateCallback remote_media_state_cb;
    TgCallsSignalingDataCallback signaling_data_cb;
    TgCallsRemoteBatteryCallback remote_battery_cb;
} TgCallsCallbacks;

/* ==================== Lifecycle API ==================== */

/**
 * Create a new tgcalls instance with the given config and callbacks.
 * Returns NULL on failure.
 *
 * Reference: OngoingCallThreadLocalContext.mm initWithVersion:
 */
TgCallsInstance* tgcalls_create(const TgCallsConfig* config,
                                 const TgCallsCallbacks* callbacks);

/**
 * Destroy a tgcalls instance and free all resources.
 * Safe to call with NULL.
 *
 * Reference: OngoingCallThreadLocalContext.mm stop:
 */
void tgcalls_destroy(TgCallsInstance* instance);

/* ==================== Control API ==================== */

/**
 * Receive signaling data from MTProto (updatePhoneCallSignalingData).
 * Must be called from any thread.
 *
 * Reference: Instance::receiveSignalingData
 */
void tgcalls_receive_signaling(TgCallsInstance* instance,
                                const uint8_t* data, int size);

/**
 * Set microphone mute state.
 *
 * Reference: Instance::setMuteMicrophone
 */
void tgcalls_set_mute(TgCallsInstance* instance, bool muted);

/**
 * Set network type.
 *
 * Reference: Instance::setNetworkType
 */
void tgcalls_set_network_type(TgCallsInstance* instance,
                               TgCallsNetworkType type);

/**
 * Set low battery level indicator.
 *
 * Reference: Instance::setIsLowBatteryLevel
 */
void tgcalls_set_low_battery(TgCallsInstance* instance, bool is_low);

/**
 * Set input/output volume (0.0 - 1.0).
 *
 * Reference: Instance::setInputVolume, Instance::setOutputVolume
 */
void tgcalls_set_input_volume(TgCallsInstance* instance, float volume);
void tgcalls_set_output_volume(TgCallsInstance* instance, float volume);

/**
 * Switch audio output between earpiece and speaker.
 * Operates on the global singleton audio device.
 * @param speaker true = loudspeaker, false = earpiece
 */
void tgcalls_set_speaker(bool speaker);

/**
 * Stop the call gracefully.
 * The instance should be destroyed after this.
 *
 * Reference: Instance::stop
 */
void tgcalls_stop(TgCallsInstance* instance);

/* ==================== Video API ==================== */

/**
 * Enable or disable video capture.
 * When enabled, camera frames will be sent to the remote peer.
 *
 * Reference: Instance::setVideoCapture, OngoingCallContext.requestVideo
 */
void tgcalls_set_video_enabled(TgCallsInstance* instance, bool enabled);

/**
 * Set the requested video aspect ratio.
 *
 * Reference: Instance::setRequestedVideoAspect
 */
void tgcalls_set_video_aspect(TgCallsInstance* instance, float aspect);

/**
 * Callback for incoming video frames.
 * @param user_data User context
 * @param data BGRA8888 pixel data (converted from I420 via libyuv)
 * @param size Data size in bytes (width * height * 4)
 * @param width Frame width
 * @param height Frame height
 */
typedef void (*TgCallsVideoFrameCallback)(void* user_data,
    const uint8_t* data, int size, int width, int height);

/**
 * Set callback for incoming remote video frames.
 * The callback receives BGRA8888 pixel data (converted from I420 via libyuv).
 *
 * Reference: Instance::setIncomingVideoOutput
 */
void tgcalls_set_video_output(TgCallsInstance* instance,
    TgCallsVideoFrameCallback callback, void* user_data);

/**
 * Switch between front and back cameras.
 * @param device_id "front" or "back" (empty = front)
 *
 * Reference: VideoCaptureInterface::switchToDevice
 */
void tgcalls_switch_camera(TgCallsInstance* instance, const char* device_id);

/**
 * Set callback for remote media state updates.
 * Fires when remote peer enables/disables video or mutes audio.
 *
 * Reference: Instance::setRemoteMediaStateUpdated (via Descriptor)
 */
void tgcalls_set_remote_media_state_cb(TgCallsInstance* instance,
    TgCallsRemoteMediaStateCallback callback, void* user_data);

/**
 * Set callback for local video preview frames.
 * The callback receives BGRA8888 pixel data from the local camera (converted via libyuv).
 *
 * Reference: VideoCaptureInterface::setOutput
 */
void tgcalls_set_local_video_output(TgCallsInstance* instance,
    TgCallsVideoFrameCallback callback, void* user_data);

/* ==================== Debug API ==================== */

/**
 * Get debug info as a JSON string.
 * Caller must free the returned string with tgcalls_free_string().
 *
 * Reference: Instance::getDebugInfo
 */
char* tgcalls_get_debug_info(TgCallsInstance* instance);

/**
 * Get last error string.
 * Caller must free the returned string with tgcalls_free_string().
 */
char* tgcalls_get_last_error(TgCallsInstance* instance);

/**
 * Free a string returned by tgcalls API.
 */
void tgcalls_free_string(char* str);

/* ==================== Version API ==================== */

/**
 * Get available tgcalls versions.
 * Returns a comma-separated string. Caller must free with tgcalls_free_string().
 *
 * Reference: Meta::Versions
 */
char* tgcalls_get_versions(void);

/**
 * Get max supported API layer.
 *
 * Reference: Meta::MaxLayer
 */
int32_t tgcalls_get_max_layer(void);

/* ==================== Builder API (for Cangjie FFI) ==================== */
/*
 * This builder API avoids complex struct marshalling from Cangjie.
 * All parameters use simple C types (int, bool, char*, uint8_t*).
 */

/**
 * Create an opaque config builder. Must be freed with tgcalls_builder_free()
 * if not consumed by tgcalls_builder_create().
 */
void* tgcalls_builder_new(void);

/** Set encryption key (copies data internally) */
void tgcalls_builder_set_key(void* builder,
    const uint8_t* key, int key_size);

/** Set call direction */
void tgcalls_builder_set_outgoing(void* builder, bool is_outgoing);

/** Set protocol version string and max layer */
void tgcalls_builder_set_version(void* builder,
    const char* version, int32_t max_layer);

/** Set network policy */
void tgcalls_builder_set_network_params(void* builder,
    bool allow_p2p, bool allow_tcp, bool enable_stun_marking);

/** Mark this as a video call — creates VideoCaptureInterface in the Descriptor */
void tgcalls_builder_set_video(void* builder, bool is_video);

/** Add a WebRTC RTC server (STUN/TURN). Strings are copied internally. */
void tgcalls_builder_add_rtc_server(void* builder,
    int64_t id, const char* host, uint16_t port,
    const char* username, const char* password,
    bool is_turn, bool is_tcp);

/** Add a legacy endpoint. peer_tag must be 16 bytes. Strings are copied internally. */
void tgcalls_builder_add_endpoint(void* builder,
    int64_t id, const char* ip, const char* ipv6,
    uint16_t port, const uint8_t* peer_tag, int peer_tag_size);

/**
 * Create tgcalls instance from builder config + flat callbacks.
 * The builder is consumed (freed) by this call.
 * Returns NULL on failure.
 */
TgCallsInstance* tgcalls_builder_create(void* builder,
    void* user_data,
    void (*state_cb)(void*, int),
    void (*signal_bars_cb)(void*, int32_t),
    void (*audio_level_cb)(void*, float),
    void (*signaling_data_cb)(void*, const uint8_t*, int),
    void (*remote_battery_cb)(void*, bool));

/** Free builder if not consumed by tgcalls_builder_create() */
void tgcalls_builder_free(void* builder);

#ifdef __cplusplus
}
#endif

#endif /* TGCALLS_C_API_H */
