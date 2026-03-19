package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.storage.*
import ohos_app_cangjie_entry.core.mtproto.{SHA256, ByteUtils}
import ohos_app_cangjie_entry.utils.getLocalAuthManager
import ohos_app_cangjie_entry.components.PasscodeInputFieldComponent

/**
 * Passcode Lock Settings (Phase P4-7)
 * 
 * 使用 AuthStorage Preferences 持久化：
 * - passcode_hash: 密码的 SHA256 哈希（不存明文）
 * - auto_lock_minutes: 自动锁定时间
 * 
 * 开启时：计算 hash → 写入 AuthStorage → 设置全局锁状态
 * 关闭时：验证当前密码 → 清除 AuthStorage
 * 重启后：MainAbility 检测 hasPasscode → 弹出锁屏
 */
@Component
public class AppLockPage {
    @Consume var pageStack: NavPathStack

    @State var isEnabled: Bool = false
    @State var passcode: String = ""
    @State var confirmPasscode: String = ""
    @State var oldPasscode: String = ""
    @State var newPasscode: String = ""
    @State var confirmNewPasscode: String = ""
    @State var autoLockIndex: Int64 = 1
    @State var statusMessage: String = ""
    @State var errorMessage: String = ""
    @State var isSettingUp: Bool = false
    @State var isChangingPasscode: Bool = false
    @State var changeStep: Int64 = 0
    @State var biometricEnabled: Bool = false
    @State var biometricAvailable: Bool = false

    protected override func aboutToAppear(): Unit {
        let storage = getAuthStorage()
        this.isEnabled = storage.hasPasscode()
        let minutes = storage.getAutoLockMinutes()
        this.autoLockIndex = this.minutesToIndex(minutes)
        this.biometricEnabled = storage.getBiometricEnabled()
        this.biometricAvailable = getLocalAuthManager().isBiometricAvailable()
        Hilog.info(0, "CjTelegram", "[AppLockPage] Loaded: enabled=${this.isEnabled}, autoLock=${minutes}min, biometric=${this.biometricAvailable}")
    }

    private func minutesToIndex(minutes: Int32): Int64 {
        if (minutes <= 0) { return 0 }
        if (minutes <= 1) { return 1 }
        if (minutes <= 5) { return 2 }
        if (minutes <= 60) { return 3 }
        return 4
    }

    private func indexToMinutes(index: Int64): Int32 {
        if (index == 0) { return 0 }
        if (index == 1) { return 1 }
        if (index == 2) { return 5 }
        if (index == 3) { return 60 }
        return 300
    }

    private func hashPasscode(code: String): String {
        let bytes = passcodeToBytes(code)
        let hash = SHA256.hash(bytes)
        return ByteUtils.toHex(hash)
    }

    private func enablePasscode() {
        if (this.passcode.size < 4) {
            this.errorMessage = "Passcode must be at least 4 digits"
            return
        }
        if (this.passcode != this.confirmPasscode) {
            this.errorMessage = "Passcodes do not match"
            return
        }
        let hash = this.hashPasscode(this.passcode)
        let storage = getAuthStorage()
        storage.savePasscodeHash(hash)
        storage.saveAutoLockMinutes(this.indexToMinutes(this.autoLockIndex))
        this.isEnabled = true
        this.isSettingUp = false
        this.passcode = ""
        this.confirmPasscode = ""
        this.errorMessage = ""
        this.statusMessage = "Passcode lock enabled"
        setAppLocked(false)
        Hilog.info(0, "CjTelegram", "[AppLockPage] Passcode enabled, hash stored")
    }

    private func disablePasscode() {
        if (this.passcode.size == 0) {
            this.errorMessage = "Enter your current passcode to disable"
            return
        }
        let storage = getAuthStorage()
        if (storage.verifyPasscode(this.passcode)) {
            storage.clearPasscode()
            this.isEnabled = false
            this.passcode = ""
            this.errorMessage = ""
            this.statusMessage = "Passcode lock disabled"
            setAppLocked(false)
            Hilog.info(0, "CjTelegram", "[AppLockPage] Passcode disabled, storage cleared")
        } else {
            storage.recordFailedAttempt()
            this.passcode = ""
            this.errorMessage = "Incorrect passcode"
        }
    }

