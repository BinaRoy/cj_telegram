/**
 * ohos_audio_device.cpp — OpenHarmony Audio Device Implementation
 *
 * Uses OH Native Audio API for VoIP audio capture and playback.
 * libohaudio.so is loaded at runtime via dlopen/dlsym so the library
 * doesn't crash on platforms where it's unavailable (e.g. emulators).
 * Falls back to a stub (silence) implementation automatically.
 *
 * Phase K9 — Audio Pipeline
 */

#include "ohos_audio_device.h"

#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <pthread.h>
#include <unistd.h>
#include <dlfcn.h>
#include <stdbool.h>
#include <math.h>
/* ==================== Audio Device Structure ==================== */

struct OHOSAudioDevice {
    OHOSAudioCaptureCallback capture_cb;
    OHOSAudioRenderCallback render_cb;
    void* user_data;

    bool is_running;
    bool is_muted;
    float volume;
    bool speaker_mode;

    /* true = using real OHOS audio, false = stub threads */
    bool native_mode;

    /* Opaque OHOS handles (void* to avoid header dependency) */
    void* capturer_builder;  /* OH_AudioStreamBuilder* */
    void* renderer_builder;  /* OH_AudioStreamBuilder* */
    void* capturer;          /* OH_AudioCapturer* */
    void* renderer;          /* OH_AudioRenderer* */

    /* Stub mode threads */
    pthread_t capture_thread;
    pthread_t render_thread;
};

/* ==================== OHOS Audio API Typedefs (from native headers) ==================== */

/* Enums — matching the OHOS SDK values */
typedef enum {
    AUDIOSTREAM_SUCCESS = 0
} OH_AudioStream_Result_Compat;

typedef enum {
    AUDIOSTREAM_TYPE_RENDERER = 1,
    AUDIOSTREAM_TYPE_CAPTURER = 2
} OH_AudioStream_Type_Compat;

typedef enum {
    AUDIOSTREAM_SAMPLE_S16LE = 1
} OH_AudioStream_SampleFormat_Compat;

typedef enum {
    AUDIOSTREAM_ENCODING_TYPE_RAW = 0
} OH_AudioStream_EncodingType_Compat;

typedef enum {
    AUDIOSTREAM_SOURCE_TYPE_VOICE_COMMUNICATION = 7
} OH_AudioStream_SourceType_Compat;

typedef enum {
    AUDIOSTREAM_USAGE_MUSIC = 1,
    AUDIOSTREAM_USAGE_VOICE_COMMUNICATION = 2
} OH_AudioStream_Usage_Compat;

/* Callback structures */
typedef int32_t (*CaptureReadDataFn)(void* capturer, void* userData,
    void* buffer, int32_t length);
typedef int32_t (*RenderWriteDataFn)(void* renderer, void* userData,
    void* buffer, int32_t length);

typedef struct {
    CaptureReadDataFn OH_AudioCapturer_OnReadData;
    void* reserved[3];  /* Other callback slots */
} CaptureCallbackStruct;

typedef struct {
    RenderWriteDataFn OH_AudioRenderer_OnWriteData;
    void* reserved[3];
} RenderCallbackStruct;

/* ==================== dlsym Function Pointers ==================== */

typedef int32_t (*fn_StreamBuilder_Create)(void** builder, int32_t type);
typedef int32_t (*fn_StreamBuilder_Destroy)(void* builder);
typedef int32_t (*fn_StreamBuilder_SetSamplingRate)(void* builder, int32_t rate);
typedef int32_t (*fn_StreamBuilder_SetChannelCount)(void* builder, int32_t count);
typedef int32_t (*fn_StreamBuilder_SetSampleFormat)(void* builder, int32_t format);
typedef int32_t (*fn_StreamBuilder_SetEncodingType)(void* builder, int32_t type);
typedef int32_t (*fn_StreamBuilder_SetCapturerInfo)(void* builder, int32_t source);
typedef int32_t (*fn_StreamBuilder_SetRendererInfo)(void* builder, int32_t usage);
typedef int32_t (*fn_StreamBuilder_SetCapturerCallback)(void* builder,
    CaptureCallbackStruct cbs, void* userData);
