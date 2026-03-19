package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import kit.ImageKit.PixelMap
import std.time.DateTime
import ohos_app_cangjie_entry.services.getCallService
import ohos_app_cangjie_entry.models.formatCallDuration
import ohos_app_cangjie_entry.components.getCallControlIcon
import ohos_app_cangjie_entry.components.getCallControlBgColor
import ohos_app_cangjie_entry.components.createPixelMapFromBgra
import ohos_app_cangjie_entry.components.createDummyPixelMap
import ohos_app_cangjie_entry.core.voip.TgCallsLib

/**
 * 视频通话界面 (VCALL-7/8 — 真实视频渲染)
 * 
 * 对应 iOS PrivateCallScreen (video mode)
 * 
 * 架构:
 * - 远端视频: tgcalls 解码远端帧 → I420 → BGRA → PixelMap → Image 组件
 * - 本地预览: PiP 风格小窗，显示摄像头状态
 * - 浮动控制栏: 静音/翻转摄像头/视频开关/挂断
 * - 帧率: 接收端最高 30fps，UI 渲染节流到 ~15fps
 */
@Component
public class VideoCallScreen {
    @Consume var pageStack: NavPathStack
    @State var callState: String = "active"
    @State var callDuration: Int64 = 0
    @State var isMuted: Bool = false
    @State var isSpeaker: Bool = true
    @State var isFrontCamera: Bool = true
    @State var showControls: Bool = true
    @State var peerName: String = ""
    @State var isLocalVideoEnabled: Bool = true
    @State var isRemoteVideoActive: Bool = false
    @State var voipConnected: Bool = false
    @State var avatarText: String = "V"

    // PiP 小窗位置
    @State var pipX: Float64 = 0.0
    @State var pipY: Float64 = 60.0

    // VCALL-7: 远端视频帧渲染
    @State var remoteFrameVersion: Int64 = 0
    private var remotePixelMap: Option<PixelMap> = None
    private var prevRemotePixelMap: Option<PixelMap> = None
    private var lastFrameTime: Int64 = 0

    // VCALL-8: 本地视频帧渲染 (PiP)
    @State var localFrameVersion: Int64 = 0
    private var localPixelMap: Option<PixelMap> = None
    private var prevLocalPixelMap: Option<PixelMap> = None
    private var lastLocalFrameTime: Int64 = 0

    // Diagnostic counters
    private var remoteFrameCount: Int64 = 0
    private var localFrameCount: Int64 = 0

    public func aboutToAppear(): Unit {
        Hilog.info(0, "CjTelegram", "[VideoCallScreen] >>> aboutToAppear() ENTERED <<<")
        let service = getCallService()
        match (service.getCurrentCall()) {
            case Some(call) =>
                this.peerName = call.peerName
                this.callState = call.state
                this.isMuted = call.isMuted
                this.isSpeaker = call.isSpeaker
                this.isLocalVideoEnabled = call.isLocalVideoEnabled
                this.isFrontCamera = call.isFrontCamera
                this.isRemoteVideoActive = call.isRemoteVideoEnabled
                this.avatarText = if (call.peerName.size > 0) { call.peerName.toRuneArray()[0].toString() } else { "V" }
                if (!call.isSpeaker) {
                    service.setSpeakerMode(true)
                    this.isSpeaker = true
                }
            case None =>
                this.peerName = "Unknown"
                this.callState = "terminated"
        }

        // VCALL-7: 注册远端视频帧回调
        Hilog.info(0, "CjTelegram", "[VideoCallScreen] Registering remote video output callback")
        service.setVideoOutput({ frameData: Array<Byte>, width: Int32, height: Int32 =>
            this.handleVideoFrame(frameData, width, height)
        })

        // VCALL-8: 注册本地视频帧回调（PiP 预览）
        Hilog.info(0, "CjTelegram", "[VideoCallScreen] Registering local video output callback")
        service.setLocalVideoOutput({ frameData: Array<Byte>, width: Int32, height: Int32 =>
            this.handleLocalVideoFrame(frameData, width, height)
        })

        // 状态同步轮询 + 视频诊断
        Hilog.info(0, "CjTelegram", "[VideoCallScreen] Starting status polling (isVideo=${this.isLocalVideoEnabled})")
        let _ = spawn {
            var running = true
            while (running) {
                sleep(Duration.millisecond * 500)
                let svc = getCallService()
                let callOpt = svc.getCurrentCall()
                launch {
                    match (callOpt) {
                        case Some(c) =>
                            this.callState = c.state
                            this.callDuration = c.duration
                            this.isMuted = c.isMuted
                            this.isSpeaker = c.isSpeaker
                            this.isLocalVideoEnabled = c.isLocalVideoEnabled
                            this.isFrontCamera = c.isFrontCamera
                            this.isRemoteVideoActive = c.isRemoteVideoEnabled
                            if (c.state == "active" && c.duration > 0) {
                                this.voipConnected = true
                            }
                        case None =>
                            this.callState = "terminated"
                    }
                }
                match (callOpt) {
                    case Some(c) =>
                        if (c.state == "terminated") { running = false }
                    case None => running = false
                }
            }
        }

        // 3秒后自动隐藏控制栏
        let _ = spawn {
            sleep(Duration.second * 3)
            launch {
                this.showControls = false
            }
        }

        this.pipX = 240.0
        this.pipY = 60.0
    }