    private func changePasscode() {
        if (this.oldPasscode.size == 0) {
            this.errorMessage = "Enter your current passcode"
            return
        }
        let storage = getAuthStorage()
        if (!storage.verifyPasscode(this.oldPasscode)) {
            storage.recordFailedAttempt()
            this.oldPasscode = ""
            this.errorMessage = "Incorrect passcode"
            return
        }
        if (this.newPasscode.size < 4) {
            this.errorMessage = "New passcode must be at least 4 digits"
            return
        }
        if (this.newPasscode != this.confirmNewPasscode) {
            this.errorMessage = "New passcodes do not match"
            return
        }
        let hash = this.hashPasscode(this.newPasscode)
        storage.savePasscodeHash(hash)
        this.isChangingPasscode = false
        this.changeStep = 0
        this.oldPasscode = ""
        this.newPasscode = ""
        this.confirmNewPasscode = ""
        this.errorMessage = ""
        this.statusMessage = "Passcode changed"
        Hilog.info(0, "CjTelegram", "[AppLockPage] Passcode changed")
    }

    private func saveAutoLock(index: Int64) {
        this.autoLockIndex = index
        let minutes = this.indexToMinutes(index)
        let storage = getAuthStorage()
        storage.saveAutoLockMinutes(minutes)
        Hilog.info(0, "CjTelegram", "[AppLockPage] Auto-lock set to ${minutes} minutes")
    }

    private func toggleBiometric() {
        this.biometricEnabled = !this.biometricEnabled
        let storage = getAuthStorage()
        storage.saveBiometricEnabled(this.biometricEnabled)
        Hilog.info(0, "CjTelegram", "[AppLockPage] Biometric unlock: ${this.biometricEnabled}")
    }

    private func appendDigit(d: String) {
        this.errorMessage = ""
        if (this.isChangingPasscode) {
            if (this.changeStep == 1) { this.oldPasscode = this.oldPasscode + d }
            else if (this.changeStep == 2) { this.newPasscode = this.newPasscode + d }
            else { this.confirmNewPasscode = this.confirmNewPasscode + d }
        } else if (this.isEnabled && !this.isSettingUp) {
            this.passcode = this.passcode + d
        } else {
            if (this.confirmPasscode.size == 0 && this.passcode.size < 6) {
                this.passcode = this.passcode + d
            } else if (this.passcode.size >= 4) {
                this.confirmPasscode = this.confirmPasscode + d
            }
        }
    }

    private func backspaceDigit() {
        this.errorMessage = ""
        if (this.isChangingPasscode) {
            if (this.changeStep == 1 && this.oldPasscode.size > 0) {
                this.oldPasscode = this.oldPasscode[0..this.oldPasscode.size - 1]
            } else if (this.changeStep == 2 && this.newPasscode.size > 0) {
                this.newPasscode = this.newPasscode[0..this.newPasscode.size - 1]
            } else if (this.changeStep == 3 && this.confirmNewPasscode.size > 0) {
                this.confirmNewPasscode = this.confirmNewPasscode[0..this.confirmNewPasscode.size - 1]
            }
        } else if (this.confirmPasscode.size > 0) {
            this.confirmPasscode = this.confirmPasscode[0..this.confirmPasscode.size - 1]
        } else if (this.passcode.size > 0) {
            this.passcode = this.passcode[0..this.passcode.size - 1]
        }
    }

    private func getDisplayDots(): String {
        if (this.isChangingPasscode) {
            if (this.changeStep == 1) { return this.oldPasscode }
            if (this.changeStep == 2) { return this.newPasscode }
            return this.confirmNewPasscode
        }
        if (this.confirmPasscode.size > 0) { return this.confirmPasscode }
        return this.passcode
    }

    private func getDotsDisplay(): String {
        let s = this.getDisplayDots()
        var result = ""
        var i: Int64 = 0
        while (i < s.size) {
            result = result + "*"
            i = i + 1
        }
        return result
    }

