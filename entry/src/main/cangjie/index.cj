package ohos_app_cangjie_entry

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.auth.SplashPage
import ohos_app_cangjie_entry.auth.PhoneInputPage
import ohos_app_cangjie_entry.auth.CodeInputPage
import ohos_app_cangjie_entry.auth.SignUpPage
import ohos_app_cangjie_entry.auth.PasswordInputPage
import ohos_app_cangjie_entry.auth.PasswordRecoveryPage
import ohos_app_cangjie_entry.pages.CountrySelectionPage
import ohos_app_cangjie_entry.pages.{QrLoginPage, QrScannerPage}
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.viewmodels.*
import ohos_app_cangjie_entry.pages.{isAppLocked, verifyAndUnlock, setAppLocked}
import ohos_app_cangjie_entry.core.storage.getAuthStorage
import ohos_app_cangjie_entry.utils.getLocalAuthManager
/**
 * CJ Telegram 应用入口
 * 
 * Phase 7 MTProto: 使用 RealAuthService 进行真实认证
 *
 * 注意：
 * - build() 内只能有 UI 描述语句，不能调用普通函数。
 * - @Provide 变量只能在本 @Component 类内部修改（如 aboutToAppear、spawn 中通过 this 访问）。
 * - 外部类不能直接访问 @Provide 属性，因此不使用外部回调类。
 */
@Entry
@Component
class EntryView {
    // 登录状态
    @Provide var isLoggedIn: Bool = false
    
    // 导航栈
    @Provide var pageStack: NavPathStack = NavPathStack()
    
    // 认证状态（供子组件通过 @Consume 读取）
    @Provide var tdAuthState: String = "initializing"
    
    // 认证错误信息（供子组件显示）
    @Provide var authError: String = ""
    
    // 当前认证手机号（供 CodeInputPage 显示）
    @Provide var authPhoneNumber: String = ""
    
    // 国家选择（供 PhoneInputPage / CountrySelectionPage 共享）
    @Provide var countryCode: String = "+86"
    @Provide var countryName: String = "China"
    
    // Phase P4-7: 密码锁状态
    @State var isLocked: Bool = false
    @State var lockPasscode: String = ""
    @State var lockError: String = ""
    @State var showBiometricButton: Bool = false
    
    /**
     * 路由表 Builder - 定义页面路由
     */
    @Builder
    func pageMap(name: String, param: Any) {
        if (name == "MainTabPage") {
            MainTabPage()
        } else if (name == "SplashPage") {
            SplashPage(pageStack: this.pageStack)
        } else if (name == "PhoneInputPage") {
            PhoneInputPage(pageStack: this.pageStack)
        } else if (name == "CodeInputPage") {
            CodeInputPage(pageStack: this.pageStack)
        } else if (name == "SignUpPage") {
            SignUpPage(pageStack: this.pageStack)
        } else if (name == "PasswordInputPage") {
            PasswordInputPage(pageStack: this.pageStack)
        } else if (name == "PasswordRecoveryPage") {
            PasswordRecoveryPage(pageStack: this.pageStack)
        } else if (name == "CountrySelectionPage") {
            CountrySelectionPage(pageStack: this.pageStack)
        } else if (name == "QrLoginPage") {
            QrLoginPage(pageStack: this.pageStack)
        } else if (name == "QrScannerPage") {
            QrScannerPage(pageStack: this.pageStack)
        } else if (name == "BotTestPage") {
            BotTestPage(pageStack: this.pageStack)
        } else if (name == "ChatRoomPage") {
            ChatRoomPage()
        }
    }
    
    protected override func aboutToAppear(): Unit {
        // Phase P4-7: 检查密码锁
        let storage = getAuthStorage()
        if (storage.hasPasscode()) {
            this.isLocked = true
            setAppLocked(true)
            this.showBiometricButton = getLocalAuthManager().isBiometricAvailable() && storage.getBiometricEnabled()
            Hilog.info(0, "CjTelegram", "[EntryView] Passcode lock detected, showBiometric=${this.showBiometricButton}")
        }
        
        // 启动 MTProto 客户端初始化（后台线程）
        // 直接在 spawn 中通过 this 更新 @Provide 变量
        spawn {
            Hilog.info(0, "CjTelegram", "[EntryView] Starting MTProto initialization...")
            let service = getRealAuthService()
            service.initializeClient()

            let restored = service.tryRestoreLogin()
            Hilog.info(0, "CjTelegram", "[EntryView] MTProto initialization completed, restored=${restored}")

            launch {
                if (restored) {
                    this.isLoggedIn = true
                    this.tdAuthState = AUTH_STATE_READY
                } else {
                    this.tdAuthState = AUTH_STATE_WAIT_PHONE
                }
            }
        }
    }
    
