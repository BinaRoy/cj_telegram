package ohos_app_cangjie_entry.auth

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.viewmodels.*
import std.time.*
/**
 * 验证码输入页面 — MTProto 真实认证
 * 
 * Phase 7: 连接 MTProto 真实认证
 * 
 * 流程：
 * 1. 显示发送验证码的手机号
 * 2. 用户输入验证码
 * 3. 调用 AuthViewModel.verifyCode()
 * 4. MTProto 异步验证
 * 5. 成功 → isLoggedIn = true → 切换到 MainTabPage
 *    新用户 → 导航到 SignUpPage
 */
@Component
public class CodeInputPage {
    // 手机号（从 @Consume 获取）
    @State var phoneNumber: String = ""
    
    // 验证码
    @State var code: String = ""
    
    // 加载状态
    @State var isLoading: Bool = false
    
    // 重发倒计时（秒）
    @State var resendTimerSeconds: Int32 = 0
    
    // 导航栈
    @Prop var pageStack: NavPathStack
    
    // 从 EntryView 消费登录状态
    @Consume var isLoggedIn: Bool
    
    // 从 EntryView 消费认证状态
    @Consume var tdAuthState: String
    
    // 从 EntryView 消费错误信息
    @Consume var authError: String
    
    // 从 EntryView 消费手机号
    @Consume var authPhoneNumber: String
    
    func build() {
        NavDestination() {
            Column {
                // 标题
                Text("Enter Code")
                    .fontSize(24)
                    .fontWeight(FontWeight.Bold)
                    .margin(top: 60, bottom: 8)
                
                Text("We've sent the code via Telegram to")
                    .fontSize(14)
                    .fontColor(0x999999)
                    .margin(bottom: 4)
                
                // 显示手机号
                Text(if (this.authPhoneNumber.size > 0) { this.authPhoneNumber } else { this.phoneNumber })
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(0x317AFF)
                    .margin(bottom: 40)
                
                // 错误信息显示
                if (this.authError.size > 0) {
                    Text(this.authError)
                        .fontSize(13)
                        .fontColor(0xFF3B30)
                        .margin(bottom: 16)
                        .padding(left: 24, right: 24)
                        .width(100.percent)
                }
                
                // 验证码输入框 / 加载中
                if (this.isLoading) {
                    Column {
                        LoadingProgress()
                            .width(32)
                            .height(32)
                            .color(0x317AFF)
                        Text("正在验证...")
                            .fontSize(14)
                            .fontColor(0x999999)
                            .margin(top: 8)
                    }
                } else {
                    Column {
                        this.buildCodeInputBoxes()
                    }
                }
                
                // 底部提示
                Text("Enter the code you received")
                    .fontSize(13)
                    .fontColor(0x999999)
                    .margin(top: 16)
                
                // 重发按钮（带倒计时）
                Column {
                    if (this.resendTimerSeconds > 0) {
                        Text("Resend code in ${this.resendTimerSeconds}s")
                            .fontSize(14)
                            .fontColor(0x999999)
                            .margin(top: 30)
                    } else {
                        Button("Didn't receive the code?")
                            .fontSize(14)
                            .fontColor(0x317AFF)
                            .backgroundColor(0x00000000)
                            .margin(top: 30)
                            .onClick({ evt =>
                                this.resendCode()
                            })
                    }
                }
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)
            .alignItems(HorizontalAlign.Center)
        }
        .hideTitleBar(false)
        .title("Verification Code")
    }
    
    public func aboutToAppear(): Unit {
        let timeout = getRealAuthService().getCodeTimeoutSeconds()
        if (timeout > 0) {
            this.resendTimerSeconds = timeout
            let _ = spawn {
                var remaining = Int32(timeout)
                while (remaining > 0) {
                    sleep(Duration.second)
                    remaining = remaining - 1
                    let val = remaining
                    launch {
                        this.resendTimerSeconds = val
                    }
                }
            }
        }
    }
    
