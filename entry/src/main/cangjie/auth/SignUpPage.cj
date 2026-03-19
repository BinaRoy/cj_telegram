package ohos_app_cangjie_entry.auth

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.viewmodels.*

/**
 * 注册页面 — MTProto 真实注册
 * 
 * Phase 7: 连接 MTProto 真实注册
 * 
 * 当 MTProto 返回需要注册时显示此页面。
 * 这意味着该手机号在 Telegram 上是新号码，需要注册。
 * 
 * 流程：
 * 1. 用户输入名字
 * 2. 点击 "Start Messaging" → 调用 AuthViewModel.signUp()
 * 3. MTProto 异步注册
 * 4. 成功 → isLoggedIn = true → 切换到 MainTabPage
 */
@Component
public class SignUpPage {
    // 名字（必填）
    @State var firstName: String = ""
    
    // 姓氏（选填）
    @State var lastName: String = ""
    
    // 头像文字
    @State var avatarText: String = "U"
    
    // 加载状态
    @State var isLoading: Bool = false
    
    // 导航栈
    @Prop var pageStack: NavPathStack
    
    // 从 EntryView 消费认证状态
    @Consume var tdAuthState: String
    
    // 从 EntryView 消费错误信息
    @Consume var authError: String
    
    func build() {
        NavDestination() {
            Column {
                // 头像区域
                Column {
                    Text(this.avatarText)
                        .fontSize(40)
                        .fontColor(0xFFFFFF)
                }
                .width(100)
                .height(100)
                .borderRadius(50)
                .backgroundColor(0x317AFF)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .margin(top: 60, bottom: 16)
                
                // 错误信息
                if (this.authError.size > 0) {
                    Text(this.authError)
                        .fontSize(13)
                        .fontColor(0xFF3B30)
                        .margin(bottom: 16)
                        .padding(left: 24, right: 24)
                        .width(100.percent)
                }
                
                // 名字输入框
                TextInput(placeholder: "First Name (required)")
                    .fontSize(18)
                    .width(100.percent)
                    .padding(left: 24, right: 24)
                    .margin(bottom: 8)
                    .onChange({ value: String =>
                        this.firstName = value
                        if (value.size > 0) {
                            this.avatarText = value.toRuneArray()[0].toString()
                        } else {
                            this.avatarText = "U"
                        }
                    })
                
                // 姓氏输入框
                TextInput(placeholder: "Last Name (optional)")
                    .fontSize(18)
                    .width(100.percent)
                    .padding(left: 24, right: 24)
                    .margin(top: 12)
                    .onChange({ value: String =>
                        this.lastName = value
                    })
                
                // Terms of Service
                Text("By signing up you agree to the Telegram Terms of Service and Privacy Policy.")
                    .fontSize(12)
                    .fontColor(0x8E8E93)
                    .textAlign(TextAlign.Center)
                    .padding(left: 32, right: 32)
                    .margin(top: 24)
                
                // Start Messaging 按钮
                if (this.isLoading) {
                    Column {
                        LoadingProgress()
                            .width(32)
                            .height(32)
                            .color(0x317AFF)
                        Text("正在注册...")
                            .fontSize(14)
                            .fontColor(0x999999)
                            .margin(top: 8)
                    }
                    .margin(top: 40)
                } else {
                    Button("Start Messaging")
                        .width(100.percent)
                        .height(48)
                        .margin(top: 40, left: 24, right: 24)
                        .borderRadius(24)
                        .backgroundColor(if (this.firstName.size > 0) { 0x317AFF } else { 0xCCCCCC })
                        .fontColor(0xFFFFFF)
                        .fontSize(16)
                        .enabled(this.firstName.size > 0)
                        .onClick({ evt =>
                            this.submitRegistration()
                        })
                }
                
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)
            .alignItems(HorizontalAlign.Center)
        }
        .hideTitleBar(false)
        .title("Your Info")
    }
    
    /**
     * 提交注册
     */
    private func submitRegistration() {
        this.isLoading = true
        
        let authVM = getAuthViewModel()
        authVM.signUp(this.firstName, this.lastName)
    }
}