typedef int32_t (*fn_StreamBuilder_SetRendererCallback)(void* builder,
    RenderCallbackStruct cbs, void* userData);
typedef int32_t (*fn_StreamBuilder_GenerateCapturer)(void* builder, void** capturer);
typedef int32_t (*fn_StreamBuilder_GenerateRenderer)(void* builder, void** renderer);
typedef int32_t (*fn_AudioCapturer_Start)(void* capturer);
typedef int32_t (*fn_AudioCapturer_Stop)(void* capturer);
typedef int32_t (*fn_AudioCapturer_Release)(void* capturer);
typedef int32_t (*fn_AudioRenderer_Start)(void* renderer);
typedef int32_t (*fn_AudioRenderer_Stop)(void* renderer);
typedef int32_t (*fn_AudioRenderer_Release)(void* renderer);

/* Global function pointer table */
static struct {
    void* lib_handle;
    bool loaded;
    bool tried;

    fn_StreamBuilder_Create          StreamBuilder_Create;
    fn_StreamBuilder_Destroy         StreamBuilder_Destroy;
    fn_StreamBuilder_SetSamplingRate StreamBuilder_SetSamplingRate;
    fn_StreamBuilder_SetChannelCount StreamBuilder_SetChannelCount;
    fn_StreamBuilder_SetSampleFormat StreamBuilder_SetSampleFormat;
    fn_StreamBuilder_SetEncodingType StreamBuilder_SetEncodingType;
    fn_StreamBuilder_SetCapturerInfo StreamBuilder_SetCapturerInfo;
    fn_StreamBuilder_SetRendererInfo StreamBuilder_SetRendererInfo;
    fn_StreamBuilder_SetCapturerCallback StreamBuilder_SetCapturerCallback;
    fn_StreamBuilder_SetRendererCallback StreamBuilder_SetRendererCallback;
    fn_StreamBuilder_GenerateCapturer    StreamBuilder_GenerateCapturer;
    fn_StreamBuilder_GenerateRenderer    StreamBuilder_GenerateRenderer;
    fn_AudioCapturer_Start   AudioCapturer_Start;
    fn_AudioCapturer_Stop    AudioCapturer_Stop;
    fn_AudioCapturer_Release AudioCapturer_Release;
    fn_AudioRenderer_Start   AudioRenderer_Start;
    fn_AudioRenderer_Stop    AudioRenderer_Stop;
    fn_AudioRenderer_Release AudioRenderer_Release;
} g_ohaudio = { NULL, false, false };

static pthread_mutex_t g_load_mutex = PTHREAD_MUTEX_INITIALIZER;

#define LOAD_SYM(name) do { \
    g_ohaudio.name = (fn_##name)dlsym(g_ohaudio.lib_handle, "OH_" #name); \
    if (!g_ohaudio.name) { \
        dlclose(g_ohaudio.lib_handle); \
        g_ohaudio.lib_handle = NULL; \
        g_ohaudio.loaded = false; \
        return false; \
    } \
} while(0)

#define LOAD_SYM_AS(field, sym_name) do { \
    g_ohaudio.field = (fn_##field)dlsym(g_ohaudio.lib_handle, sym_name); \
    if (!g_ohaudio.field) { \
        dlclose(g_ohaudio.lib_handle); \
        g_ohaudio.lib_handle = NULL; \
        g_ohaudio.loaded = false; \
        return false; \
    } \
} while(0)

