package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.services.AudioPlaybackService

public enum PlaybackState {
    Idle | Loading | Playing | Paused
}

private var _voicePlayerInstance: Option<VoicePlayerManager> = None

public func getVoicePlayerManager(): VoicePlayerManager {
    match (_voicePlayerInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = VoicePlayerManager()
            _voicePlayerInstance = Some(inst)
            return inst
    }
}

public class VoicePlayerManager {
    public var currentMessageId: Int64 = -1
    public var playbackState: PlaybackState = PlaybackState.Idle
    public var currentProgress: Int32 = 0
    public var totalDuration: Int32 = 0
    
    private var _playbackActive: Bool = false
    private var _progressMs: Int32 = 0
    private var _currentFilePath: String = ""
    
    private var _onProgressUpdate: Option<() -> Unit> = None
    
    public func setOnProgressUpdate(callback: () -> Unit): Unit {
        this._onProgressUpdate = Some(callback)
    }
    
    public func clearOnProgressUpdate(): Unit {
        this._onProgressUpdate = None
    }
    
    /**
     * 播放语音消息 — 使用 OHAudio 原生渲染器真实播放音频
     */
    public func play(messageId: Int64, fileUri: String, duration: Int32) {
        if (this.currentMessageId != -1 && this.currentMessageId != messageId) {
            this.stop()
        }
        
        if (this.currentMessageId == messageId) {
            match (this.playbackState) {
                case Playing =>
                    this.pause()
                    return
                case Paused =>
                    this.resume()
                    return
                case _ => ()
            }
        }
        
        this.currentMessageId = messageId
        this.totalDuration = if (duration > 0) { duration } else { 1 }
        this.currentProgress = 0
        this._progressMs = 0
        this.playbackState = PlaybackState.Playing
        this._playbackActive = true
        
        var playPath = fileUri
        if (playPath.startsWith("file://")) {
            playPath = playPath[7..]
        }
        this._currentFilePath = playPath
        
        Hilog.info(0, "CjTelegram", "[VoicePlayer] Playing msgId=${messageId}, path=${playPath}, duration=${duration}s")
        
        let started = AudioPlaybackService.playFile(playPath)
        if (!started) {
            Hilog.info(0, "CjTelegram", "[VoicePlayer] AudioPlaybackService.playFile failed, using timer-only mode")
        }
        
        spawn {
            while (this._playbackActive) {
                sleep(Duration.millisecond * 250)
                if (!this._playbackActive) { break }
                match (this.playbackState) {
                    case Playing =>
                        if (AudioPlaybackService.isFinished()) {
                            this.onPlaybackComplete()
                            break
                        }
                        this._progressMs += 250
                        this.currentProgress = this._progressMs / 1000
                        if (this.currentProgress >= this.totalDuration) {
                            this.onPlaybackComplete()
                            break
                        }
                        if (this._progressMs % 500 == 0) {
                            this.notifyProgressUpdate()
                        }
                    case Paused => ()
                    case _ => ()
                }
            }
        }
    }
    
    public func pause() {
        match (this.playbackState) {
            case Playing =>
                this.playbackState = PlaybackState.Paused
                AudioPlaybackService.stopPlayback()
                Hilog.info(0, "CjTelegram", "[VoicePlayer] Paused at ${this.currentProgress}s")
                this.notifyProgressUpdate()
            case _ => ()
        }
    }
    
    public func resume() {
        match (this.playbackState) {
            case Paused =>
                this.playbackState = PlaybackState.Playing
                Hilog.info(0, "CjTelegram", "[VoicePlayer] Resumed from ${this.currentProgress}s")
            case _ => ()
        }
    }
    
    public func stop() {
        this._playbackActive = false
        this.playbackState = PlaybackState.Idle
        this.currentMessageId = -1
        this.currentProgress = 0
        this._progressMs = 0
        this.totalDuration = 0
        AudioPlaybackService.stopPlayback()
        Hilog.info(0, "CjTelegram", "[VoicePlayer] Stopped")
        this.notifyProgressUpdate()
    }
    
    public func seek(seconds: Int32): Unit {
        if (this.currentMessageId == -1) { return }
        var clampedSec = seconds
        if (clampedSec < 0) { clampedSec = 0 }
        if (clampedSec >= this.totalDuration) { clampedSec = this.totalDuration - 1 }
        this._progressMs = clampedSec * 1000
        this.currentProgress = clampedSec
        Hilog.info(0, "CjTelegram", "[VoicePlayer] Seek")
        this.notifyProgressUpdate()
    }
    
    private func onPlaybackComplete() {
        this._playbackActive = false
        this.playbackState = PlaybackState.Idle
        this.currentProgress = 0
        this._progressMs = 0
        AudioPlaybackService.stopPlayback()
        Hilog.info(0, "CjTelegram", "[VoicePlayer] Playback complete for msgId=${this.currentMessageId}")
        this.currentMessageId = -1
        this.notifyProgressUpdate()
    }
    
    private func notifyProgressUpdate(): Unit {
        match (this._onProgressUpdate) {
            case Some(cb) => cb()
            case None => ()
        }
    }
    
    public func getStateForMessage(messageId: Int64): PlaybackState {
        if (this.currentMessageId != messageId) {
            return PlaybackState.Idle
        }
        return this.playbackState
    }
    
    public func getProgressForMessage(messageId: Int64): Int32 {
        if (this.currentMessageId != messageId) {
            return 0
        }
        return this.currentProgress
    }
    
    public func isPlaying(messageId: Int64): Bool {
        if (this.currentMessageId != messageId) { return false }
        match (this.playbackState) {
            case Playing => return true
            case _ => return false
        }
    }
}
