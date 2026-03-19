package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.{getNotificationMuteSettingsService}

/**
 * 通知静音设置弹窗组件（Phase NMUTE）
 *
 * 对应 iOS notificationMuteSettingsController ActionSheet
 * 选项: enable(unmute), 1h, 2d, disable(forever) — 覆盖 iOS 4 个 mute option
 * 额外支持 8h 间隔（iOS 无，仓颉增强）
 *
 * 用法：父组件通过 @State showMuteSheet 控制显示，传入 userId 和回调
 */
@Component
public class NotificationMuteSettingsUIComponent {
    public var userId: Int64 = 0
    public var onClose: () -> Unit = { => }
    public var onMuteApplied: (Int32) -> Unit = { _muteUntil: Int32 => }

    @State var isApplying: Bool = false

    private func applyMuteAndClose(muteUntil: Int32): Unit {
        if (this.userId == 0) {
            this.onClose()
            return
        }
        this.isApplying = true
        let uid = this.userId
        let muteVal = muteUntil
        let closeCb = this.onClose
        let appliedCb = this.onMuteApplied
        spawn {
            let service = getNotificationMuteSettingsService()
            let success = service.updateNotifySettings(uid, muteVal)
            launch {
                this.isApplying = false
                if (success) {
                    appliedCb(muteVal)
                }
                closeCb()
            }
        }
    }

    public func build() {
        Column {
            Column { }
                .width(100.percent)
                .layoutWeight(1)
                .backgroundColor(0x66000000)
                .onClick({ evt => this.onClose() })

            Column {
                Text("静音时长")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0x000000)
                    .margin(top: 20, bottom: 16)

                if (this.isApplying) {
                    LoadingProgress()
                        .width(32)
                        .height(32)
                        .margin(bottom: 16)
                } else {
                    Column {
                        this.buildMuteOption("取消静音", 0)
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        this.buildMuteOption("1 小时", 3600)
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        this.buildMuteOption("8 小时", 28800)
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        this.buildMuteOption("2 天", 172800)
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        this.buildMuteOption("永久静音", 2147483647)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16)
                }

                Button("取消")
                    .fontSize(17)
                    .fontColor(0x317AFF)
                    .backgroundColor(0x00000000)
                    .width(100.percent)
                    .height(44)
                    .margin(top: 16, bottom: 24)
                    .onClick({ evt => this.onClose() })
            }
            .width(100.percent)
            .backgroundColor(0xF2F2F7)
            .borderRadius(16)
            .alignItems(HorizontalAlign.Center)
        }
        .width(100.percent)
        .height(100.percent)
        .justifyContent(FlexAlign.End)
        .alignItems(HorizontalAlign.Center)
    }

    @Builder
    func buildMuteOption(label: String, durationSeconds: Int64) {
        Row {
            Text(label)
                .fontSize(17)
                .fontColor(0x000000)
                .layoutWeight(1)
        }
        .width(100.percent)
        .height(56)
        .padding(left: 16, right: 16)
        .onClick({ evt => this.applyMuteAndClose(this.computeMuteUntil(durationSeconds)) })
    }

    private func computeMuteUntil(durationSeconds: Int64): Int32 {
        if (durationSeconds <= 0) { return 0 }
        if (durationSeconds >= 2147483647) { return 2147483647 }
        let service = getNotificationMuteSettingsService()
        return service.muteUntilForDuration(durationSeconds)
    }
}