static bool load_ohaudio_lib(void) {
    pthread_mutex_lock(&g_load_mutex);
    if (g_ohaudio.tried) {
        bool result = g_ohaudio.loaded;
        pthread_mutex_unlock(&g_load_mutex);
        return result;
    }
    g_ohaudio.tried = true;

    g_ohaudio.lib_handle = dlopen("libohaudio.so", RTLD_LAZY);
    if (!g_ohaudio.lib_handle) {
        pthread_mutex_unlock(&g_load_mutex);
        return false;
    }

    /* Builder symbols: OHOS exports OH_AudioStreamBuilder_*, not OH_StreamBuilder_* */
    LOAD_SYM_AS(StreamBuilder_Create,              "OH_AudioStreamBuilder_Create");
    LOAD_SYM_AS(StreamBuilder_Destroy,             "OH_AudioStreamBuilder_Destroy");
    LOAD_SYM_AS(StreamBuilder_SetSamplingRate,     "OH_AudioStreamBuilder_SetSamplingRate");
    LOAD_SYM_AS(StreamBuilder_SetChannelCount,     "OH_AudioStreamBuilder_SetChannelCount");
    LOAD_SYM_AS(StreamBuilder_SetSampleFormat,     "OH_AudioStreamBuilder_SetSampleFormat");
    LOAD_SYM_AS(StreamBuilder_SetEncodingType,     "OH_AudioStreamBuilder_SetEncodingType");
    LOAD_SYM_AS(StreamBuilder_SetCapturerInfo,     "OH_AudioStreamBuilder_SetCapturerInfo");
    LOAD_SYM_AS(StreamBuilder_SetRendererInfo,     "OH_AudioStreamBuilder_SetRendererInfo");
    LOAD_SYM_AS(StreamBuilder_SetCapturerCallback, "OH_AudioStreamBuilder_SetCapturerCallback");
    LOAD_SYM_AS(StreamBuilder_SetRendererCallback, "OH_AudioStreamBuilder_SetRendererCallback");
    LOAD_SYM_AS(StreamBuilder_GenerateCapturer,    "OH_AudioStreamBuilder_GenerateCapturer");
    LOAD_SYM_AS(StreamBuilder_GenerateRenderer,    "OH_AudioStreamBuilder_GenerateRenderer");

    /* Capturer/Renderer symbols: OH_AudioCapturer_*, OH_AudioRenderer_* — already correct */
    LOAD_SYM(AudioCapturer_Start);
    LOAD_SYM(AudioCapturer_Stop);
    LOAD_SYM(AudioCapturer_Release);
    LOAD_SYM(AudioRenderer_Start);
    LOAD_SYM(AudioRenderer_Stop);
    LOAD_SYM(AudioRenderer_Release);

    g_ohaudio.loaded = true;
    pthread_mutex_unlock(&g_load_mutex);
    return true;
}

#undef LOAD_SYM
#undef LOAD_SYM_AS

/* ==================== Stub Implementation ==================== */

static void* stub_capture_thread(void* arg) {
    OHOSAudioDevice* dev = (OHOSAudioDevice*)arg;

    int16_t silence[OHOS_AUDIO_FRAME_SAMPLES];
    memset(silence, 0, sizeof(silence));

    while (dev->is_running) {
        if (!dev->is_muted && dev->capture_cb) {
            dev->capture_cb(dev->user_data, silence, OHOS_AUDIO_FRAME_SAMPLES);
        }
        usleep(20000);  /* 20ms frame */
    }
    return NULL;
}

static void* stub_render_thread(void* arg) {
    OHOSAudioDevice* dev = (OHOSAudioDevice*)arg;

    int16_t buffer[OHOS_AUDIO_FRAME_SAMPLES];

    while (dev->is_running) {
        if (dev->render_cb) {
            int got = dev->render_cb(dev->user_data, buffer, OHOS_AUDIO_FRAME_SAMPLES);
            (void)got;
        }
        usleep(20000);
    }
    return NULL;
}

/* ==================== Native OHOS Callbacks ==================== */

static unsigned long g_cap_cb_count = 0;

static int32_t on_capturer_read_data(
    void* capturer, void* userData, void* buffer, int32_t length) {

    OHOSAudioDevice* dev = (OHOSAudioDevice*)userData;
    g_cap_cb_count++;

    if (dev && dev->capture_cb && !dev->is_muted) {
        int samples = length / (int32_t)sizeof(int16_t);
        dev->capture_cb(dev->user_data, (const int16_t*)buffer, samples);
    }
    return 1; /* AUDIO_DATA_CALLBACK_RESULT_VALID */
}

static unsigned long g_ren_cb_count = 0;

