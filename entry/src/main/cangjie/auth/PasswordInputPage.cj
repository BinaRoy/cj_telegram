package ohos_app_cangjie_entry.auth

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.viewmodels.*

/**
 * 2FA 密码输入页面
 * 
 * Phase P4-1: auth.checkPassword + SRP 6a
 * 
 * 流程：
 * 1. CodeInputPage 验证码正确但返回 SESSION_PASSWORD_NEEDED
 * 2. 用户在此页面输入 2FA 密码
 * 3. 调用 RealAuthService.checkPassword()
 * 4. SRP 6a 计算 + auth.checkPassword API
 * 5. 成功 → isLoggedIn = true → 切换到 MainTabPage
 */
@Component
public class PasswordInputPage {
    @State var password: String = ""
    @State var isLoading: Bool = false
    @State var errorMessage: String = ""
    @State var passwordHint: String = ""

    @Prop var pageStack: NavPathStack

    @Consume var isLoggedIn: Bool
    @Consume var tdAuthState: String

    func build() {
        NavDestination() {
            Column {
                // Lock icon
                Column {
                    Text("🔒")
                        .fontSize(60)
                }
                .width(100)
                .height(100)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .margin(top: 60, bottom: 24)

                Text("Two-Step Verification")
                    .fontSize(24)
                    .fontWeight(FontWeight.Bold)
                    .margin(bottom: 8)

                Text("Your account is protected with an additional password.")
                    .fontSize(14)
                    .fontColor(0x999999)
                    .textAlign(TextAlign.Center)
                    .padding(left: 40, right: 40)
                    .margin(bottom: 8)

                // Password hint
                if (this.passwordHint.size > 0) {
                    Text("Hint: ${this.passwordHint}")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(bottom: 24)
                } else {
                    Blank().height(16)
                }

                // Error message
                if (this.errorMessage.size > 0) {
                    Text(this.errorMessage)
                        .fontSize(13)
                        .fontColor(0xFF3B30)
                        .margin(bottom: 16)
                        .padding(left: 24, right: 24)
                        .width(100.percent)
                        .textAlign(TextAlign.Center)
                }

                // Password input or loading
                if (this.isLoading) {
                    Column {
                        LoadingProgress()
                            .width(32)
                            .height(32)
                            .color(0x317AFF)
                        Text("Verifying password...")
                            .fontSize(14)
                            .fontColor(0x999999)
                            .margin(top: 8)
                        Text("This may take a moment")
                            .fontSize(12)
                            .fontColor(0xBBBBBB)
                            .margin(top: 4)
                    }
                    .margin(top: 16)
                } else {
                    Column {
                        TextInput(placeholder: "Password")
                            .fontSize(16)
                            .width(280)
                            .height(44)
                            .textAlign(TextAlign.Center)
                            .onChange({ value: String =>
                                this.password = value
                                if (this.errorMessage.size > 0) {
                                    this.errorMessage = ""
                                }
                            })

                        Button("Next")
                            .width(280)
                            .height(44)
                            .margin(top: 20)
                            .borderRadius(22)
                            .backgroundColor(if (this.password.size > 0) { 0x317AFF } else { 0xCCCCCC })
                            .fontColor(0xFFFFFF)
                            .fontSize(16)
                            .enabled(this.password.size > 0)
                            .onClick({ evt =>
                                this.submitPassword()
                            })
                    }
                }

                // Forgot password — 触发密码恢复流程
                Column {
                    Button("Forgot password?")
                        .fontSize(14)
                        .fontColor(0x317AFF)
                        .backgroundColor(0x00000000)
                        .margin(top: 30)
                        .onClick({ evt =>
                            this.startPasswordRecovery()
                        })
                }
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)
            .alignItems(HorizontalAlign.Center)
        }
        .hideTitleBar(false)
        .title("Two-Step Verification")
    }

    private func startPasswordRecovery() {
        this.isLoading = true
        this.errorMessage = ""
        spawn {
            let authService = getRealAuthService()
            authService.setCallback(AuthViewModelCallback(viewModel: getAuthViewModel()))
            let ok = authService.requestPasswordRecovery()
            let errMsg = authService.getLastError()
            let emailPat = authService.getRecoveryEmailPattern()
            launch {
                this.isLoading = false
                if (ok && emailPat.size > 0) {
                    this.pageStack.pushPathByName("PasswordRecoveryPage", "")
                } else if (errMsg == "PASSWORD_RECOVERY_NA") {
                    this.errorMessage = "No recovery email configured. Use another Telegram client to set one up."
                } else if (errMsg.size > 0) {
                    this.errorMessage = errMsg
                } else {
                    this.errorMessage = "Could not send recovery code"
                }
            }
        }
    }

    private func submitPassword() {
        if (this.password.size == 0) {
            return
        }
        this.isLoading = true
        this.errorMessage = ""

        let passwordCopy = this.password
        spawn {
            try {
                let authService = getRealAuthService()
                authService.checkPassword(passwordCopy)

                let state = authService.getState()
                let lastErr = authService.getLastError()
                launch {
                    match (state) {
                        case RealAuthState.Authorized =>
                            this.isLoading = false
                            this.isLoggedIn = true
                            this.tdAuthState = AUTH_STATE_READY
                            Hilog.info(0, "CjTelegram", "[PasswordInputPage] 2FA verification successful")
                        case _ =>
                            this.isLoading = false
                            if (lastErr.size > 0) {
                                if (lastErr == "PASSWORD_HASH_INVALID") {
                                    this.errorMessage = "Invalid password. Please try again."
                                } else if (lastErr == "SRP_ID_INVALID") {
                                    this.errorMessage = "Session expired. Please try again."
                                } else {
                                    this.errorMessage = lastErr
                                }
                            } else {
                                this.errorMessage = "Password verification failed"
                            }
                            Hilog.info(0, "CjTelegram", "[PasswordInputPage] 2FA failed: ${lastErr}")
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[PasswordInputPage] checkPassword exception: ${e}")
                launch {
                    this.isLoading = false
                    this.errorMessage = "Verification failed: ${e}"
                }
            }
        }
    }
}