    private func submitLockPasscode() {
        if (this.lockPasscode.size == 0) { return }
        let storage = getAuthStorage()
        if (storage.isLockedOut()) {
            this.lockError = "Too many failed attempts. Try again in ${storage.getLockoutRemainingSeconds()} seconds."
            return
        }
        let success = verifyAndUnlock(this.lockPasscode)
        if (success) {
            this.isLocked = false
            this.lockPasscode = ""
            this.lockError = ""
        } else {
            storage.recordFailedAttempt()
            this.lockError = "Incorrect passcode"
            this.lockPasscode = ""
        }
    }

    private func appendLockDigit(d: String) {
        this.lockError = ""
        this.lockPasscode = this.lockPasscode + d
    }

    private func backspaceLockDigit() {
        this.lockError = ""
        if (this.lockPasscode.size > 0) {
            this.lockPasscode = this.lockPasscode[0..this.lockPasscode.size - 1]
        }
    }

    private func getLockDotsDisplay(): String {
        var result = ""
        var i: Int64 = 0
        while (i < this.lockPasscode.size) {
            result = result + "*"
            i = i + 1
        }
        return result
    }

    private func doBiometricUnlock() {
        getLocalAuthManager().authenticateWithBiometric("Unlock CJ Telegram", { success: Bool, msg: String =>
            launch {
                if (success) {
                    this.isLocked = false
                    this.lockPasscode = ""
                    this.lockError = ""
                    setAppLocked(false)
                } else {
                    this.lockError = if (msg.size > 0) { msg } else { "Biometric failed" }
                }
            }
        })
    }

    func build() {
        if (this.isLocked) {
            // Phase P4-7: 密码锁屏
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
                        Text(if (this.getLockDotsDisplay().size > 0) { this.getLockDotsDisplay() } else { "Enter passcode" })
                            .fontSize(20)
                            .fontColor(if (this.lockPasscode.size > 0) { 0x000000 } else { 0x8E8E93 })
                            .width(200)
                            .height(40)
                            .textAlign(TextAlign.Center)
                        Row {
                            Button("1").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                .onClick({ evt => this.appendLockDigit("1") })
                            Button("2").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                .onClick({ evt => this.appendLockDigit("2") })
                            Button("3").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                .onClick({ evt => this.appendLockDigit("3") })
                        }
                        .width(220).margin(top: 8)
                        Row {
                            Button("4").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                .onClick({ evt => this.appendLockDigit("4") })
                            Button("5").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                .onClick({ evt => this.appendLockDigit("5") })
                            Button("6").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                .onClick({ evt => this.appendLockDigit("6") })
                        }
                        .width(220).margin(top: 8)
                        Row {
                            Button("7").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                .onClick({ evt => this.appendLockDigit("7") })
                            Button("8").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                .onClick({ evt => this.appendLockDigit("8") })
                            Button("9").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                .onClick({ evt => this.appendLockDigit("9") })
                        }
                        .width(220).margin(top: 8)
                        Row {
                            Blank().width(64).height(64)
                            Button("0").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                .onClick({ evt => this.appendLockDigit("0") })
                            Button("←").fontSize(22).width(64).height(64).backgroundColor(0xE5E5EA).fontColor(0x000000)
                                .onClick({ evt => this.backspaceLockDigit() })
                        }
                        .width(220).margin(top: 8)
                    }
                    .margin(bottom: 16)

                    Button("Unlock")
                        .width(200)
                        .height(44)
                        .margin(top: 8)
                        .borderRadius(22)
                        .backgroundColor(if (this.lockPasscode.size >= 4) { 0x007AFF } else { 0xCCCCCC })
                        .fontColor(0xFFFFFF)
                        .fontSize(16)
                        .enabled(this.lockPasscode.size >= 4)
                        .onClick({ evt => this.submitLockPasscode() })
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
        } else if (this.isLoggedIn) {
            // 已登录：直接显示主页面
            MainTabPage()
        } else {
            // 未登录：显示认证流程
            Navigation(this.pageStack) {
                SplashPage(pageStack: this.pageStack)
            }
            .navDestination(
                bind<String, Any>(this.pageMap, this)
            )
            .hideTitleBar(true)
        }
    }
}
