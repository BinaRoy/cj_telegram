package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import ohos_app_cangjie_entry.services.getAppLockStateService
import ohos_app_cangjie_entry.core.storage.getAuthStorage
import ohos_app_cangjie_entry.utils.getLocalAuthManager

/**
 * App Lock State Component (app_lock_state)
 *
 * Reusable lock screen overlay. Uses AppLockStateService.
 * Shows lock screen when app is locked. Can be embedded in root view.
 *
 * Usage: Parent passes @Link isLocked, @Link lockError, @Prop showBiometricButton.
 */
@Component
public class AppLockStateComponent {
    @State var lockError: String = ""
    var showBiometricButton: Bool = false
    public var onUnlock: () -> Unit = { => }

    @State var passcode: String = ""

    private func appendDigit(d: String): Unit {
        this.passcode = this.passcode + d
        this.lockError = ""
    }

    private func backspaceDigit(): Unit {
        this.lockError = ""
        if (this.passcode.size > 0) {
            this.passcode = this.passcode[0..this.passcode.size - 1]
        }
    }

    private func getDotsDisplay(): String {
        var result = ""
        var i: Int64 = 0
        while (i < this.passcode.size) {
            result = result + "*"
            i = i + 1
        }
        return result
    }

    private func submitPasscode(): Unit {
        if (this.passcode.size == 0) {
            return
        }
        let service = getAppLockStateService()
        let storage = getAuthStorage()
        if (storage.isLockedOut()) {
            this.lockError = "Too many failed attempts. Try again in ${storage.getLockoutRemainingSeconds()} seconds."
            return
        }
        let success = service.verifyAndUnlock(this.passcode)
        if (success) {
            this.passcode = ""
            this.lockError = ""
            this.onUnlock()
        } else {
            service.recordFailedAttempt()
            this.lockError = "Incorrect passcode"
            this.passcode = ""
        }
    }

    private func doBiometricUnlock(): Unit {
        getLocalAuthManager().authenticateWithBiometric("Unlock CJ Telegram", { success: Bool, msg: String =>
            launch {
                if (success) {
                    getAppLockStateService().unlock()
                    this.passcode = ""
                    this.lockError = ""
                    this.onUnlock()
                } else {
                    this.lockError = if (msg.size > 0) { msg } else { "Biometric failed" }
                }
            }
        })
    }

    public func build() {
        Column {
            Column {
                Text("🔒")
                    .fontSize(60)
            }
            .width(80)
            .height(80)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .margin(top: 120, bottom: 24)

            Text("CJ Telegram is Locked")
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .margin(bottom: 8)

            Text("Enter your passcode to unlock")
                .fontSize(14)
                .fontColor(0x8E8E93)
                .margin(bottom: 24)

            if (this.lockError.size > 0) {
                Text(this.lockError)
                    .fontSize(14)
                    .fontColor(0xFF3B30)
                    .margin(bottom: 16)
            }

            if (getAuthStorage().isLockedOut()) {
                Text("Too many failed attempts. Try again in ${getAuthStorage().getLockoutRemainingSeconds()} seconds.")
                    .fontSize(14)
                    .fontColor(0xFF3B30)
                    .margin(bottom: 16)
            } else {
                Column {
                    Text(if (this.getDotsDisplay().size > 0) { this.getDotsDisplay() } else { "Enter passcode" })
                        .fontSize(20)
                        .fontColor(if (this.passcode.size > 0) { 0x000000 } else { 0x8E8E93 })
                        .width(200)
                        .height(40)
                        .textAlign(TextAlign.Center)
                    Row {
                        Button("1").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                            .onClick({ evt => this.appendDigit("1") })
                        Button("2").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                            .onClick({ evt => this.appendDigit("2") })
                        Button("3").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                            .onClick({ evt => this.appendDigit("3") })
                    }
                    .width(220).margin(top: 8)
                    Row {
                        Button("4").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                            .onClick({ evt => this.appendDigit("4") })
                        Button("5").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                            .onClick({ evt => this.appendDigit("5") })
                        Button("6").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                            .onClick({ evt => this.appendDigit("6") })
                    }
                    .width(220).margin(top: 8)
                    Row {
                        Button("7").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                            .onClick({ evt => this.appendDigit("7") })
                        Button("8").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                            .onClick({ evt => this.appendDigit("8") })
                        Button("9").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                            .onClick({ evt => this.appendDigit("9") })
                    }
                    .width(220).margin(top: 8)
                    Row {
                        Blank().width(64).height(64)
                        Button("0").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                            .onClick({ evt => this.appendDigit("0") })
                        Button("←").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                            .onClick({ evt => this.backspaceDigit() })
                    }
                    .width(220).margin(top: 8)
                }
                .margin(bottom: 16)

                Button("Unlock")
                    .width(200)
                    .height(44)
                    .margin(top: 8)
                    .borderRadius(22)
                    .backgroundColor(if (this.passcode.size >= 4) { 0x007AFF } else { 0xCCCCCC })
                    .fontColor(0xFFFFFF)
                    .fontSize(16)
                    .enabled(this.passcode.size >= 4)
                    .onClick({ evt => this.submitPasscode() })
            }

            if (this.showBiometricButton) {
                Button("👆 Unlock with biometric")
                    .width(200)
                    .height(44)
                    .margin(top: 12)
                    .borderRadius(22)
                    .backgroundColor(0xF2F2F7)
                    .fontColor(0x007AFF)
                    .fontSize(14)
                    .onClick({ evt =>
                        this.doBiometricUnlock()
                    })
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xFFFFFF)
        .alignItems(HorizontalAlign.Center)
    }
}