static int32_t on_renderer_write_data(
    void* renderer, void* userData, void* buffer, int32_t length) {

    OHOSAudioDevice* dev = (OHOSAudioDevice*)userData;
    g_ren_cb_count++;

    if (dev && dev->render_cb) {
        int samples = length / (int32_t)sizeof(int16_t);
        int got = dev->render_cb(dev->user_data, (int16_t*)buffer, samples);

        if (got > samples) got = samples;

        if (dev->volume < 1.0f && got > 0) {
            int16_t* pcm = (int16_t*)buffer;
            for (int i = 0; i < got; i++) {
                pcm[i] = (int16_t)(pcm[i] * dev->volume);
            }
        }
        if (got < samples) {
            int16_t* pcm = (int16_t*)buffer;
            memset(&pcm[got], 0, (samples - got) * sizeof(int16_t));
        }
    } else {
        memset(buffer, 0, length);
    }
    return 1; /* AUDIO_DATA_CALLBACK_RESULT_VALID */
}

/* ==================== Singleton Audio Device ==================== */

/*
 * OHOS audio framework blocks indefinitely on OH_StreamBuilder_Create()
 * for VOICE_COMMUNICATION source if called a second time in the same
 * process, even after properly stopping/releasing/destroying the previous
 * capturer and builder. The OS-internal async cleanup apparently never
 * finishes (observed 11+ second hangs).
 *
 * Workaround: keep the OHOSAudioDevice as a process-wide singleton.
 * Builders are created only ONCE. Subsequent calls to ohos_audio_create()
 * reuse the existing device, updating only the callbacks. The capturer
 * and renderer are re-generated from the persistent builders in
 * ohos_audio_start(), and released (but builders kept) in ohos_audio_stop().
 */
static OHOSAudioDevice* g_singleton_device = NULL;
static pthread_mutex_t  g_singleton_mutex  = PTHREAD_MUTEX_INITIALIZER;

static OHOSAudioDevice* create_device_first_time(
    OHOSAudioCaptureCallback capture_cb,
    OHOSAudioRenderCallback render_cb,
    void* user_data) {

    OHOSAudioDevice* dev = (OHOSAudioDevice*)calloc(1, sizeof(OHOSAudioDevice));
    if (!dev) return NULL;

    dev->capture_cb = capture_cb;
    dev->render_cb = render_cb;
    dev->user_data = user_data;
    dev->is_running = false;
    dev->is_muted = false;
    dev->volume = 1.0f;
    dev->speaker_mode = false;
    dev->native_mode = false;

    if (load_ohaudio_lib()) {
        int32_t result;
        bool capturer_ok = false;
        bool renderer_ok = false;

        result = g_ohaudio.StreamBuilder_Create(&dev->capturer_builder,
                                                 AUDIOSTREAM_TYPE_CAPTURER);
        if (result != AUDIOSTREAM_SUCCESS) {
            dev->capturer_builder = NULL;
        } else {
            g_ohaudio.StreamBuilder_SetSamplingRate(dev->capturer_builder,
                                                     OHOS_AUDIO_SAMPLE_RATE);
            g_ohaudio.StreamBuilder_SetChannelCount(dev->capturer_builder,
                                                     OHOS_AUDIO_CHANNELS);
            g_ohaudio.StreamBuilder_SetSampleFormat(dev->capturer_builder,
                                                     AUDIOSTREAM_SAMPLE_S16LE);
            g_ohaudio.StreamBuilder_SetEncodingType(dev->capturer_builder,
                                                     AUDIOSTREAM_ENCODING_TYPE_RAW);
            g_ohaudio.StreamBuilder_SetCapturerInfo(dev->capturer_builder,
                                                     AUDIOSTREAM_SOURCE_TYPE_VOICE_COMMUNICATION);

            CaptureCallbackStruct capCbs;
            memset(&capCbs, 0, sizeof(capCbs));
            capCbs.OH_AudioCapturer_OnReadData = on_capturer_read_data;
            g_ohaudio.StreamBuilder_SetCapturerCallback(dev->capturer_builder, capCbs, dev);
            capturer_ok = true;
        }

        result = g_ohaudio.StreamBuilder_Create(&dev->renderer_builder,
                                                 AUDIOSTREAM_TYPE_RENDERER);
        if (result != AUDIOSTREAM_SUCCESS) {
            dev->renderer_builder = NULL;
        } else {
            g_ohaudio.StreamBuilder_SetSamplingRate(dev->renderer_builder,
                                                     OHOS_AUDIO_SAMPLE_RATE);
            g_ohaudio.StreamBuilder_SetChannelCount(dev->renderer_builder,
                                                     OHOS_AUDIO_CHANNELS);
            g_ohaudio.StreamBuilder_SetSampleFormat(dev->renderer_builder,
                                                     AUDIOSTREAM_SAMPLE_S16LE);
            g_ohaudio.StreamBuilder_SetEncodingType(dev->renderer_builder,
                                                     AUDIOSTREAM_ENCODING_TYPE_RAW);
            g_ohaudio.StreamBuilder_SetRendererInfo(dev->renderer_builder,
                                                     AUDIOSTREAM_USAGE_VOICE_COMMUNICATION);

            RenderCallbackStruct renCbs;
            memset(&renCbs, 0, sizeof(renCbs));
            renCbs.OH_AudioRenderer_OnWriteData = on_renderer_write_data;
            g_ohaudio.StreamBuilder_SetRendererCallback(dev->renderer_builder, renCbs, dev);
            renderer_ok = true;
        }

        if (capturer_ok || renderer_ok) {
            dev->native_mode = true;
            return dev;
        }
    }

    dev->native_mode = false;
    return dev;
}