    /**
     * 提交验证码
     */
    private func submitCode(code: String) {
        this.isLoading = true
        this.authError = ""
        
        spawn {
            try {
                let authService = getRealAuthService()
                authService.verifyCode(code)
                
                let state = authService.getState()
                let lastErr = authService.getLastError()
                launch {
                    match (state) {
                        case RealAuthState.Authorized =>
                            this.isLoading = false
                            this.isLoggedIn = true
                            this.tdAuthState = AUTH_STATE_READY
                            Hilog.info(0, "CjTelegram", "[CodeInputPage] Verification successful, user is logged in")
                        case RealAuthState.WaitingSignUp =>
                            this.isLoading = false
                            this.tdAuthState = AUTH_STATE_WAIT_REGISTRATION
                            this.pageStack.pushPathByName("SignUpPage", "")
                            Hilog.info(0, "CjTelegram", "[CodeInputPage] Sign up required, navigating to SignUpPage")
                        case RealAuthState.WaitingPassword =>
                            this.isLoading = false
                            this.tdAuthState = AUTH_STATE_WAIT_PASSWORD
                            this.pageStack.pushPathByName("PasswordInputPage", "")
                            Hilog.info(0, "CjTelegram", "[CodeInputPage] 2FA required, navigating to PasswordInputPage")
                        case _ =>
                            this.isLoading = false
                            if (lastErr.size > 0) {
                                this.authError = this.mapCodeError(lastErr)
                            } else {
                                this.authError = "验证码验证失败，请重试"
                            }
                            Hilog.info(0, "CjTelegram", "[CodeInputPage] Verification failed")
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[CodeInputPage] verifyCode exception")
                launch {
                    this.isLoading = false
                    this.authError = "验证失败: ${e}"
                }
            }
        }
    }
    
    /**
     * 重新发送验证码
     */
    private func resendCode() {
        if (this.resendTimerSeconds > 0) { return }
        this.isLoading = true
        this.authError = ""
        spawn {
            try {
                let authService = getRealAuthService()
                let authVM = getAuthViewModel()
                let phone = authVM.getFullPhoneNumber()
                if (phone.size > 0) {
                    authService.sendCode(phone)
                    let timeout = authService.getCodeTimeoutSeconds()
                    let initSeconds = if (timeout > 0) { timeout } else { Int32(60) }
                    launch {
                        this.isLoading = false
                        this.resendTimerSeconds = initSeconds
                    }
                    let _ = spawn {
                        var remaining = initSeconds
                        while (remaining > 0) {
                            sleep(Duration.second)
                            remaining = remaining - 1
                            let val = remaining
                            launch {
                                this.resendTimerSeconds = val
                            }
                        }
                    }
                    Hilog.info(0, "CjTelegram", "[CodeInputPage] Code resent")
                } else {
                    launch {
                        this.isLoading = false
                        this.authError = "手机号不可用，请返回重新输入"
                    }
                }
            } catch (e: Exception) {
                launch {
                    this.isLoading = false
                    this.authError = "重发验证码失败: ${e}"
                }
            }
        }
    }
    
    private func getCodeDigitAt(idx: Int64): String {
        let runes = this.code.toRuneArray()
        if (idx >= 0 && idx < Int64(runes.size)) {
            return runes[idx].toString()
        }
        return ""
    }

    private func isCodeBoxActive(idx: Int64): Bool {
        return idx == Int64(this.code.size)
    }

    @Builder
    func buildCodeInputBoxes() {
        Stack() {
            Row() {
                ForEach(Array<Int64>(5, { i: Int64 => i }), { idx: Int64, _i: Int64 =>
                    Column() {
                        Text(this.getCodeDigitAt(idx))
                            .fontSize(24)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(0x000000)
                    }
                    .width(48)
                    .height(56)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .border(width: 2, color: if (this.isCodeBoxActive(idx)) { 0x317AFF } else { 0xE0E0E0 })
                    .borderRadius(8)
                    .margin(right: if (idx < 4) { 8 } else { 0 })
                })
            }
            .width(100.percent)
            .height(56)
            .justifyContent(FlexAlign.Center)

            TextInput(text: this.code, placeholder: "")
                .width(100.percent)
                .height(56)
                .fontSize(24)
                .inputFilter("[0-9]", error: { _: String => })
                .opacity(0.001)
                .onChange({ value: String =>
                    this.handleCodeInputChange(value)
                })
        }
        .width(100.percent)
        .height(56)
        .alignContent(Alignment.Center)
    }

    private func filterDigitsOnly(value: String): String {
        let runes = value.toRuneArray()
        var out = ""
        for (r in runes) {
            let c = UInt32(r)
            if (c >= 48 && c <= 57) {
                out = out + r.toString()
            }
        }
        return out
    }

    private func handleCodeInputChange(value: String): Unit {
        let filtered = this.filterDigitsOnly(value)
        let truncated = if (Int64(filtered.size) > 5) {
            let runes = filtered.toRuneArray()
            runes[0].toString() + runes[1].toString() + runes[2].toString() + runes[3].toString() + runes[4].toString()
        } else {
            filtered
        }
        this.code = truncated
        if (this.authError.size > 0) {
            this.authError = ""
        }
        if (truncated.size == 5) {
            this.submitCode(truncated)
        }
    }

    private func mapCodeError(err: String): String {
        if (err.startsWith("FLOOD_WAIT_")) {
            return "Too many attempts. Please try again later."
        }
        if (err == "PHONE_CODE_INVALID" || err == "CODE_INVALID") {
            return "Invalid code. Please check and try again."
        }
        if (err == "PHONE_CODE_EXPIRED") {
            return "Code expired. Please request a new one."
        }
        return err
    }
}
