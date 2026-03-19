package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import kit.MediaLibraryKit.*
import kit.CoreFileKit.*
import ohos.business_exception.BusinessException
import ohos_app_cangjie_entry.services.getGlobalAbilityContext

/**
 * VideoPlayer — 视频播放器组件（Phase H3 — 使用 ArkUI Video 组件）
 * 
 * 对应 TelegramHarmony VideoPlayer.ets (332 行)
 * 对应 Telegram-iOS UniversalVideoGalleryItem (视频全屏播放)
 * 
 * 功能:
 * - 全屏黑色背景播放视频
 * - 使用 ArkUI Video 组件进行真实视频播放
 * - 播放/暂停控制
 * - 进度滑块
 * - 当前时间 / 总时长显示
 * - 静音切换
 * - 自动隐藏控制栏（播放时 3s 后隐藏）
 * - 关闭按钮
 * - 预览图（缩略图）
 */

/**
 * 视频数据
 */
public class VideoData {
    public var url: String = ""              // 视频文件路径 (file:///...)
    public var width: Int32 = 0
    public var height: Int32 = 0
    public var duration: Int32 = 0           // 秒
    public var thumbnailUrl: String = ""     // 缩略图路径 (file:///...)
    public var caption: String = ""
    
    public init() {}
    
    public init(url!: String, duration!: Int32 = 0, thumbnailUrl!: String = "", caption!: String = "") {
        this.url = url
        this.duration = duration
        this.thumbnailUrl = thumbnailUrl
        this.caption = caption
    }
}

@Component
public class VideoPlayer {
    // 视频数据
    public var video: VideoData = VideoData()
    // 关闭回调
    public var onClose: () -> Unit = { => }
    
    // 播放状态
    @State var isPlaying: Bool = false
    // 当前播放时间（秒）
    @State var currentTime: Int32 = 0
    // 总时长（秒，从 onPrepared 获取或从 video.duration 取）
    @State var totalDuration: Int32 = 0
    // 是否显示控制栏
    @State var showControls: Bool = true
    // 是否已准备好
    @State var isPrepared: Bool = false
    // 是否静音
    @State var isMuted: Bool = false
    // 进度百分比（0-100）
    @State var progressPercent: Float64 = 0.0
    // 是否有错误
    @State var hasError: Bool = false
    // 错误信息
    @State var errorMsg: String = ""
    // 保存到相册状态
    @State var isSaving: Bool = false
    @State var saveResult: String = ""  // "success" / "error: xxx" / ""
    // 控制栏隐藏标志
    private var _controlsHideActive: Bool = false
    // Video 控制器
    private let videoController = VideoController()
    
    protected override func aboutToAppear(): Unit {
        this.totalDuration = this.video.duration
        Hilog.info(0, "CjTelegram", "[VideoPlayer] Opening: url=${this.video.url}, thumbnail=${this.video.thumbnailUrl}, duration=${this.video.duration}")
    }
    
    /**
     * 切换控制栏显示
     */
    private func toggleControls(): Unit {
        this.showControls = !this.showControls
        if (this.showControls && this.isPlaying) {
            this.startControlsTimer()
        }
    }
    
    /**
     * 自动隐藏控制栏
     */
    private func startControlsTimer(): Unit {
        this._controlsHideActive = true
        spawn {
            sleep(Duration.second * 3)
            if (this._controlsHideActive && this.isPlaying) {
                launch { this.showControls = false }
            }
        }
    }
    
    /**
     * 播放/暂停切换
     */
    private func togglePlayPause(): Unit {
        if (this.isPlaying) {
            this.videoController.pause()
            this.isPlaying = false
            this._controlsHideActive = false
        } else {
            this.videoController.start()
            this.isPlaying = true
            this.startControlsTimer()
        }
    }
    
    /**
     * 关闭播放器
     */
    private func handleClose(): Unit {
        this.isPlaying = false
        this._controlsHideActive = false
        this.videoController.stop()
        this.onClose()
    }
    
    /**
     * 格式化时间（秒 → M:SS）
     */
    private func formatTime(seconds: Int32): String {
        let mins = seconds / 60
        let secs = seconds % 60
        let sStr = if (secs < 10) { "0${secs}" } else { "${secs}" }
        return "${mins}:${sStr}"
    }
    
    /**
     * 获取显示用的总时长
     */
    private func getDisplayDuration(): Int32 {
        if (this.totalDuration > 0) { return this.totalDuration }
        return this.video.duration
    }
    
    /**
     * 获取视频的本地文件路径（去除 file:// 前缀）
     */
    private func getVideoLocalPath(): String {
        let url = this.video.url
        // Video component uses file:// URI, but filesystem APIs need raw path
        let prefix = "file://"
        if (url.startsWith(prefix)) {
            return url[prefix.size..]
        }
        return url
    }
    
