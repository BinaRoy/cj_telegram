/**
 * ohos_adm.h — OpenHarmony AudioDeviceModule for WebRTC / tgcalls
 *
 * Implements webrtc::AudioDeviceModule using the OH Native Audio API
 * (via ohos_audio_device.h C wrapper).
 *
 * 48 kHz, mono, S16LE, 10 ms frames (WebRTC standard).
 */

#ifndef OHOS_ADM_H
#define OHOS_ADM_H

#include <functional>
#include <memory>

// Forward declarations – avoid pulling in WebRTC headers here
namespace webrtc {
class AudioDeviceModule;
class TaskQueueFactory;
template <class T>
class scoped_refptr;
}  // namespace webrtc

namespace ohos_adm {

/**
 * Create a factory function suitable for tgcalls::Descriptor::createAudioDeviceModule.
 *
 * Usage:
 *   descriptor.createAudioDeviceModule = ohos_adm::CreateFactory();
 */
std::function<webrtc::scoped_refptr<webrtc::AudioDeviceModule>(
    webrtc::TaskQueueFactory*)>
CreateFactory();

}  // namespace ohos_adm

#endif  // OHOS_ADM_H