/* ==================== Lifecycle API ==================== */

OHOSAudioDevice* ohos_audio_create(
    OHOSAudioCaptureCallback capture_cb,
    OHOSAudioRenderCallback render_cb,
    void* user_data) {

    pthread_mutex_lock(&g_singleton_mutex);

    if (g_singleton_device) {
        if (g_singleton_device->is_running) {
            pthread_mutex_unlock(&g_singleton_mutex);
            ohos_audio_stop(g_singleton_device);
            pthread_mutex_lock(&g_singleton_mutex);
        }

        g_singleton_device->capture_cb = capture_cb;
        g_singleton_device->render_cb = render_cb;
        g_singleton_device->user_data = user_data;
        g_singleton_device->is_muted = false;
        g_singleton_device->volume = 1.0f;

        if (g_singleton_device->native_mode) {
            CaptureCallbackStruct capCbs;
            memset(&capCbs, 0, sizeof(capCbs));
            capCbs.OH_AudioCapturer_OnReadData = on_capturer_read_data;
            if (g_singleton_device->capturer_builder) {
                g_ohaudio.StreamBuilder_SetCapturerCallback(
                    g_singleton_device->capturer_builder, capCbs, g_singleton_device);
            }

            RenderCallbackStruct renCbs;
            memset(&renCbs, 0, sizeof(renCbs));
            renCbs.OH_AudioRenderer_OnWriteData = on_renderer_write_data;
            if (g_singleton_device->renderer_builder) {
                g_ohaudio.StreamBuilder_SetRendererCallback(
                    g_singleton_device->renderer_builder, renCbs, g_singleton_device);
            }
        }

        OHOSAudioDevice* dev = g_singleton_device;
        pthread_mutex_unlock(&g_singleton_mutex);
        return dev;
    }

    OHOSAudioDevice* dev = create_device_first_time(capture_cb, render_cb, user_data);
    g_singleton_device = dev;
    pthread_mutex_unlock(&g_singleton_mutex);
    return dev;
}