    /**
     * 获取保存按钮文本（build 中不能用 let，所以提取为辅助方法）
     */
    private func getSaveButtonText(): String {
        if (this.isSaving) { return "⏳" }
        if (this.saveResult == "success") { return "✅" }
        if (this.saveResult.size > 0) { return "❌" }
        return "💾"
    }
    
    /**
     * 保存当前视频到系统相册
     * 使用 photoAccessHelper API 创建视频资源
     */
    private func saveVideoToGallery(): Unit {
        if (this.isSaving) { return }
        
        let path = this.getVideoLocalPath()
        if (path.isEmpty()) {
            this.saveResult = "error: No video file"
            return
        }
        
        this.isSaving = true
        this.saveResult = ""
        
        Hilog.info(0, "CjTelegram", "[VideoPlayer] Saving to gallery: ${path}")
        
        spawn {
            var result: String = "error: Save failed"
            try {
                match (getGlobalAbilityContext()) {
                    case Some(ctx) =>
                        let file = FileIo.open(path)
                        let fileStat = FileIo.stat(path)
                        let fileSize = fileStat.size
                        let buffer = Array<Byte>(fileSize, repeat: 0)
                        FileIo.read(file.fd, buffer)
                        FileIo.close(file)
                        Hilog.info(0, "CjTelegram", "[VideoPlayer] Read ${buffer.size} bytes from file")
                        let phAccessHelper = getPhotoAccessHelper(ctx)
                        let assetChangeRequest = MediaAssetChangeRequest.createAssetRequest(
                            ctx, PhotoType.Video, "mp4"
                        )
                        assetChangeRequest.addResource(ResourceType.VideoResource, buffer)
                        phAccessHelper.applyChanges(assetChangeRequest)
                        result = "success"
                        Hilog.info(0, "CjTelegram", "[VideoPlayer] Saved to gallery successfully")
                    case None =>
                        result = "error: No context"
                        Hilog.info(0, "CjTelegram", "[VideoPlayer] Save failed: globalAbilityContext is None")
                }
            } catch (e: BusinessException) {
                Hilog.info(0, "CjTelegram", "[VideoPlayer] Save error: ${e.message}")
                result = "error: ${e.message}"
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[VideoPlayer] Save error: ${e}")
                result = "error: Save failed"
            }
            let finalResult = result
            launch {
                this.saveResult = finalResult
                this.isSaving = false
            }
        }
    }
    
