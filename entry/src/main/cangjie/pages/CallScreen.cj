package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.getCallService
import ohos_app_cangjie_entry.models.CallSession
import ohos_app_cangjie_entry.models.formatCallDuration
import ohos_app_cangjie_entry.models.getCallStateText
import ohos_app_cangjie_entry.components.getCallControlIcon
import ohos_app_cangjie_entry.components.getCallControlLabel
import ohos_app_cangjie_entry.components.getCallControlBgColor
import ohos_app_cangjie_entry.components.getCallControlTextColor

/**
 * 语音通话界面 (Phase K7)
 * 
 * 对应 iOS CallController + CallControllerNode
 * 全屏通话界面，显示：
 * - 对方头像 + 姓名
 * - 通话状态文字
 * - 通话时长计时器
 * - 控制按钮（静音/扬声器/视频/挂断）
 * - 密钥验证 emoji
 */
@Component
public class CallScreen {
    @Consume var pageStack: NavPathStack
    @State var callState: String = "requesting"
    @State var callDuration: Int64 = 0
    @State var isMuted: Bool = false
    @State var isSpeaker: Bool = false
    @State var isVideoEnabled: Bool = false
    @State var peerName: String = ""
    @State var keyEmoji: String = ""
    @State var signalBars: Int32 = 4