    public func aboutToDisappear(): Unit {
        getCallService().clearVideoOutput()
        getCallService().clearLocalVideoOutput()
        this.releaseRemotePixelMap()
        this.releaseLocalPixelMap()
        match (this.prevRemotePixelMap) {
            case Some(old) => try { old.release() } catch (_: Exception) { }
            case None => ()
        }
        this.prevRemotePixelMap = None
        match (this.prevLocalPixelMap) {
            case Some(old) => try { old.release() } catch (_: Exception) { }
            case None => ()
        }
        this.prevLocalPixelMap = None
        Hilog.info(0, "CjTelegram", "[VideoCallScreen] aboutToDisappear: cleaned up PixelMaps")
    }

    /**
     * VCALL-7: 处理远端视频帧
     * 
     * C++ 层已用 libyuv 将 I420→BGRA8888，此处直接创建 PixelMap
     * 节流: 每 66ms 最多处理一帧 (约 15fps)
     */
    private func handleVideoFrame(bgraData: Array<Byte>, width: Int32, height: Int32): Unit {
        this.remoteFrameCount = this.remoteFrameCount + 1
        let now = DateTime.nowUTC().toUnixTimeStamp().toMilliseconds()
        if (now - this.lastFrameTime < 66) { return }
        this.lastFrameTime = now

        try {
            let pixelMap = createPixelMapFromBgra(bgraData, width, height)
            launch {
                // Release PM N-2, keep PM N-1 alive for ArkUI to finish rendering
                match (this.prevRemotePixelMap) {
                    case Some(old) => try { old.release() } catch (_: Exception) { }
                    case None => ()
                }
                this.prevRemotePixelMap = this.remotePixelMap
                this.remotePixelMap = Some(pixelMap)
                this.remoteFrameVersion = this.remoteFrameVersion + 1
                if (!this.isRemoteVideoActive) {
                    this.isRemoteVideoActive = true
                    Hilog.info(0, "CjTelegram", "[VideoCallScreen] Remote video now ACTIVE (first pixelMap created)")
                }
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[VideoCallScreen] Frame conversion error: ${e}")
        }
    }

    private func releaseRemotePixelMap(): Unit {
        match (this.remotePixelMap) {
            case Some(old) =>
                try { old.release() } catch (_: Exception) { }
            case None => ()
        }
        this.remotePixelMap = None
    }

    /**
     * VCALL-8: 处理本地摄像头帧（PiP 预览）
     * C++ 层已用 libyuv 将 I420→BGRA8888
     * 节流: 每 100ms 最多处理一帧（~10fps）
     */
    private func handleLocalVideoFrame(bgraData: Array<Byte>, width: Int32, height: Int32): Unit {
        this.localFrameCount = this.localFrameCount + 1
        let now = DateTime.nowUTC().toUnixTimeStamp().toMilliseconds()
        if (now - this.lastLocalFrameTime < 100) { return }
        this.lastLocalFrameTime = now

        try {
            let pixelMap = createPixelMapFromBgra(bgraData, width, height)
            launch {
                if (!this.isLocalVideoEnabled) {
                    this.isLocalVideoEnabled = true
                }
                match (this.prevLocalPixelMap) {
                    case Some(old) => try { old.release() } catch (_: Exception) { }
                    case None => ()
                }
                this.prevLocalPixelMap = this.localPixelMap
                this.localPixelMap = Some(pixelMap)
                this.localFrameVersion = this.localFrameVersion + 1
            }
        } catch (e: Exception) {
        }
    }

    private func releaseLocalPixelMap(): Unit {
        match (this.localPixelMap) {
            case Some(old) =>
                try { old.release() } catch (_: Exception) { }
            case None => ()
        }
        this.localPixelMap = None
    }

    private func hasLocalPixelMap(): Bool {
        match (this.localPixelMap) {
            case Some(_) => true
            case None => false
        }
    }

    private func getLocalPixelMap(): PixelMap {
        match (this.localPixelMap) {
            case Some(pm) => pm
            case None => createDummyPixelMap()
        }
    }

    private func handleEndCall(): Unit {
        getCallService().endCall()
        this.callState = "terminated"
        let _ = spawn {
            sleep(Duration.second * 1)
            getCallService().clearCurrentCall()
            launch {
                this.pageStack.pop()
                this.pageStack.pop()
            }
        }
    }

    private func handleToggleMute(): Unit {
        getCallService().toggleMute()
        this.isMuted = !this.isMuted
    }

    private func handleToggleSpeaker(): Unit {
        getCallService().toggleSpeaker()
        this.isSpeaker = !this.isSpeaker
    }

    private func handleFlipCamera(): Unit {
        getCallService().flipCamera()
        this.isFrontCamera = !this.isFrontCamera
    }

    private func handleToggleVideo(): Unit {
        getCallService().toggleLocalVideo()
        this.isLocalVideoEnabled = !this.isLocalVideoEnabled
    }

    private func handleToggleControls(): Unit {
        this.showControls = !this.showControls
        if (this.showControls) {
            let _ = spawn {
                sleep(Duration.second * 5)
                launch {
                    this.showControls = false
                }
            }
        }
    }

    private func getVideoStatusText(): String {
        if (this.callState != "active") {
            return "Connecting..."
        }
        if (!this.voipConnected) {
            return "Establishing video..."
        }
        return ""
    }

    private func hasRemotePixelMap(): Bool {
        match (this.remotePixelMap) {
            case Some(_) => true
            case None => false
        }
    }

    private func getRemotePixelMap(): PixelMap {
        match (this.remotePixelMap) {
            case Some(pm) => pm
            case None =>
                createDummyPixelMap()
        }
    }

    public func build() {
        NavDestination() {
            Stack {
                // ==================== 远端视频区域（全屏） ====================
                Column {
                    if (this.hasRemotePixelMap() && this.remoteFrameVersion > 0) {
                        Image(this.getRemotePixelMap())
                            .id("remoteVideo_${this.remoteFrameVersion}")
                            .width(100.percent)
                            .height(100.percent)
                            .objectFit(ImageFit.Contain)
                    } else if (this.isRemoteVideoActive && this.voipConnected) {
                        Column {
                            Text("📹")
                                .fontSize(48)
                                .fontColor(0x34C759)
                            Text("Video Connected")
                                .fontSize(16)
                                .fontColor(0x34C759)
                                .margin(top: 8)
                            Text(this.peerName)
                                .fontSize(14)
                                .fontColor(0x999999)
                                .margin(top: 4)
                        }
                        .width(100.percent)
                        .layoutWeight(1)
                        .justifyContent(FlexAlign.Center)
                        .alignItems(HorizontalAlign.Center)
                    } else {
                        Column {
                            Stack {
                                Text(this.avatarText)
                                    .fontSize(48)
                                    .fontColor(0xFFFFFF)
                                    .fontWeight(FontWeight.Medium)
                            }
                            .width(96)
                            .height(96)
                            .borderRadius(48)
                            .backgroundColor(0x5856D6)
                            .alignContent(Alignment.Center)

                            Text(this.peerName)
                                .fontSize(22)
                                .fontColor(0xFFFFFF)
                                .fontWeight(FontWeight.Medium)
                                .margin(top: 16)

                            Text(this.getVideoStatusText())
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 8)
                        }
                        .width(100.percent)
                        .layoutWeight(1)
                        .justifyContent(FlexAlign.Center)
                        .alignItems(HorizontalAlign.Center)
                    }
                }
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0x1C1C1E)
                .onClick({ evt => this.handleToggleControls() })

                // ==================== 本地视频小窗 (PiP) ====================
                Column {
                    if (this.isLocalVideoEnabled) {
                        Stack {
                            Image(this.getLocalPixelMap())
                                .id("localVideo_${this.localFrameVersion}")
                                .width(100.percent)
                                .height(100.percent)
                                .objectFit(ImageFit.Cover)
                                .borderRadius(12)
                            Text("F:${this.localFrameVersion}")
                                .fontSize(10)
                                .fontColor(0xFFFF00)
                                .backgroundColor(0x80000000)
                                .padding(2)
                                .borderRadius(4)
                                .position(x: 4, y: 4)
                        }
                        .width(100.percent)
                        .height(100.percent)
                    } else {
                        Column {
                            Text("📷")
                                .fontSize(20)
                                .fontColor(0x666666)
                            Text("Camera Off")
                                .fontSize(10)
                                .fontColor(0x666666)
                                .margin(top: 2)
                        }
                        .width(100.percent)
                        .height(100.percent)
                        .justifyContent(FlexAlign.Center)
                        .alignItems(HorizontalAlign.Center)
                    }
                }
                .width(120)
                .height(160)
                .borderRadius(12)
                .backgroundColor(if (this.isLocalVideoEnabled) { 0x3A3A3C } else { 0x2C2C2E })
                .border(width: 2, color: 0x80FFFFFF)
                .shadow(radius: 8.0, color: 0x40000000, offsetX: 0.0, offsetY: 2.0)
                .position(x: this.pipX, y: this.pipY)
                .onTouch({ evt: TouchEvent =>
                    let touches = evt.touches
                    if (touches.size > 0) {
                        let touch = touches[0]
                        if (touch.touchType == TouchType.Move) {
                            this.pipX = touch.screenX - 60.0
                            this.pipY = touch.screenY - 80.0
                        }
                    }
                })

                // ==================== 顶部信息栏 ====================
                if (this.showControls) {
                    Column {
                        Row {
                            Text("🔒")
                                .fontSize(12)
                                .margin(right: 4)
                            Text("End-to-end Encrypted")
                                .fontSize(12)
                                .fontColor(0x34C759)
                        }
                        .justifyContent(FlexAlign.Center)
                        .alignItems(VerticalAlign.Center)
                        .margin(top: 8)

                        Row {
                            Text(formatCallDuration(this.callDuration))
                                .fontSize(14)
                                .fontColor(0xFFFFFF)
                                .fontWeight(FontWeight.Medium)
                        }
                        .justifyContent(FlexAlign.Center)
                        .margin(top: 4)
                    }
                    .width(100.percent)
                    .padding(top: 8, bottom: 8)
                    .backgroundColor(0x80000000)
                    .alignItems(HorizontalAlign.Center)
                    .position(x: 0, y: 0)
                }

                // ==================== 底部控制栏 ====================
                if (this.showControls) {
                    Column {
                        Row {
                            // 静音按钮
                            Column {
                                Stack {
                                    Text(getCallControlIcon("mute", this.isMuted))
                                        .fontSize(22)
                                }
                                .width(52)
                                .height(52)
                                .borderRadius(26)
                                .backgroundColor(if (this.isMuted) { 0xFFFFFF } else { 0x40FFFFFF })
                                .alignContent(Alignment.Center)
                                .onClick({ evt => this.handleToggleMute() })
                                Text(if (this.isMuted) { "Unmute" } else { "Mute" })
                                    .fontSize(11)
                                    .fontColor(0xCCCCCC)
                                    .margin(top: 4)
                            }
                            .alignItems(HorizontalAlign.Center)

                            // 扬声器按钮
                            Column {
                                Stack {
                                    Text(getCallControlIcon("speaker", this.isSpeaker))
                                        .fontSize(22)
                                }
                                .width(52)
                                .height(52)
                                .borderRadius(26)
                                .backgroundColor(if (this.isSpeaker) { 0xFFFFFF } else { 0x40FFFFFF })
                                .alignContent(Alignment.Center)
                                .onClick({ evt => this.handleToggleSpeaker() })
                                Text(if (this.isSpeaker) { "Speaker" } else { "Earpiece" })
                                    .fontSize(11)
                                    .fontColor(0xCCCCCC)
                                    .margin(top: 4)
                            }
                            .alignItems(HorizontalAlign.Center)

                            // 翻转摄像头按钮
                            Column {
                                Stack {
                                    Text("🔄")
                                        .fontSize(22)
                                }
                                .width(52)
                                .height(52)
                                .borderRadius(26)
                                .backgroundColor(0x40FFFFFF)
                                .alignContent(Alignment.Center)
                                .onClick({ evt => this.handleFlipCamera() })
                                Text("Flip")
                                    .fontSize(11)
                                    .fontColor(0xCCCCCC)
                                    .margin(top: 4)
                            }
                            .alignItems(HorizontalAlign.Center)

                            // 视频开关按钮
                            Column {
                                Stack {
                                    Text(if (this.isLocalVideoEnabled) { "📹" } else { "🚫" })
                                        .fontSize(22)
                                }
                                .width(52)
                                .height(52)
                                .borderRadius(26)
                                .backgroundColor(if (this.isLocalVideoEnabled) { 0x40FFFFFF } else { 0xFFFFFF })
                                .alignContent(Alignment.Center)
                                .onClick({ evt => this.handleToggleVideo() })
                                Text(if (this.isLocalVideoEnabled) { "Video" } else { "Video Off" })
                                    .fontSize(11)
                                    .fontColor(0xCCCCCC)
                                    .margin(top: 4)
                            }
                            .alignItems(HorizontalAlign.Center)

                            // 挂断按钮
                            Column {
                                Stack {
                                    Text("📞")
                                        .fontSize(26)
                                }
                                .width(60)
                                .height(60)
                                .borderRadius(30)
                                .backgroundColor(0xFF3B30)
                                .alignContent(Alignment.Center)
                                .onClick({ evt => this.handleEndCall() })
                                Text("End")
                                    .fontSize(11)
                                    .fontColor(0xCCCCCC)
                                    .margin(top: 4)
                            }
                            .alignItems(HorizontalAlign.Center)
                        }
                        .width(100.percent)
                        .justifyContent(FlexAlign.SpaceEvenly)
                        .alignItems(VerticalAlign.Top)
                    }
                    .width(100.percent)
                    .padding(top: 16, bottom: 32)
                    .backgroundColor(0x80000000)
                    .position(x: 0, y: 100.percent)
                    .markAnchor(x: 0, y: 120)
                }
            }
            .width(100.percent)
            .height(100.percent)
        }
        .hideTitleBar(true)
    }
}