    public func build() {
        Stack {
            // 黑色背景
            Column {}
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0x000000)
            
            // ==================== 真实视频播放器 ====================
            if (this.video.url.size > 0) {
                Video(src: this.video.url, controller: this.videoController)
                    .width(100.percent)
                    .height(100.percent)
                    .objectFit(ImageFit.Contain)
                    .autoPlay(false)
                    .controls(false)
                    .muted(this.isMuted)
                    .onPrepared({ info: PreparedInfo =>
                        this.isPrepared = true
                        match (info.duration) {
                            case Some(d) =>
                                Hilog.info(0, "CjTelegram", "[VideoPlayer] Prepared, duration=${d}")
                                if (d > 0) { this.totalDuration = d }
                            case None =>
                                Hilog.info(0, "CjTelegram", "[VideoPlayer] Prepared, duration unknown")
                        }
                    })
                    .onFinish({ =>
                        Hilog.info(0, "CjTelegram", "[VideoPlayer] Finished")
                        this.isPlaying = false
                        this.currentTime = 0
                        this.progressPercent = 0.0
                        this.showControls = true
                        this._controlsHideActive = false
                    })
                    .onError({ =>
                        Hilog.info(0, "CjTelegram", "[VideoPlayer] Error playing video")
                        this.hasError = true
                        this.errorMsg = "Failed to play video"
                    })
                    .onUpdate({ info: PlaybackInfo =>
                        match (info.time) {
                            case Some(t) =>
                                this.currentTime = t
                                if (this.getDisplayDuration() > 0) {
                                    this.progressPercent = Float64(t) / Float64(this.getDisplayDuration()) * 100.0
                                }
                            case None => ()
                        }
                    })
                    .onClick({ evt =>
                        this.toggleControls()
                    })
            } else {
                // 无视频 URL — 显示缩略图占位
                if (this.video.thumbnailUrl.size > 0) {
                    Image(this.video.thumbnailUrl)
                        .width(100.percent)
                        .height(100.percent)
                        .objectFit(ImageFit.Contain)
                        .onClick({ evt =>
                            this.toggleControls()
                        })
                } else {
                    Column {
                        Text("🎬")
                            .fontSize(64)
                        Text("No video source")
                            .fontSize(16)
                            .fontColor(0xFFFFFF)
                            .margin(top: 8)
                    }
                    .width(100.percent)
                    .height(100.percent)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .onClick({ evt =>
                        this.toggleControls()
                    })
                }
            }
            
            // 错误提示
            if (this.hasError) {
                Column {
                    Text("⚠")
                        .fontSize(48)
                    Text(this.errorMsg)
                        .fontSize(14)
                        .fontColor(0xFFFFFF)
                        .margin(top: 8)
                    Text("Tap to close")
                        .fontSize(12)
                        .fontColor(0x999999)
                        .margin(top: 12)
                }
                .width(100.percent)
                .height(100.percent)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .backgroundColor(0xCC000000)
                .onClick({ evt =>
                    this.handleClose()
                })
            }
            
            // ==================== 顶部控制栏 ====================
            if (this.showControls) {
                Row {
                    // 关闭按钮
                    Text("✕")
                        .fontSize(20)
                        .fontColor(0xFFFFFF)
                        .width(44)
                        .height(44)
                        .textAlign(TextAlign.Center)
                        .backgroundColor(0x80000000)
                        .borderRadius(22)
                        .onClick({ evt =>
                            this.handleClose()
                        })
                    
                    Blank()
                    
                    // 保存到相册按钮（仅当有视频 URL 时显示）
                    if (this.video.url.size > 0) {
                        Text(this.getSaveButtonText())
                            .fontSize(20)
                            .width(44)
                            .height(44)
                            .textAlign(TextAlign.Center)
                            .backgroundColor(0x80000000)
                            .borderRadius(22)
                            .margin(right: 8)
                            .onClick({ evt =>
                                if (!this.isSaving && this.saveResult != "success") {
                                    this.saveVideoToGallery()
                                }
                            })
                    }
                    
                    // 静音按钮
                    Text(if (this.isMuted) { "🔇" } else { "🔊" })
                        .fontSize(20)
                        .width(44)
                        .height(44)
                        .textAlign(TextAlign.Center)
                        .backgroundColor(0x80000000)
                        .borderRadius(22)
                        .onClick({ evt =>
                            this.isMuted = !this.isMuted
                        })
                }
                .width(100.percent)
                .padding(left: 16, right: 16, top: 52)
                .position(x: 0, y: 0)
            }
            
            // ==================== 中央播放/暂停按钮 ====================
            if (this.showControls && this.isPrepared && !this.hasError) {
                Text(if (this.isPlaying) { "⏸" } else { "▶" })
                    .fontSize(40)
                    .fontColor(0xFFFFFF)
                    .width(80)
                    .height(80)
                    .textAlign(TextAlign.Center)
                    .backgroundColor(0x80000000)
                    .borderRadius(40)
                    .onClick({ evt =>
                        this.togglePlayPause()
                    })
            }
            
            // ==================== 保存结果提示 ====================
            if (this.saveResult == "success") {
                Text("Video saved to gallery")
                    .fontSize(14)
                    .fontColor(0xFFFFFF)
                    .backgroundColor(0xCC4CAF50)
                    .padding(left: 16, right: 16, top: 8, bottom: 8)
                    .borderRadius(20)
                    .position(x: 30.percent, y: 45.percent)
            }
            
            // ==================== 底部控制栏 ====================
            if (this.showControls && this.isPrepared && !this.hasError) {
                Column {
                    // 进度条
                    Row {
                        // 当前时间
                        Text(this.formatTime(this.currentTime))
                            .fontSize(12)
                            .fontColor(0xFFFFFF)
                            .width(50)
                        
                        // 进度滑块
                        Slider(value: this.progressPercent, min: 0.0, max: 100.0, style: SliderStyle.OutSet)
                            .layoutWeight(1)
                            .trackThickness(4)
                            .selectedColor(0x0088CC)
                            .trackColor(0x4DFFFFFF)
                            .blockColor(0xFFFFFF)
                            .onChange({ value: Float64, mode: SliderChangeMode =>
                                let dur = this.getDisplayDuration()
                                if (dur > 0) {
                                    let targetTime = Int32(value / 100.0 * Float64(dur))
                                    this.currentTime = targetTime
                                    this.progressPercent = value
                                    this.videoController.setCurrentTime(targetTime, SeekMode.Accurate)
                                }
                            })
                        
                        // 总时长
                        Text(this.formatTime(this.getDisplayDuration()))
                            .fontSize(12)
                            .fontColor(0xFFFFFF)
                            .width(50)
                            .textAlign(TextAlign.End)
                    }
                    .width(100.percent)
                    .padding(left: 16, right: 16)
                    
                    // 视频说明
                    if (this.video.caption.size > 0) {
                        Text(this.video.caption)
                            .fontSize(14)
                            .fontColor(0xFFFFFF)
                            .maxLines(2)
                            .margin(top: 12)
                            .padding(left: 16, right: 16)
                    }
                }
                .width(100.percent)
                .padding(bottom: 48)
                .position(x: 0, y: 85.percent)
            }
        }
        .width(100.percent)
        .height(100.percent)
    }
}