    public func build() {
        NavDestination() {
            Column {
                Row {
                    Text("←")
                        .fontSize(20)
                        .fontColor(0x007AFF)
                        .onClick({ evt => this.pageStack.pop() })
                    Blank().layoutWeight(1)
                    Text("Passcode Lock")
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0x000000)
                    Blank().layoutWeight(1)
                    Row { }.width(40)
                }
                .width(100.percent)
                .height(56)
                .padding(left: 16, right: 16)
                .backgroundColor(0xFFFFFF)
                .alignItems(VerticalAlign.Center)

                Scroll {
                    Column {
                        // Error / Status messages
                        if (this.errorMessage.size > 0) {
                            Text(this.errorMessage)
                                .fontSize(14).fontColor(0xFF3B30)
                                .margin(left: 16, right: 16, top: 8)
                                .width(100.percent)
                        }
                        if (this.statusMessage.size > 0) {
                            Text(this.statusMessage)
                                .fontSize(14).fontColor(0x34C759)
                                .margin(left: 16, right: 16, top: 8)
                                .width(100.percent)
                        }

                        if (this.isChangingPasscode) {
                            // ===== CHANGE PASSCODE FLOW =====
                            Text(if (this.changeStep == 1) { "Enter current passcode" }
                                else if (this.changeStep == 2) { "Enter new passcode" }
                                else { "Confirm new passcode" })
                                .fontSize(17).fontColor(0x000000)
                                .margin(left: 16, top: 24, bottom: 8).width(100.percent)

                            Column {
                                PasscodeInputFieldComponent(
                                    codeLength: 6,
                                    filledCount: Int32(this.getDisplayDots().size),
                                    showError: this.errorMessage.size > 0
                                )
                                if (this.getDisplayDots().size == 0) {
                                    Text("Tap to enter")
                                        .fontSize(14).fontColor(0x8E8E93)
                                        .margin(top: 8)
                                }
                                Row {
                                    Button("1").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                        .onClick({ evt => this.appendDigit("1") })
                                    Button("2").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                        .onClick({ evt => this.appendDigit("2") })
                                    Button("3").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                        .onClick({ evt => this.appendDigit("3") })
                                }
                                .width(100.percent).margin(top: 8)
                                Row {
                                    Button("4").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                        .onClick({ evt => this.appendDigit("4") })
                                    Button("5").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                        .onClick({ evt => this.appendDigit("5") })
                                    Button("6").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                        .onClick({ evt => this.appendDigit("6") })
                                }
                                .width(100.percent).margin(top: 8)
                                Row {
                                    Button("7").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                        .onClick({ evt => this.appendDigit("7") })
                                    Button("8").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                        .onClick({ evt => this.appendDigit("8") })
                                    Button("9").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                        .onClick({ evt => this.appendDigit("9") })
                                }
                                .width(100.percent).margin(top: 8)
                                Row {
                                    Blank().layoutWeight(1)
                                    Button("0").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                        .onClick({ evt => this.appendDigit("0") })
                                    Button("←").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                        .onClick({ evt => this.backspaceDigit() })
                                }
                                .width(100.percent).margin(top: 8)
                            }
                            .padding(16).backgroundColor(0xFFFFFF).borderRadius(12).margin(left: 16, right: 16)

                            Row {
                                Button("Back")
                                    .fontSize(16).fontColor(0x007AFF).backgroundColor(0x00000000)
                                    .onClick({ evt =>
                                        if (this.changeStep == 1) {
                                            this.isChangingPasscode = false
                                            this.changeStep = 0
                                            this.oldPasscode = ""
                                        } else {
                                            this.changeStep = this.changeStep - 1
                                            if (this.changeStep == 1) { this.oldPasscode = "" }
                                            else if (this.changeStep == 2) { this.newPasscode = ""; this.confirmNewPasscode = "" }
                                        }
                                        this.errorMessage = ""
                                    })
                                Blank().layoutWeight(1)
                                if (this.changeStep == 1 && this.oldPasscode.size >= 4) {
                                    Button("Next")
                                        .fontSize(16).fontColor(0x007AFF).backgroundColor(0x00000000)
                                        .onClick({ evt => this.changeStep = 2 })
                                } else if (this.changeStep == 2 && this.newPasscode.size >= 4) {
                                    Button("Next")
                                        .fontSize(16).fontColor(0x007AFF).backgroundColor(0x00000000)
                                        .onClick({ evt => this.changeStep = 3 })
                                } else if (this.changeStep == 3 && this.confirmNewPasscode.size >= 4) {
                                    Button("Change")
                                        .fontSize(16).fontColor(0x007AFF).backgroundColor(0x00000000)
                                        .onClick({ evt => this.changePasscode() })
                                }
                            }
                            .width(100.percent).margin(left: 16, right: 16, top: 16, bottom: 32)
                        } else if (this.isEnabled && !this.isSettingUp) {
                            // ===== ENABLED: Show status + disable option =====
                            Text("STATUS")
                                .fontSize(13).fontColor(0x8E8E93)
                                .margin(left: 16, top: 16, bottom: 8).width(100.percent)

                            Column {
                                Row {
                                    Text("🔒").fontSize(20).margin(right: 12)
                                    Text("Passcode Lock")
                                        .fontSize(17).fontColor(0x000000).layoutWeight(1)
                                    Text("On")
                                        .fontSize(15).fontColor(0x34C759)
                                }
                                .width(100.percent).height(56)
                                .padding(left: 16, right: 16)
                            }
                            .backgroundColor(0xFFFFFF).borderRadius(12)
                            .margin(left: 16, right: 16)

                            if (this.biometricAvailable) {
                                Text("UNLOCK WITH BIOMETRIC")
                                    .fontSize(13).fontColor(0x8E8E93)
                                    .margin(left: 16, top: 24, bottom: 8).width(100.percent)

                                Column {
                                    Row {
                                        Text("👆").fontSize(20).margin(right: 12)
                                        Text("Use fingerprint or face to unlock")
                                            .fontSize(17).fontColor(0x000000).layoutWeight(1)
                                        if (this.biometricEnabled) { Text("✓").fontSize(17).fontColor(0x007AFF) }
                                    }
                                    .width(100.percent).height(56)
                                    .padding(left: 16, right: 16)
                                    .onClick({ evt => this.toggleBiometric() })
                                }
                                .backgroundColor(0xFFFFFF).borderRadius(12)
                                .margin(left: 16, right: 16)
                            }

                            // Auto-Lock: Disabled/1min/5min/1hr/5hr
                            Text("AUTO-LOCK")
                                .fontSize(13).fontColor(0x8E8E93)
                                .margin(left: 16, top: 24, bottom: 8).width(100.percent)

                            Column {
                                Row {
                                    Text("Disabled").fontSize(17).fontColor(0x000000).layoutWeight(1)
                                    if (this.autoLockIndex == 0) { Text("✓").fontSize(17).fontColor(0x007AFF) }
                                }
                                .width(100.percent).height(44).padding(left: 16, right: 16)
                                .onClick({ evt => this.saveAutoLock(0) })
                                Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                                Row {
                                    Text("1 minute").fontSize(17).fontColor(0x000000).layoutWeight(1)
                                    if (this.autoLockIndex == 1) { Text("✓").fontSize(17).fontColor(0x007AFF) }
                                }
                                .width(100.percent).height(44).padding(left: 16, right: 16)
                                .onClick({ evt => this.saveAutoLock(1) })
                                Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                                Row {
                                    Text("5 minutes").fontSize(17).fontColor(0x000000).layoutWeight(1)
                                    if (this.autoLockIndex == 2) { Text("✓").fontSize(17).fontColor(0x007AFF) }
                                }
                                .width(100.percent).height(44).padding(left: 16, right: 16)
                                .onClick({ evt => this.saveAutoLock(2) })
                                Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                                Row {
                                    Text("1 hour").fontSize(17).fontColor(0x000000).layoutWeight(1)
                                    if (this.autoLockIndex == 3) { Text("✓").fontSize(17).fontColor(0x007AFF) }
                                }
                                .width(100.percent).height(44).padding(left: 16, right: 16)
                                .onClick({ evt => this.saveAutoLock(3) })
                                Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                                Row {
                                    Text("5 hours").fontSize(17).fontColor(0x000000).layoutWeight(1)
                                    if (this.autoLockIndex == 4) { Text("✓").fontSize(17).fontColor(0x007AFF) }
                                }
                                .width(100.percent).height(44).padding(left: 16, right: 16)
                                .onClick({ evt => this.saveAutoLock(4) })
                            }
                            .backgroundColor(0xFFFFFF).borderRadius(12)
                            .margin(left: 16, right: 16)

                            // Biometric unlock toggle
                            Text("UNLOCK OPTIONS")
                                .fontSize(13).fontColor(0x8E8E93)
                                .margin(left: 16, top: 24, bottom: 8).width(100.percent)

                            Column {
                                Row {
                                    Text("Use Face ID / Fingerprint").fontSize(17).fontColor(0x000000).layoutWeight(1)
                                    Row {
                                        if (this.biometricEnabled) { Text("On").fontSize(15).fontColor(0x007AFF) }
                                        else { Text("Off").fontSize(15).fontColor(0x8E8E93) }
                                    }
                                    .onClick({ evt => this.toggleBiometric() })
                                }
                                .width(100.percent).height(56).padding(left: 16, right: 16)
                            }
                            .backgroundColor(0xFFFFFF).borderRadius(12)
                            .margin(left: 16, right: 16)

                            // Change Passcode
                            Text("CHANGE PASSCODE")
                                .fontSize(13).fontColor(0x8E8E93)
                                .margin(left: 16, top: 24, bottom: 8).width(100.percent)

                            Button("Change Passcode")
                                .width(100.percent).height(48)
                                .fontSize(16).fontColor(0x007AFF)
                                .backgroundColor(0x00000000).borderRadius(12)
                                .margin(left: 16, right: 16)
                                .onClick({ evt =>
                                    this.isChangingPasscode = true
                                    this.changeStep = 1
                                    this.oldPasscode = ""
                                    this.newPasscode = ""
                                    this.confirmNewPasscode = ""
                                    this.errorMessage = ""
                                })

                            // Disable section
                            Text("TURN OFF")
                                .fontSize(13).fontColor(0x8E8E93)
                                .margin(left: 16, top: 24, bottom: 8).width(100.percent)

                            if (getAuthStorage().isLockedOut()) {
                                Text("Too many failed attempts. Try again in ${getAuthStorage().getLockoutRemainingSeconds()} seconds.")
                                    .fontSize(14).fontColor(0xFF3B30)
                                    .margin(left: 16, right: 16, top: 8, bottom: 16)
                                    .width(100.percent)
                            } else {
                                Column {
                                    Text(if (this.getDotsDisplay().size > 0) { this.getDotsDisplay() } else { "Enter current passcode" })
                                        .fontSize(18).fontColor(if (this.getDisplayDots().size > 0) { 0x000000 } else { 0x8E8E93 })
                                        .width(100.percent).height(48)
                                        .textAlign(TextAlign.Center)
                                    Row {
                                        Button("1").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                            .onClick({ evt => this.appendDigit("1") })
                                        Button("2").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                            .onClick({ evt => this.appendDigit("2") })
                                        Button("3").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                            .onClick({ evt => this.appendDigit("3") })
                                    }
                                    .width(100.percent).margin(top: 8)
                                    Row {
                                        Button("4").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                            .onClick({ evt => this.appendDigit("4") })
                                        Button("5").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                            .onClick({ evt => this.appendDigit("5") })
                                        Button("6").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                            .onClick({ evt => this.appendDigit("6") })
                                    }
                                    .width(100.percent).margin(top: 8)
                                    Row {
                                        Button("7").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                            .onClick({ evt => this.appendDigit("7") })
                                        Button("8").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                            .onClick({ evt => this.appendDigit("8") })
                                        Button("9").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                            .onClick({ evt => this.appendDigit("9") })
                                    }
                                    .width(100.percent).margin(top: 8)
                                    Row {
                                        Blank().layoutWeight(1)
                                        Button("0").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                            .onClick({ evt => this.appendDigit("0") })
                                        Button("←").fontSize(24).layoutWeight(1).height(56).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                            .onClick({ evt => this.backspaceDigit() })
                                    }
                                    .width(100.percent).margin(top: 8)
                                }
                                .padding(16)
                                .backgroundColor(0xFFFFFF).borderRadius(12)
                                .margin(left: 16, right: 16)
                            }

                            Button("Turn Off Passcode")
                                .width(100.percent).height(48)
                                .fontSize(16).fontColor(0xFF3B30)
                                .backgroundColor(0x00000000).borderRadius(12)
                                .borderWidth(1).borderColor(0xFF3B30)
                                .margin(left: 16, right: 16, top: 16, bottom: 32)
                                .enabled(!getAuthStorage().isLockedOut())
                                .onClick({ evt => this.disablePasscode() })

                        } else {
                            // ===== DISABLED or SETTING UP: Show setup form =====
                            Text("SET PASSCODE")
                                .fontSize(13).fontColor(0x8E8E93)
                                .margin(left: 16, top: 16, bottom: 8).width(100.percent)

                            Column {
                                TextInput(text: this.passcode, placeholder: "Enter passcode (4+ digits)")
                                    .width(100.percent).height(44)
                                    .backgroundColor(0x00000000)
                                    .onChange({ value: String =>
                                        this.passcode = value
                                        this.errorMessage = ""
                                    })
                                Divider().color(0xE5E5EA).strokeWidth(1)
                                TextInput(text: this.confirmPasscode, placeholder: "Confirm passcode")
                                    .width(100.percent).height(44)
                                    .backgroundColor(0x00000000)
                                    .onChange({ value: String =>
                                        this.confirmPasscode = value
                                        this.errorMessage = ""
                                    })
                            }
                            .padding(left: 16, right: 16)
                            .backgroundColor(0xFFFFFF).borderRadius(12)
                            .margin(left: 16, right: 16)

                            Button("Enable Passcode Lock")
                                .width(100.percent).height(48)
                                .fontSize(16).fontColor(0xFFFFFF)
                                .backgroundColor(0x34C759).borderRadius(12)
                                .margin(left: 16, right: 16, top: 16)
                                .enabled(this.passcode.size >= 4 && this.confirmPasscode.size >= 4 && this.passcode == this.confirmPasscode)
                                .onClick({ evt => this.enablePasscode() })

                            Text("Your passcode protects your app data. It is stored as a SHA256 hash and never sent to the server.")
                                .fontSize(13).fontColor(0x8E8E93)
                                .margin(left: 16, right: 16, top: 16, bottom: 32)
                                .width(100.percent)
                        }
                    }
                }
                .layoutWeight(1)
                .backgroundColor(0xF2F2F7)
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xF2F2F7)
        }
        .hideTitleBar(true)
    }
}

