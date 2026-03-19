package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.*
import ohos_app_cangjie_entry.services.*

/**
 * Two-Step Verification Settings Page (Phase P4-6)
 * 
 * 使用真实 API：
 * - aboutToAppear: account.getPassword 获取当前 2FA 状态
 * - 启用密码: account.updatePasswordSettings + SRP 新密码 hash
 * - 关闭密码: account.updatePasswordSettings + 当前密码 SRP 证明
 * - 修改 hint/email: 同上
 */
@Component
public class TwoFactorAuthPage {
    @Consume var pageStack: NavPathStack

    @State var isEnabled: Bool = false
    @State var isLoading: Bool = true
    @State var isSaving: Bool = false
    @State var password: String = ""
    @State var confirmPassword: String = ""
    @State var currentPassword: String = ""
    @State var hint: String = ""
    @State var recoveryEmail: String = ""
    @State var statusMessage: String = ""
    @State var errorMessage: String = ""
    @State var serverHint: String = ""
    @State var emailUnconfirmedPattern: String = ""
    @State var resetUntilDate: Int32 = 0
    @State var confirmEmailCode: String = ""
    @State var isConfirmingEmail: Bool = false

    // Cached algo params from server
    private var algoG: Int32 = 0
    private var algoP: Array<Byte> = Array<Byte>(0, repeat: 0)
    private var algoSalt1: Array<Byte> = Array<Byte>(0, repeat: 0)
    private var algoSalt2: Array<Byte> = Array<Byte>(0, repeat: 0)
    private var hasExistingPassword: Bool = false

    protected override func aboutToAppear(): Unit {
        this.loadPasswordState()
    }

    private func loadPasswordState() {
        this.isLoading = true
        this.errorMessage = ""
        spawn {
            var errMsg = ""
            var enabled = false
            var hint = ""
            var hasPass = false
            var emailPattern = ""
            var g: Int32 = 0
            var p = Array<Byte>(0, repeat: 0)
            var salt1 = Array<Byte>(0, repeat: 0)
            var salt2 = Array<Byte>(0, repeat: 0)
            try {
                let authService = getRealAuthService()
                let info = authService.getPasswordInfo()

                hasPass = info.hasPassword
                enabled = info.hasPassword
                hint = info.hint
                emailPattern = info.emailUnconfirmedPattern
                g = info.algoG
                p = info.algoP
                salt1 = info.algoSalt1
                salt2 = info.algoSalt2

                Hilog.info(0, "CjTelegram", "[2FA-Settings] Loaded: hasPassword=${info.hasPassword}, hint='${info.hint}', emailPattern='${info.emailUnconfirmedPattern}'")
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[2FA-Settings] Load error: ${e}")
                errMsg = "Failed to load 2FA status"
            }
            let finalHasPass = hasPass
            let finalG = g
            let finalP = p
            let finalSalt1 = salt1
            let finalSalt2 = salt2
            let finalEnabled = enabled
            let finalHint = hint
            let finalEmailPattern = emailPattern
            let finalErrMsg = errMsg
            launch {
                this.hasExistingPassword = finalHasPass
                this.algoG = finalG
                this.algoP = finalP
                this.algoSalt1 = finalSalt1
                this.algoSalt2 = finalSalt2
                this.isEnabled = finalEnabled
                this.serverHint = finalHint
                this.emailUnconfirmedPattern = finalEmailPattern
                this.isLoading = false
                this.errorMessage = finalErrMsg
            }
        }
    }