int ohos_audio_start(OHOSAudioDevice* device) {
    if (!device || device->is_running) return -1;

    if (device->native_mode) {
        int32_t result;

        if (device->capturer_builder) {
            result = g_ohaudio.StreamBuilder_GenerateCapturer(
                device->capturer_builder, &device->capturer);
            if (result != AUDIOSTREAM_SUCCESS) {
                device->capturer = NULL;
            } else {
                g_ohaudio.AudioCapturer_Start(device->capturer);
            }
        }

        if (device->renderer_builder) {
            result = g_ohaudio.StreamBuilder_GenerateRenderer(
                device->renderer_builder, &device->renderer);
            if (result != AUDIOSTREAM_SUCCESS) {
                device->renderer = NULL;
            } else {
                g_ohaudio.AudioRenderer_Start(device->renderer);
            }
        }

        device->is_running = true;

        if (!device->capturer && device->capture_cb) {
            pthread_create(&device->capture_thread, NULL, stub_capture_thread, device);
        }
        if (!device->renderer && device->render_cb) {
            pthread_create(&device->render_thread, NULL, stub_render_thread, device);
        }
    } else {
        device->is_running = true;
        pthread_create(&device->capture_thread, NULL, stub_capture_thread, device);
        pthread_create(&device->render_thread, NULL, stub_render_thread, device);
    }

    return 0;
}

void ohos_audio_stop(OHOSAudioDevice* device) {
    if (!device || !device->is_running) return;

    device->is_running = false;

    if (device->native_mode) {
        if (device->capturer) {
            g_ohaudio.AudioCapturer_Stop(device->capturer);
            g_ohaudio.AudioCapturer_Release(device->capturer);
            device->capturer = NULL;
        } else {
            pthread_join(device->capture_thread, NULL);
        }
        if (device->renderer) {
            g_ohaudio.AudioRenderer_Stop(device->renderer);
            g_ohaudio.AudioRenderer_Release(device->renderer);
            device->renderer = NULL;
        } else {
            pthread_join(device->render_thread, NULL);
        }
    } else {
        pthread_join(device->capture_thread, NULL);
        pthread_join(device->render_thread, NULL);
    }
}

void ohos_audio_destroy(OHOSAudioDevice* device) {
    if (!device) return;

    if (device->is_running) {
        ohos_audio_stop(device);
    }

    /*
     * Do NOT destroy builders or free the device.
     * Builders are kept alive as a singleton so the next call can
     * reuse them without hitting the OHOS StreamBuilder_Create() hang.
     * The capturer/renderer are already released in ohos_audio_stop().
     */
}

void ohos_audio_set_mute(OHOSAudioDevice* device, bool muted) {
    if (!device) return;
    device->is_muted = muted;
}

void ohos_audio_set_volume(OHOSAudioDevice* device, float volume) {
    if (!device) return;
    if (volume < 0.0f) volume = 0.0f;
    if (volume > 1.0f) volume = 1.0f;
    device->volume = volume;
}

void ohos_audio_get_status(OHOSAudioDevice* device,
    bool* out_native_capturer, bool* out_native_renderer) {
    if (!device) {
        if (out_native_capturer) *out_native_capturer = false;
        if (out_native_renderer) *out_native_renderer = false;
        return;
    }
    if (out_native_capturer) *out_native_capturer = (device->native_mode && device->capturer != NULL);
    if (out_native_renderer) *out_native_renderer = (device->native_mode && device->renderer != NULL);
}

void ohos_audio_set_speaker(OHOSAudioDevice* device, bool speaker) {
    if (!device) device = g_singleton_device;
    if (!device) return;
    if (device->speaker_mode == speaker) return;
    device->speaker_mode = speaker;

    if (!device->native_mode || !device->renderer_builder || !g_ohaudio.loaded) return;

    int32_t usage = speaker ? AUDIOSTREAM_USAGE_MUSIC : AUDIOSTREAM_USAGE_VOICE_COMMUNICATION;
    g_ohaudio.StreamBuilder_SetRendererInfo(device->renderer_builder, usage);

    if (!device->is_running) return;

    if (device->renderer) {
        g_ohaudio.AudioRenderer_Stop(device->renderer);
        g_ohaudio.AudioRenderer_Release(device->renderer);
        device->renderer = NULL;
    }

    int32_t result = g_ohaudio.StreamBuilder_GenerateRenderer(
        device->renderer_builder, &device->renderer);
    if (result != AUDIOSTREAM_SUCCESS) {
        device->renderer = NULL;
        return;
    }
    g_ohaudio.AudioRenderer_Start(device->renderer);
}
