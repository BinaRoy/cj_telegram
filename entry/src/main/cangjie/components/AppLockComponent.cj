package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.getAppLockService

/**
 * AppLockComponent — 应用锁设置组件
 *
 * 对应 iOS LockedWindowCoveringView / AppLock 设置区域
 * 封装 AppLockService 调用，提供：启用/禁用、自动锁定、生物识别开关
 * 可嵌入 PrivacySettingsPage 或作为独立设置区块使用
 */
@Component
public class AppLockComponent {
    public var onNavigateToFullPage: () -> Unit = { => }

    @State var hasPasscode: Bool = false
    @State var autoLockMinutes: Int32 = 0
    @State var biometricEnabled: Bool = false
    @State var biometricAvailable: Bool = false

    protected override func aboutToAppear(): Unit {
        this.refreshState()
    }

    private func refreshState(): Unit {
        let svc = getAppLockService()
        this.hasPasscode = svc.hasPasscode()
        this.autoLockMinutes = svc.getAutoLockMinutes()
        this.biometricEnabled = svc.getBiometricEnabled()
        this.biometricAvailable = svc.isBiometricAvailable()
    }

    private func getAutoLockLabel(): String {
        if (this.autoLockMinutes <= 0) { return "Disabled" }
        if (this.autoLockMinutes == 1) { return "1 minute" }
        if (this.autoLockMinutes <= 5) { return "5 minutes" }
        if (this.autoLockMinutes <= 60) { return "1 hour" }
        return "5 hours"
    }

    public func build() {
        Column {
            Row {
                Text("🔒")
                    .fontSize(20)
                    .margin(right: 12)
                Text("Passcode Lock")
                    .fontSize(17)
                    .fontColor(0x000000)
                    .layoutWeight(1)
                Text(if (this.hasPasscode) { "On" } else { "Off" })
                    .fontSize(15)
                    .fontColor(if (this.hasPasscode) { 0x34C759 } else { 0x8E8E93 })
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)
            .onClick({ _evt =>
                this.onNavigateToFullPage()
            })

            Divider()
                .color(0xE5E5EA)
                .strokeWidth(1)
                .margin(left: 16)

            if (this.hasPasscode) {
                Row {
                    Text("Auto-Lock")
                        .fontSize(17)
                        .fontColor(0x000000)
                        .layoutWeight(1)
                    Text(this.getAutoLockLabel())
                        .fontSize(15)
                        .fontColor(0x8E8E93)
                }
                .width(100.percent)
                .height(50)
                .padding(left: 16, right: 16)
                .alignItems(VerticalAlign.Center)

                if (this.biometricAvailable) {
                    Divider()
                        .color(0xE5E5EA)
                        .strokeWidth(1)
                        .margin(left: 16)
                    Row {
                        Text("Biometric Unlock")
                            .fontSize(17)
                            .fontColor(0x000000)
                            .layoutWeight(1)
                        Text(if (this.biometricEnabled) { "On" } else { "Off" })
                            .fontSize(15)
                            .fontColor(if (this.biometricEnabled) { 0x007AFF } else { 0x8E8E93 })
                    }
                    .width(100.percent)
                    .height(50)
                    .padding(left: 16, right: 16)
                    .alignItems(VerticalAlign.Center)
                }
            }
        }
        .width(100.percent)
        .backgroundColor(0xFFFFFF)
        .borderRadius(12)
    }
}
