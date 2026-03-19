/**
 * ohos_adm.cpp — OpenHarmony AudioDeviceModule implementation
 *
 * Wraps ohos_audio_device.h (OH Native Audio) as a webrtc::AudioDeviceModule.
 * WebRTC feeds playout PCM via NeedMorePlayData and receives captured PCM via
 * RecordedDataIsAvailable, both routed through the OHOS audio callbacks.
 */

#include "ohos_adm.h"
#include "ohos_audio_device.h"

#include "modules/audio_device/include/audio_device.h"
#include "modules/audio_device/include/audio_device_default.h"
#include "modules/audio_device/include/audio_device_defines.h"
#include "rtc_base/ref_counted_object.h"

#include <atomic>
#include <cstring>
#include <mutex>
#include <cstdio>
#include <pthread.h>

namespace {

// ── Constants ──────────────────────────────────────────────────────────
constexpr uint32_t kSampleRate  = 48000;
constexpr size_t   kChannels    = 1;
constexpr size_t   kBytesPerSample = 2;                             // S16LE
constexpr size_t   kFrameSamples   = kSampleRate / 100;             // 10 ms = 480 samples
constexpr size_t   kFrameBytes     = kFrameSamples * kChannels * kBytesPerSample;

// ── Implementation ─────────────────────────────────────────────────────
class OhosAudioDeviceModuleImpl
    : public webrtc::webrtc_impl::AudioDeviceModuleDefault<
          webrtc::AudioDeviceModule> {
 public:
  OhosAudioDeviceModuleImpl() = default;

  ~OhosAudioDeviceModuleImpl() override {
    Terminate();
  }

  // ── Init / Terminate ──────────────────────────────────────────────────

  int32_t Init() override {
    initialized_ = true;
    return 0;
  }

  int32_t Terminate() override {
    StopRecording();
    StopPlayout();
    if (device_) {
      ohos_audio_destroy(device_);
      device_ = nullptr;
    }
    initialized_ = false;
    return 0;
  }

  bool Initialized() const override { return initialized_; }

  // ── AudioTransport callback ───────────────────────────────────────────

  int32_t RegisterAudioCallback(webrtc::AudioTransport* cb) override {
    std::lock_guard<std::mutex> lock(mutex_);
    audio_transport_ = cb;
    return 0;
  }

  // ── Device enumeration ────────────────────────────────────────────────

  int16_t PlayoutDevices() override { return 1; }
  int16_t RecordingDevices() override { return 1; }

  // ── Playout ───────────────────────────────────────────────────────────

  int32_t PlayoutIsAvailable(bool* available) override {
    if (available) *available = true;
    return 0;
  }

  int32_t InitPlayout() override {
    playout_initialized_ = true;
    EnsureDevice();
    return 0;
  }

  bool PlayoutIsInitialized() const override { return playout_initialized_; }

  int32_t StartPlayout() override {
    if (playing_) return 0;
    EnsureDevice();
    playing_ = true;
    capture_frame_count_ = 0;
    render_frame_count_ = 0;
    TryStartDevice("StartPlayout");
    return 0;
  }

  int32_t StopPlayout() override {
    if (!playing_) return 0;
    playing_ = false;
    if (!recording_ && device_) {
      ohos_audio_stop(device_);
    }
    return 0;
  }

  bool Playing() const override { return playing_; }

  // ── Recording ─────────────────────────────────────────────────────────

  int32_t RecordingIsAvailable(bool* available) override {
    if (available) *available = true;
    return 0;
  }

  int32_t InitRecording() override {
    recording_initialized_ = true;
    EnsureDevice();
    return 0;
  }

  bool RecordingIsInitialized() const override { return recording_initialized_; }

  int32_t StartRecording() override {
    if (recording_) return 0;
    EnsureDevice();
    recording_ = true;
    TryStartDevice("StartRecording");
    return 0;
  }

  int32_t StopRecording() override {
    if (!recording_) return 0;
    recording_ = false;
    if (!playing_ && device_) {
      ohos_audio_stop(device_);
    }
    return 0;
  }

  bool Recording() const override { return recording_; }

  // ── Microphone mute ───────────────────────────────────────────────────

  int32_t MicrophoneMuteIsAvailable(bool* available) override {
    if (available) *available = true;
    return 0;
  }

  int32_t SetMicrophoneMute(bool enable) override {
    mic_muted_ = enable;
    if (device_) ohos_audio_set_mute(device_, enable);
    return 0;
  }

  int32_t MicrophoneMute(bool* enabled) const override {
    if (enabled) *enabled = mic_muted_;
    return 0;
  }

  // ── Speaker volume ────────────────────────────────────────────────────

  int32_t SpeakerVolumeIsAvailable(bool* available) override {
    if (available) *available = true;
    return 0;
  }

  int32_t SetSpeakerVolume(uint32_t volume) override {
    speaker_volume_ = volume;
    if (device_) ohos_audio_set_volume(device_, volume / 255.0f);
    return 0;
  }

  int32_t SpeakerVolume(uint32_t* volume) const override {
    if (volume) *volume = speaker_volume_;
    return 0;
  }

  int32_t MaxSpeakerVolume(uint32_t* maxVolume) const override {
    if (maxVolume) *maxVolume = 255;
    return 0;
  }

  int32_t MinSpeakerVolume(uint32_t* minVolume) const override {
    if (minVolume) *minVolume = 0;
    return 0;
  }

  // ── Playout delay ─────────────────────────────────────────────────────

  int32_t PlayoutDelay(uint16_t* delayMS) const override {
    // Typical VoIP latency on OHOS
    if (delayMS) *delayMS = 20;
    return 0;
  }

  // ── Stereo ────────────────────────────────────────────────────────────

  int32_t StereoPlayoutIsAvailable(bool* available) const override {
    if (available) *available = false;  // mono only for VoIP
    return 0;
  }

  int32_t StereoRecordingIsAvailable(bool* available) const override {
    if (available) *available = false;
    return 0;
  }

 private:
  void TryStartDevice(const char* caller) {
    (void)caller;
    if (!device_) return;
    ohos_audio_start(device_);
  }

  // ── OHOS audio callbacks ──────────────────────────────────────────────

  static void OnCaptureData(void* user_data,
                            const int16_t* data, int size) {
    auto* self = static_cast<OhosAudioDeviceModuleImpl*>(user_data);
    self->capture_frame_count_++;

    std::lock_guard<std::mutex> lock(self->mutex_);
    if (!self->audio_transport_ || !self->recording_) {
      return;
    }

    // WebRTC ACM requires exactly 10ms chunks (kFrameSamples = 480 at 48kHz).
    // OHOS capturer delivers 20ms (960 samples). Split into 10ms chunks.
    const int chunk = static_cast<int>(kFrameSamples);
    size_t nBytesPerSample = kBytesPerSample * kChannels;
    int offset = 0;
    int32_t rc = 0;

    while (offset < size) {
      int n = std::min(chunk, size - offset);
      uint32_t new_mic_level = 0;
      rc = self->audio_transport_->RecordedDataIsAvailable(
          data + offset,
          static_cast<size_t>(n),
          nBytesPerSample,
          kChannels,
          kSampleRate,
          0,
          0,
          0,
          false,
          new_mic_level);
      offset += n;
    }
  }

  static int OnRenderData(void* user_data,
                          int16_t* buffer, int size) {
    auto* self = static_cast<OhosAudioDeviceModuleImpl*>(user_data);
    self->render_frame_count_++;

    std::lock_guard<std::mutex> lock(self->mutex_);
    if (!self->audio_transport_ || !self->playing_) {
      std::memset(buffer, 0, size * sizeof(int16_t));
      return size;
    }

    size_t total_samples = static_cast<size_t>(size);
    size_t filled = 0;

    while (filled < total_samples) {
      size_t remaining = total_samples - filled;
      size_t request = std::min(remaining, static_cast<size_t>(kFrameSamples));
      size_t chunk_out = 0;
      int64_t elapsed_time_ms = -1;
      int64_t ntp_time_ms = -1;
      self->audio_transport_->NeedMorePlayData(
          request,
          kBytesPerSample * kChannels,
          kChannels,
          kSampleRate,
          buffer + filled,
          chunk_out,
          &elapsed_time_ms,
          &ntp_time_ms);
      if (chunk_out == 0) break;
      if (chunk_out > remaining) chunk_out = remaining;
      filled += chunk_out;
    }

    if (filled < total_samples) {
      std::memset(buffer + filled, 0, (total_samples - filled) * sizeof(int16_t));
    }

    return static_cast<int>(filled);
  }

  void EnsureDevice() {
    if (device_) return;
    device_ = ohos_audio_create(OnCaptureData, OnRenderData, this);
  }

  // ── State ─────────────────────────────────────────────────────────────
  std::mutex mutex_;
  webrtc::AudioTransport* audio_transport_ = nullptr;
  OHOSAudioDevice* device_ = nullptr;

  std::atomic<bool> initialized_{false};
  std::atomic<bool> playout_initialized_{false};
  std::atomic<bool> recording_initialized_{false};
  std::atomic<bool> playing_{false};
  std::atomic<bool> recording_{false};
  std::atomic<bool> mic_muted_{false};
  uint32_t speaker_volume_ = 255;

  volatile unsigned long capture_frame_count_ = 0;
  volatile unsigned long render_frame_count_ = 0;
};

}  // anonymous namespace

// ═══════════════════════════════════════════════════════════════════════
// Public factory
// ═══════════════════════════════════════════════════════════════════════

namespace ohos_adm {

std::function<webrtc::scoped_refptr<webrtc::AudioDeviceModule>(
    webrtc::TaskQueueFactory*)>
CreateFactory() {
  return [](webrtc::TaskQueueFactory* /*task_queue_factory*/)
      -> webrtc::scoped_refptr<webrtc::AudioDeviceModule> {
    return webrtc::scoped_refptr<webrtc::AudioDeviceModule>(
        new rtc::RefCountedObject<OhosAudioDeviceModuleImpl>());
  };
}

}  // namespace ohos_adm
