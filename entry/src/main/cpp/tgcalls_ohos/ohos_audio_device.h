/**
 * ohos_audio_device.h — OpenHarmony Audio Device Module for tgcalls
 *
 * Implements audio capture and playback using OH Native Audio API.
 * This replaces the iOS AudioDeviceModule in tgcalls for OpenHarmony.
 *
 * OH API Reference:
 *   - native_audiostreambuilder.h (OH_AudioStreamBuilder)
 *   - native_audiocapturer.h (OH_AudioCapturer)
 *   - native_audiorenderer.h (OH_AudioRenderer)
 *
 * Phase K9 — Audio Pipeline
 */

#ifndef OHOS_AUDIO_DEVICE_H
#define OHOS_AUDIO_DEVICE_H

#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ==================== Opaque handle ==================== */

typedef struct OHOSAudioDevice OHOSAudioDevice;

/* ==================== Audio format constants ==================== */

/* VoIP default: 48kHz mono S16LE */
#define OHOS_AUDIO_SAMPLE_RATE  48000
#define OHOS_AUDIO_CHANNELS     1
#define OHOS_AUDIO_BITS_PER_SAMPLE 16

/* PCM frame size: 20ms at 48kHz mono = 960 samples = 1920 bytes */
#define OHOS_AUDIO_FRAME_SAMPLES 960
#define OHOS_AUDIO_FRAME_BYTES   (OHOS_AUDIO_FRAME_SAMPLES * OHOS_AUDIO_CHANNELS * (OHOS_AUDIO_BITS_PER_SAMPLE / 8))

/* ==================== Callbacks ==================== */

/**
 * Called when capture has new PCM data available
 * @param user_data User context pointer
 * @param data PCM data (S16LE, mono, 48kHz)
 * @param size Data size in bytes
 */
typedef void (*OHOSAudioCaptureCallback)(void* user_data,
    const int16_t* data, int size);

/**
 * Called when renderer needs PCM data to play
 * @param user_data User context pointer
 * @param buffer Buffer to fill with PCM data (S16LE, mono, 48kHz)
 * @param size Buffer size in bytes
 * @return Number of bytes actually written
 */
typedef int (*OHOSAudioRenderCallback)(void* user_data,
    int16_t* buffer, int size);

/* ==================== Lifecycle API ==================== */

/**
 * Create an audio device for VoIP.
 *
 * @param capture_cb Callback for captured audio data
 * @param render_cb Callback for rendering audio data
 * @param user_data User context passed to both callbacks
 * @return Audio device handle, or NULL on failure
 */
OHOSAudioDevice* ohos_audio_create(
    OHOSAudioCaptureCallback capture_cb,
    OHOSAudioRenderCallback render_cb,
    void* user_data);

/**
 * Start audio capture and playback.
 * @return 0 on success, -1 on failure
 */
int ohos_audio_start(OHOSAudioDevice* device);

/**
 * Stop audio capture and playback.
 */
void ohos_audio_stop(OHOSAudioDevice* device);

/**
 * Destroy audio device and free resources.
 */
void ohos_audio_destroy(OHOSAudioDevice* device);

/**
 * Set microphone mute state.
 */
void ohos_audio_set_mute(OHOSAudioDevice* device, bool muted);

/**
 * Set output volume (0.0 - 1.0).
 */
void ohos_audio_set_volume(OHOSAudioDevice* device, float volume);

/**
 * Query audio device status after start.
 * @param out_native_capturer  true if native OHOS capturer is active (vs stub)
 * @param out_native_renderer  true if native OHOS renderer is active (vs stub)
 */
void ohos_audio_get_status(OHOSAudioDevice* device,
    bool* out_native_capturer, bool* out_native_renderer);

/**
 * Switch audio output between earpiece and speaker.
 * Recreates the renderer with the appropriate stream usage.
 * @param speaker true = loudspeaker, false = earpiece
 */
void ohos_audio_set_speaker(OHOSAudioDevice* device, bool speaker);

#ifdef __cplusplus
}
#endif

#endif /* OHOS_AUDIO_DEVICE_H */