    private func saveNewPassword() {
        if (this.password.size == 0) {
            this.errorMessage = "Please enter a password"
            return
        }
        if (this.password != this.confirmPassword) {
            this.errorMessage = "Passwords do not match"
            return
        }
        this.isSaving = true
        this.errorMessage = ""
        this.statusMessage = "Computing password hash..."

        let newPass = this.password
        let newHint = this.hint
        let newEmail = this.recoveryEmail
        let curPass = this.currentPassword

        spawn {
            var statusMsg = ""
            var errMsg = ""
            var saving = true
            var enabled = false
            var hasPass = false
            var clearFields = false
            try {
                let authService = getRealAuthService()
                let client = getMTProtoClient()

                Hilog.info(0, "CjTelegram", "[2FA-Settings] Computing new password hash...")
                let newHash = authService.computeNewPasswordHash(
                    newPass, this.algoG, this.algoP, this.algoSalt1, this.algoSalt2
                )

                let req = AccountUpdatePasswordSettings()

                if (this.hasExistingPassword && curPass.size > 0) {
                    req.hasCurrentPassword = true
                    req.currentPasswordSRP = authService.computeCurrentPasswordSRP(curPass)
                }

                req.setNewPassword = true
                req.algoSalt1 = this.algoSalt1
                req.algoSalt2 = this.algoSalt2
                req.algoG = this.algoG
                req.algoP = this.algoP
                req.newPasswordHash = newHash
                req.hint = newHint

                if (newEmail.size > 0) {
                    req.setEmail = true
                    req.email = newEmail
                }

                let responseData = client.sendRequest(req.toBytes())

                if (responseData.size >= 4) {
                    let checkD = TLDeserializer(responseData)
                    let checkCtor = checkD.readUInt32()
                    if (checkCtor == 0x2144ca19) {
                        let errorCode = checkD.readInt32()
                        let errorMsg = checkD.readString()
                        Hilog.info(0, "CjTelegram", "[2FA-Settings] RPC Error: ${errorCode} ${errorMsg}")
                        saving = false
                        statusMsg = ""
                        errMsg = this.formatError(errorMsg)
                    } else {
                        saving = false
                        statusMsg = "Password set successfully!"
                        enabled = true
                        hasPass = true
                        clearFields = true
                        Hilog.info(0, "CjTelegram", "[2FA-Settings] Password set successfully")
                    }
                } else {
                    saving = false
                    errMsg = "Unexpected server response"
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[2FA-Settings] Save error: ${e}")
                saving = false
                statusMsg = ""
                errMsg = "Failed to set password: ${e}"
            }
            let finalSaving = saving
            let finalStatusMsg = statusMsg
            let finalErrMsg = errMsg
            let finalEnabled = enabled
            let finalHasPass = hasPass
            let finalClearFields = clearFields
            launch {
                this.isSaving = finalSaving
                this.statusMessage = finalStatusMsg
                this.errorMessage = finalErrMsg
                this.isEnabled = finalEnabled
                this.hasExistingPassword = finalHasPass
                if (finalClearFields) {
                    this.password = ""
                    this.confirmPassword = ""
                    this.currentPassword = ""
                }
            }
        }
    }

    private func disablePassword() {
        if (this.currentPassword.size == 0) {
            this.errorMessage = "Enter your current password to disable 2FA"
            return
        }
        this.isSaving = true
        this.errorMessage = ""
        this.statusMessage = "Verifying current password..."

        let curPass = this.currentPassword

        spawn {
            var statusMsg = ""
            var errMsg = ""
            var saving = true
            var enabled = false
            var hasPass = false
            var clearCurrent = false
            try {
                let authService = getRealAuthService()
                let client = getMTProtoClient()

                let req = AccountUpdatePasswordSettings()
                req.hasCurrentPassword = true
                req.currentPasswordSRP = authService.computeCurrentPasswordSRP(curPass)

                req.setNewPassword = true
                req.algoSalt1 = this.algoSalt1
                req.algoSalt2 = this.algoSalt2
                req.algoG = this.algoG
                req.algoP = this.algoP
                req.newPasswordHash = Array<Byte>(0, repeat: 0)
                req.hint = ""

                let responseData = client.sendRequest(req.toBytes())

                if (responseData.size >= 4) {
                    let checkD = TLDeserializer(responseData)
                    let checkCtor = checkD.readUInt32()
                    if (checkCtor == 0x2144ca19) {
                        let errorCode = checkD.readInt32()
                        let errorMsg = checkD.readString()
                        Hilog.info(0, "CjTelegram", "[2FA-Settings] Disable RPC Error: ${errorCode} ${errorMsg}")
                        saving = false
                        statusMsg = ""
                        errMsg = this.formatError(errorMsg)
                    } else {
                        saving = false
                        statusMsg = "Password disabled successfully"
                        enabled = false
                        hasPass = false
                        clearCurrent = true
                        Hilog.info(0, "CjTelegram", "[2FA-Settings] Password disabled")
                    }
                } else {
                    saving = false
                    errMsg = "Unexpected server response"
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[2FA-Settings] Disable error: ${e}")
                saving = false
                statusMsg = ""
                errMsg = "Failed to disable: ${e}"
            }
            let finalSaving = saving
            let finalStatusMsg = statusMsg
            let finalErrMsg = errMsg
            let finalEnabled = enabled
            let finalHasPass = hasPass
            let finalClearCurrent = clearCurrent
            launch {
                this.isSaving = finalSaving
                this.statusMessage = finalStatusMsg
                this.errorMessage = finalErrMsg
                this.isEnabled = finalEnabled
                this.hasExistingPassword = finalHasPass
                if (finalClearCurrent) {
                    this.currentPassword = ""
                }
            }
        }
    }

    private func formatError(rpcError: String): String {
        if (rpcError == "PASSWORD_HASH_INVALID") { return "Current password is incorrect" }
        if (rpcError == "EMAIL_UNCONFIRMED") { return "Please confirm your recovery email first" }
        if (rpcError == "SRP_ID_INVALID") { return "Session expired. Please go back and try again" }
        if (rpcError == "NEW_SALT_INVALID") { return "Server rejected the password. Please try again" }
        if (rpcError == "NEW_SETTINGS_INVALID") { return "Invalid settings. Please try again" }
        if (rpcError == "CODE_INVALID") { return "Invalid verification code" }
        if (rpcError == "EMAIL_HASH_EXPIRED") { return "Verification expired. Please request a new code" }
        if (rpcError == "PASSWORD_EMPTY") { return "Password cannot be empty" }
        if (rpcError == "RESET_REQUEST_MISSING") { return "No password reset in progress" }
        if (rpcError.startsWith("FLOOD_WAIT")) { return "Too many attempts. Please try again later" }
        return rpcError
    }

    private func computePasswordStrength(p: String): Int32 {
        if (p.size == 0) { return 0 }
        var score: Int32 = 0
        if (p.size >= 6) { score = score + 1 }
        if (p.size >= 10) { score = score + 1 }
        let runes = p.toRuneArray()
        var hasUpper = false
        var hasLower = false
        var hasDigit = false
        var hasSpecial = false
        for (r in runes) {
            let c = UInt32(r)
            if (c >= 65 && c <= 90) { hasUpper = true }
            else if (c >= 97 && c <= 122) { hasLower = true }
            else if (c >= 48 && c <= 57) { hasDigit = true }
            else { hasSpecial = true }
        }
        if (hasDigit) { score = score + 1 }
        if (hasUpper && hasLower) { score = score + 1 }
        if (hasSpecial) { score = score + 1 }
        if (score > 4) { score = 4 }
        return score
    }

    private func getStrengthLabel(strength: Int32): String {
        match (strength) {
            case 0 => return "Weak"
            case 1 => return "Fair"
            case 2 => return "Good"
            case 3 => return "Strong"
            case _ => return "Very strong"
        }
    }

    private func doConfirmRecoveryEmail() {
        if (this.confirmEmailCode.size == 0) {
            this.errorMessage = "Enter the code from your email"
            return
        }
        this.isConfirmingEmail = true
        this.errorMessage = ""
        let code = this.confirmEmailCode
        spawn {
            let authService = getRealAuthService()
            let ok = authService.confirmPasswordEmail(code)
            let lastErr = authService.getLastError()
            let finalOk = ok
            launch {
                this.isConfirmingEmail = false
                if (finalOk) {
                    this.confirmEmailCode = ""
                    this.emailUnconfirmedPattern = ""
                    this.loadPasswordState()
                } else {
                    this.errorMessage = if (lastErr.size > 0) { this.formatError(lastErr) } else { "Invalid code" }
                }
            }
        }
    }

    private func doRequestPasswordReset() {
        spawn {
            let authService = getRealAuthService()
            let resp = authService.resetPassword()
            let kind = resp.kind
            let untilDate = resp.untilDate
            let retryDate = resp.retryDate
            launch {
                if (kind == "ok") {
                    this.hasExistingPassword = false
                    this.isEnabled = false
                    this.loadPasswordState()
                } else if (kind == "requestedWait") {
                    this.resetUntilDate = untilDate
                    this.loadPasswordState()
                } else if (kind == "failedWait") {
                    this.errorMessage = "Please wait before requesting reset again"
                }
            }
        }
    }

    private func doDeclinePasswordReset() {
        spawn {
            let authService = getRealAuthService()
            let ok = authService.declinePasswordReset()
            launch {
                if (ok) {
                    this.resetUntilDate = 0
                    this.loadPasswordState()
                }
            }
        }
    }

    public func build() {
        NavDestination() {
            Column {
                // Header
                Row {
                    Text("←")
                        .fontSize(20)
                        .fontColor(0x007AFF)
                        .onClick({ evt => this.pageStack.pop() })
                    Blank().layoutWeight(1)
                    Text("Two-Step Verification")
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

                if (this.isLoading) {
                    Column {
                        LoadingProgress().width(32).height(32).color(0x007AFF)
                        Text("Loading 2FA status...")
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .margin(top: 8)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .backgroundColor(0xF2F2F7)
                } else {
                    Scroll {
                        Column {
                            // Status
                            Text(if (this.isEnabled) { "2FA is currently ENABLED" } else { "2FA is currently DISABLED" })
                                .fontSize(15)
                                .fontColor(if (this.isEnabled) { 0x34C759 } else { 0x8E8E93 })
                                .margin(left: 16, top: 16, bottom: 8)
                                .width(100.percent)

                            // Hint display
                            if (this.isEnabled && this.serverHint.size > 0) {
                                Text("Current hint: ${this.serverHint}")
                                    .fontSize(13)
                                    .fontColor(0x8E8E93)
                                    .margin(left: 16, bottom: 8)
                                    .width(100.percent)
                            }

                            // Confirm recovery email (when email added but not confirmed)
                            if (this.emailUnconfirmedPattern.size > 0) {
                                Column {
                                    Text("CONFIRM RECOVERY EMAIL")
                                        .fontSize(13).fontColor(0x8E8E93)
                                        .margin(left: 16, top: 16, bottom: 8).width(100.percent)
                                    Text("Code sent to ${this.emailUnconfirmedPattern}")
                                        .fontSize(13).fontColor(0x8E8E93)
                                        .margin(left: 16, bottom: 8).width(100.percent)
                                    Column {
                                        TextInput(text: this.confirmEmailCode, placeholder: "Enter code from email")
                                            .width(100.percent).height(44)
                                            .backgroundColor(0x00000000)
                                            .onChange({ value: String => this.confirmEmailCode = value })
                                    }
                                    .padding(left: 16, right: 16)
                                    .backgroundColor(0xFFFFFF).borderRadius(12)
                                    .margin(left: 16, right: 16)
                                    Button(if (this.isConfirmingEmail) { "Confirming..." } else { "Confirm Email" })
                                        .width(100.percent).height(48)
                                        .fontSize(16).fontColor(0xFFFFFF)
                                        .backgroundColor(0x007AFF).borderRadius(12)
                                        .margin(top: 12)
                                        .enabled(!this.isConfirmingEmail && this.confirmEmailCode.size > 0)
                                        .onClick({ evt => this.doConfirmRecoveryEmail() })
                                }
                                .padding(bottom: 16)
                            }

                            // Error / Status messages
                            if (this.errorMessage.size > 0) {
                                Text(this.errorMessage)
                                    .fontSize(14)
                                    .fontColor(0xFF3B30)
                                    .margin(left: 16, right: 16, bottom: 8)
                                    .width(100.percent)
                            }
                            if (this.statusMessage.size > 0) {
                                Text(this.statusMessage)
                                    .fontSize(14)
                                    .fontColor(0x007AFF)
                                    .margin(left: 16, right: 16, bottom: 8)
                                    .width(100.percent)
                            }

                            if (this.isSaving) {
                                Column {
                                    LoadingProgress().width(32).height(32).color(0x007AFF)
                                    Text(this.statusMessage)
                                        .fontSize(14).fontColor(0x999999).margin(top: 8)
                                }
                                .width(100.percent)
                                .padding(top: 32, bottom: 32)
                                .alignItems(HorizontalAlign.Center)
                            } else if (this.isEnabled) {
                                // ===== ENABLED STATE: Show disable option + change password =====

                                // Current password (needed for both change and disable)
                                Text("CURRENT PASSWORD")
                                    .fontSize(13).fontColor(0x8E8E93)
                                    .margin(left: 16, top: 16, bottom: 8).width(100.percent)

                                Column {
                                    TextInput(text: this.currentPassword, placeholder: "Enter current password")
                                        .width(100.percent).height(44)
                                        .backgroundColor(0x00000000)
                                        .onChange({ value: String =>
                                            this.currentPassword = value
                                            this.errorMessage = ""
                                        })
                                }
                                .padding(left: 16, right: 16)
                                .backgroundColor(0xFFFFFF).borderRadius(12)
                                .margin(left: 16, right: 16)

                                // Change password section
                                Text("NEW PASSWORD (optional)")
                                    .fontSize(13).fontColor(0x8E8E93)
                                    .margin(left: 16, top: 24, bottom: 8).width(100.percent)

                                Column {
                                    TextInput(text: this.password, placeholder: "New password")
                                        .width(100.percent).height(44)
                                        .backgroundColor(0x00000000)
                                        .onChange({ value: String => this.password = value })
                                    Divider().color(0xE5E5EA).strokeWidth(1)
                                    TextInput(text: this.confirmPassword, placeholder: "Confirm new password")
                                        .width(100.percent).height(44)
                                        .backgroundColor(0x00000000)
                                        .onChange({ value: String => this.confirmPassword = value })
                                    Divider().color(0xE5E5EA).strokeWidth(1)
                                    TextInput(text: this.hint, placeholder: "Password hint")
                                        .width(100.percent).height(44)
                                        .backgroundColor(0x00000000)
                                        .onChange({ value: String => this.hint = value })
                                }
                                .padding(left: 16, right: 16)
                                .backgroundColor(0xFFFFFF).borderRadius(12)
                                .margin(left: 16, right: 16)

                                // Action buttons
                                Column {
                                    // Change password button
                                    Button("Change Password")
                                        .width(100.percent).height(48)
                                        .fontSize(16).fontColor(0xFFFFFF)
                                        .backgroundColor(0x007AFF).borderRadius(12)
                                        .enabled(this.password.size > 0 && this.currentPassword.size > 0)
                                        .onClick({ evt => this.saveNewPassword() })

                                    // Disable button
                                    Button("Turn Off Two-Step Verification")
                                        .width(100.percent).height(48)
                                        .fontSize(16).fontColor(0xFF3B30)
                                        .backgroundColor(0x00000000).borderRadius(12)
                                        .borderWidth(1).borderColor(0xFF3B30)
                                        .margin(top: 12)
                                        .enabled(this.currentPassword.size > 0)
                                        .onClick({ evt => this.disablePassword() })

                                    // Reset password option
                                    Text("Forgot password?")
                                        .fontSize(14).fontColor(0x007AFF)
                                        .margin(top: 16)
                                        .onClick({ evt => this.doRequestPasswordReset() })

                                    if (this.resetUntilDate > 0) {
                                        Column {
                                            Text("Password reset requested. You can cancel it now.")
                                                .fontSize(13).fontColor(0x8E8E93)
                                            Button("Cancel reset")
                                                .fontSize(14).fontColor(0x007AFF)
                                                .backgroundColor(0x00000000)
                                                .margin(top: 8)
                                                .onClick({ evt => this.doDeclinePasswordReset() })
                                        }
                                        .width(100.percent)
                                        .padding(16)
                                        .backgroundColor(0xFFF3E0)
                                        .borderRadius(12)
                                        .margin(top: 16)
                                    }
                                }
                                .margin(left: 16, right: 16, top: 24, bottom: 32)

                            } else {
                                // ===== DISABLED STATE: Setup wizard (first-time) =====

                                Text("Step 1: Set your password")
                                    .fontSize(13).fontColor(0x8E8E93)
                                    .margin(left: 16, top: 16, bottom: 8).width(100.percent)

                                Column {
                                    TextInput(text: this.password, placeholder: "Enter new password")
                                        .width(100.percent).height(44)
                                        .backgroundColor(0x00000000)
                                        .onChange({ value: String => this.password = value })
                                    if (this.password.size > 0) {
                                        Row {
                                            Text(this.getStrengthLabel(this.computePasswordStrength(this.password)))
                                                .fontSize(12).fontColor(0x8E8E93)
                                            Blank().layoutWeight(1)
                                        }
                                        .width(100.percent).margin(top: 4)
                                    }
                                    Divider().color(0xE5E5EA).strokeWidth(1)
                                    TextInput(text: this.confirmPassword, placeholder: "Re-enter password")
                                        .width(100.percent).height(44)
                                        .backgroundColor(0x00000000)
                                        .onChange({ value: String => this.confirmPassword = value })
                                }
                                .padding(left: 16, right: 16)
                                .backgroundColor(0xFFFFFF).borderRadius(12)
                                .margin(left: 16, right: 16)

                                Text("Step 2: Password hint (optional)")
                                    .fontSize(13).fontColor(0x8E8E93)
                                    .margin(left: 16, top: 24, bottom: 8).width(100.percent)

                                Column {
                                    TextInput(text: this.hint, placeholder: "e.g. name of your first pet")
                                        .width(100.percent).height(44)
                                        .backgroundColor(0x00000000)
                                        .onChange({ value: String => this.hint = value })
                                }
                                .padding(left: 16, right: 16)
                                .backgroundColor(0xFFFFFF).borderRadius(12)
                                .margin(left: 16, right: 16)

                                Text("Step 3: Recovery email (optional)")
                                    .fontSize(13).fontColor(0x8E8E93)
                                    .margin(left: 16, top: 24, bottom: 8).width(100.percent)

                                Column {
                                    TextInput(text: this.recoveryEmail, placeholder: "Enter recovery email")
                                        .width(100.percent).height(44)
                                        .backgroundColor(0x00000000)
                                        .onChange({ value: String => this.recoveryEmail = value })
                                }
                                .padding(left: 16, right: 16)
                                .backgroundColor(0xFFFFFF).borderRadius(12)
                                .margin(left: 16, right: 16)

                                // Enable button
                                Column {
                                    Button("Set Password")
                                        .width(100.percent).height(48)
                                        .fontSize(16).fontColor(0xFFFFFF)
                                        .backgroundColor(0x34C759).borderRadius(12)
                                        .enabled(this.password.size > 0)
                                        .onClick({ evt => this.saveNewPassword() })
                                }
                                .margin(left: 16, right: 16, top: 24, bottom: 32)

                                Text("You can set an additional password that will be required when you log in on a new device.")
                                    .fontSize(13).fontColor(0x8E8E93)
                                    .margin(left: 16, right: 16, bottom: 32)
                                    .width(100.percent)
                            }
                        }
                    }
                    .layoutWeight(1)
                    .backgroundColor(0xF2F2F7)
                }
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xF2F2F7)
        }
        .hideTitleBar(true)
    }
}
