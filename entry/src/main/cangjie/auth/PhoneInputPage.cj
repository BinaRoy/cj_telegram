package ohos_app_cangjie_entry.auth

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.viewmodels.*
import ohos_app_cangjie_entry.components.PhoneInputComponent
import ohos_app_cangjie_entry.utils.*

/**
 * 手机号输入页面 — MTProto 真实认证
 * 
 * Phase 7: 连接 MTProto 真实认证
 * Phase P5-16: 国家代码选择器
 * 
 * 流程：
 * 1. 用户点击国家代码 → 导航到 CountrySelectionPage
 * 2. 搜索/选择国家 → 回填国家代码
 * 3. 输入手机号
 * 4. 点击 Next → 通过 AuthViewModel.sendPhoneNumber() 发送
 * 5. MTProto 异步发送验证码
 * 6. 收到 onCodeSent 回调 → 导航到 CodeInputPage
 */
@Component
public class PhoneInputPage {
    // 国家代码（与 EntryView @Provide 同步）
    @Consume var countryCode: String
    
    // 国家名称
    @Consume var countryName: String
    
    // 手机号
    @State var phoneNumber: String = ""
    
    // 加载状态
    @State var isLoading: Bool = false
    
    // 导航栈
    @Prop var pageStack: NavPathStack
    
    // 从 EntryView 消费认证状态
    @Consume var tdAuthState: String
    
    // 从 EntryView 消费错误信息
    @Consume var authError: String
    
    // 从 EntryView 更新手机号（供 CodeInputPage 显示）
    @Consume var authPhoneNumber: String
    
    func build() {
        NavDestination() {
            Column {
                Column {
                    // 标题
                    Text("Your Phone")
                        .fontSize(24)
                        .fontWeight(FontWeight.Bold)
                        .margin(top: 60, bottom: 8)
                    
                    Text("Please confirm your country code and enter your phone number.")
                        .fontSize(14)
                        .fontColor(0x999999)
                        .margin(bottom: 30)
                        .padding(left: 24, right: 24)
                        .textAlign(TextAlign.Center)
                    
                    // 可复用电话输入组件（国家选择 + 手机号，自动格式化）
                    Row {
                        PhoneInputComponent(
                            countryCode: this.countryCode,
                            countryName: this.countryName,
                            phoneNumber: this.phoneNumber,
                            onCountryTap: { =>
                                this.pageStack.pushPathByName("CountrySelectionPage", "")
                            },
                            onPhoneNumberChanged: { value: String =>
                                this.phoneNumber = value
                            }
                        )
                    }
                    .width(100.percent)
                    .margin(bottom: 8)
                    
                    // 错误信息显示
                    if (this.authError.size > 0) {
                        Text(this.authError)
                            .fontSize(13)
                            .fontColor(0xFF3B30)
                            .margin(top: 12, left: 24, right: 24)
                            .width(100.percent)
                    }
                    
                    // 连接状态提示
                    if (this.tdAuthState == "initializing") {
                        Text("正在连接 Telegram 服务器...")
                            .fontSize(13)
                            .fontColor(0x999999)
                            .margin(top: 12)
                    }
                    
                    // Next 按钮 / 加载中
                    if (this.isLoading) {
                        Column {
                            LoadingProgress()
                                .width(32)
                                .height(32)
                                .color(0x317AFF)
                            Text("正在发送验证码...")
                                .fontSize(14)
                                .fontColor(0x999999)
                                .margin(top: 8)
                        }
                        .margin(top: 40)
                    } else {
                        Button("Next")
                            .width(100.percent)
                            .height(48)
                            .margin(top: 40, left: 24, right: 24)
                            .borderRadius(24)
                            .backgroundColor(if (this.canSubmit()) { 0x317AFF } else { 0xCCCCCC })
                            .fontColor(0xFFFFFF)
                            .fontSize(16)
                            .enabled(this.canSubmit())
                            .onClick({ evt =>
                                this.submitPhoneNumber()
                            })
                    }
                }
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0xFFFFFF)
                .alignItems(HorizontalAlign.Center)
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)
        }
        .hideTitleBar(false)
        .title("Phone Number")
    }

    private func canSubmit(): Bool {
        return this.phoneNumber.size > 0 && 
               isValidCountryCode(this.countryCode) &&
               this.tdAuthState == AUTH_STATE_WAIT_PHONE &&
               !this.isLoading
    }
    
    private func submitPhoneNumber() {
        let fullPhone = normalizePhoneNumber(this.countryCode + " " + this.phoneNumber)
        
        // 更新共享手机号（供 CodeInputPage 显示）
        this.authPhoneNumber = this.countryCode + " " + this.phoneNumber
        
        // 显示加载状态
        this.isLoading = true
        this.authError = ""
        
        spawn {
            try {
                let authService = getRealAuthService()
                authService.sendCode(fullPhone)
                
                let state = authService.getState()
                let lastErr = authService.getLastError()
                launch {
                    match (state) {
                        case RealAuthState.WaitingCode =>
                            this.isLoading = false
                            this.tdAuthState = AUTH_STATE_WAIT_CODE
                            this.pageStack.pushPathByName("CodeInputPage", "")
                            Hilog.info(0, "CjTelegram", "[PhoneInputPage] Navigated to CodeInputPage")
                        case _ =>
                            this.isLoading = false
                            if (lastErr.size > 0) {
                                this.authError = this.mapPhoneError(lastErr)
                            } else {
                                this.authError = "发送验证码失败，请重试"
                            }
                            Hilog.info(0, "CjTelegram", "[PhoneInputPage] sendCode failed, error: ${lastErr}")
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[PhoneInputPage] sendCode exception: ${e}")
                launch {
                    this.isLoading = false
                    this.authError = "发送验证码失败: ${e}"
                }
            }
        }
    }
    
    private func mapPhoneError(err: String): String {
        if (err.startsWith("FLOOD_WAIT_")) {
            return "Too many attempts. Please try again later."
        }
        if (err == "PHONE_NUMBER_INVALID") {
            return "Invalid phone number. Please check and try again."
        }
        if (err.startsWith("PHONE_MIGRATE_") || err.startsWith("NETWORK_MIGRATE_")) {
            return "Connecting to server..."
        }
        return err
    }
}