/**
 * 将密码字符串转为 UTF-8 字节数组
 */
func passcodeToBytes(code: String): Array<Byte> {
    let runes = code.toRuneArray()
    let result = Array<Byte>(runes.size, repeat: 0)
    var i: Int64 = 0
    while (i < runes.size) {
        result[i] = UInt8(UInt32(runes[i]) & 0xFF)
        i = i + 1
    }
    return result
}

// ==================== 全局锁状态管理 ====================

private var _appLocked: Bool = true

/**
 * 检查 app 是否被锁定
 */
public func isAppLocked(): Bool {
    let storage = getAuthStorage()
    if (!storage.hasPasscode()) {
        return false
    }
    return _appLocked
}

/**
 * 设置 app 锁定状态
 */
public func setAppLocked(locked: Bool) {
    _appLocked = locked
}

/**
 * 验证密码并解锁
 */
public func verifyAndUnlock(code: String): Bool {
    let bytes = passcodeToBytes(code)
    let hash = SHA256.hash(bytes)
    let hexHash = ByteUtils.toHex(hash)
    let storage = getAuthStorage()
    let storedHash = storage.getPasscodeHash()
    if (hexHash == storedHash) {
        _appLocked = false
        Hilog.info(0, "CjTelegram", "[AppLock] Passcode verified, unlocked")
        return true
    }
    Hilog.info(0, "CjTelegram", "[AppLock] Passcode incorrect")
    return false
}
