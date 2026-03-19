package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*

/**
 * CallPageToastContainerNode — 通话中 Toast 通知容器 (TelegramCallsUI)
 *
 * 对应 iOS CallControllerToastContainerNode
 * 用于在通话界面显示提示条：摄像头关闭、麦克风关闭、静音、电量低等。
 *
 * 参考: Telegram-iOS CallControllerToastNode.swift, CallControllerToastItemNode
 */
@Component
public class CallPageToastContainerNode {
    // Toast 内容位掩码: 1=camera, 2=microphone, 4=mute, 8=battery
    public var contentFlags: Int32 = 0
    public var title: String = ""

    public func build() {
        Column {
            if ((this.contentFlags & 1) != 0) {
                Row {
                    Text("📷")
                        .fontSize(18)
                        .margin(right: 8)
                    Text("Camera off")
                        .fontSize(14)
                        .fontColor(0xFFFFFF)
                }
                .padding(left: 12, right: 12, top: 8, bottom: 8)
                .backgroundColor(0xCC000000)
                .borderRadius(8)
                .margin(bottom: 6)
            }
            if ((this.contentFlags & 2) != 0) {
                Row {
                    Text("🎤")
                        .fontSize(18)
                        .margin(right: 8)
                    Text("Microphone off")
                        .fontSize(14)
                        .fontColor(0xFFFFFF)
                }
                .padding(left: 12, right: 12, top: 8, bottom: 8)
                .backgroundColor(0xCC000000)
                .borderRadius(8)
                .margin(bottom: 6)
            }
            if ((this.contentFlags & 4) != 0) {
                Row {
                    Text("🔇")
                        .fontSize(18)
                        .margin(right: 8)
                    Text("Your microphone is off")
                        .fontSize(14)
                        .fontColor(0xFFFFFF)
                }
                .padding(left: 12, right: 12, top: 8, bottom: 8)
                .backgroundColor(0xCC000000)
                .borderRadius(8)
                .margin(bottom: 6)
            }
            if ((this.contentFlags & 8) != 0) {
                Row {
                    Text("🔋")
                        .fontSize(18)
                        .margin(right: 8)
                    Text("Low battery")
                        .fontSize(14)
                        .fontColor(0xFFFFFF)
                }
                .padding(left: 12, right: 12, top: 8, bottom: 8)
                .backgroundColor(0xCC000000)
                .borderRadius(8)
                .margin(bottom: 6)
            }
        }
        .alignItems(HorizontalAlign.Start)
    }
}