    public func aboutToAppear(): Unit {
        let service = getCallService()
        match (service.getCurrentCall()) {
            case Some(call) =>
                this.peerName = call.peerName
                this.callState = call.state
                this.isVideoEnabled = call.isVideo
            case None =>
                this.peerName = "Unknown"
                this.callState = "terminated"
        }

        // 启动状态同步轮询
        let _ = spawn {
            var running = true
            while (running) {
                sleep(Duration.second * 1)
                let svc = getCallService()
                let callOpt = svc.getCurrentCall()
                launch {
                    match (callOpt) {
                        case Some(c) =>
                            this.callState = c.state
                            this.callDuration = c.duration
                            this.isMuted = c.isMuted
                            this.isSpeaker = c.isSpeaker
                            this.isVideoEnabled = c.isLocalVideoEnabled
                            this.keyEmoji = c.keyEmoji
                            this.signalBars = c.signalBars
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
    }

    private func handleEndCall(): Unit {
        getCallService().endCall()
        this.callState = "terminated"
        let _ = spawn {
            sleep(Duration.second * 1)
            getCallService().clearCurrentCall()
            launch {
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

    private func handleToggleVideo(): Unit {
        getCallService().toggleLocalVideo()
        this.isVideoEnabled = !this.isVideoEnabled
        // 如果开启视频，跳转到视频通话界面
        if (this.isVideoEnabled) {
            this.pageStack.pushPathByName("VideoCallScreen", "")
        }
    }

    private func getStatusText(): String {
        if (this.callState == "active") {
            return formatCallDuration(this.callDuration)
        }
        return getCallStateText(this.callState)
    }

    private func getSignalText(): String {
        if (this.signalBars >= 4) { return "●●●●" }
        if (this.signalBars == 3) { return "●●●○" }
        if (this.signalBars == 2) { return "●●○○" }
        if (this.signalBars == 1) { return "●○○○" }
        return "○○○○"
    }

    public func build() {
        NavDestination() {
            // 全屏深色背景
            Stack {
                // 背景渐变色
                Column {}
                    .width(100.percent)
                    .height(100.percent)
                    .backgroundColor(0x1C1C1E)

                Column {
                    // ==================== 顶部信号强度 ====================
                    if (this.callState == "active") {
                        Row {
                            Text(this.getSignalText())
                                .fontSize(10)
                                .fontColor(0x8E8E93)
                            Text("  encrypted  ")
                                .fontSize(11)
                                .fontColor(0x34C759)
                            Text("🔒")
                                .fontSize(12)
                        }
                        .margin(top: 60)
                    }

                    // ==================== 头像区域 ====================
                    Stack {
                        Text(if (this.peerName.size > 0) { this.peerName.toRuneArray()[0].toString() } else { "?" })
                            .fontSize(48)
                            .fontColor(0xFFFFFF)
                            .fontWeight(FontWeight.Bold)
                    }
                    .width(120)
                    .height(120)
                    .borderRadius(60)
                    .backgroundColor(0x317AFF)
                    .alignContent(Alignment.Center)
                    .margin(top: if (this.callState == "active") { 40 } else { 100 })

                    // ==================== 姓名 ====================
                    Text(this.peerName)
                        .fontSize(28)
                        .fontColor(0xFFFFFF)
                        .fontWeight(FontWeight.Medium)
                        .margin(top: 20)

                    // ==================== 状态 / 时长 ====================
                    Text(this.getStatusText())
                        .fontSize(17)
                        .fontColor(0x8E8E93)
                        .margin(top: 8)

                    // ==================== 密钥验证 emoji ====================
                    if (this.callState == "active" && this.keyEmoji.size > 0) {
                        Text(this.keyEmoji)
                            .fontSize(24)
                            .margin(top: 12)
                    }

                    // 弹性空间
                    Column {}.layoutWeight(1)

                    // ==================== 控制按钮 ====================
                    if (this.callState != "terminated") {
                        Row {
                            // 静音按钮
                            Column {
                                Stack {
                                    Text(getCallControlIcon("mute", this.isMuted))
                                        .fontSize(28)
                                }
                                .width(64)
                                .height(64)
                                .borderRadius(32)
                                .backgroundColor(getCallControlBgColor("mute", this.isMuted))
                                .alignContent(Alignment.Center)

                                Text(getCallControlLabel("mute"))
                                    .fontSize(12)
                                    .fontColor(0xFFFFFF)
                                    .margin(top: 8)
                            }
                            .alignItems(HorizontalAlign.Center)
                            .onClick({ evt => this.handleToggleMute() })

                            // 扬声器按钮
                            Column {
                                Stack {
                                    Text(getCallControlIcon("speaker", this.isSpeaker))
                                        .fontSize(28)
                                }
                                .width(64)
                                .height(64)
                                .borderRadius(32)
                                .backgroundColor(getCallControlBgColor("speaker", this.isSpeaker))
                                .alignContent(Alignment.Center)

                                Text(getCallControlLabel("speaker"))
                                    .fontSize(12)
                                    .fontColor(0xFFFFFF)
                                    .margin(top: 8)
                            }
                            .alignItems(HorizontalAlign.Center)
                            .onClick({ evt => this.handleToggleSpeaker() })

                            // 视频按钮
                            Column {
                                Stack {
                                    Text(getCallControlIcon("video", this.isVideoEnabled))
                                        .fontSize(28)
                                }
                                .width(64)
                                .height(64)
                                .borderRadius(32)
                                .backgroundColor(getCallControlBgColor("video", this.isVideoEnabled))
                                .alignContent(Alignment.Center)

                                Text(getCallControlLabel("video"))
                                    .fontSize(12)
                                    .fontColor(0xFFFFFF)
                                    .margin(top: 8)
                            }
                            .alignItems(HorizontalAlign.Center)
                            .onClick({ evt => this.handleToggleVideo() })
                        }
                        .width(100.percent)
                        .justifyContent(FlexAlign.SpaceEvenly)
                        .padding(left: 24, right: 24)
                        .margin(bottom: 24)

                        // 挂断按钮
                        Column {
                            Stack {
                                Text("📞")
                                    .fontSize(32)
                            }
                            .width(72)
                            .height(72)
                            .borderRadius(36)
                            .backgroundColor(0xFF3B30)
                            .alignContent(Alignment.Center)
                            .onClick({ evt => this.handleEndCall() })

                            Text("End")
                                .fontSize(12)
                                .fontColor(0xFFFFFF)
                                .margin(top: 8)
                        }
                        .alignItems(HorizontalAlign.Center)
                        .margin(bottom: 50)
                    } else {
                        // 已结束状态
                        Text("Call Ended")
                            .fontSize(17)
                            .fontColor(0x8E8E93)
                            .margin(bottom: 80)
                    }
                }
                .width(100.percent)
                .height(100.percent)
                .alignItems(HorizontalAlign.Center)
            }
            .width(100.percent)
            .height(100.percent)
        }
        .hideTitleBar(true)
    }
}
