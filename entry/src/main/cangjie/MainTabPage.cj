package ohos_app_cangjie_entry

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.pages.ChatListPage
import ohos_app_cangjie_entry.pages.ContactListPage
import ohos_app_cangjie_entry.pages.CreateGroupPage
import ohos_app_cangjie_entry.pages.AddContactPage

import ohos_app_cangjie_entry.pages.CreateChannelPage
import ohos_app_cangjie_entry.pages.GroupDetailsPage
import ohos_app_cangjie_entry.pages.GroupMembersPage
import ohos_app_cangjie_entry.pages.InviteLinkPage
import ohos_app_cangjie_entry.pages.InviteLinksPage
import ohos_app_cangjie_entry.pages.InviteLinkEditPageArguments
import ohos_app_cangjie_entry.pages.AdminManagePage
import ohos_app_cangjie_entry.pages.SharedMediaPage
import ohos_app_cangjie_entry.pages.SettingsPage
import ohos_app_cangjie_entry.pages.ChatFoldersPage

import ohos_app_cangjie_entry.pages.UserProfilePage
import ohos_app_cangjie_entry.pages.EditProfilePage
import ohos_app_cangjie_entry.pages.NotificationSettingsPage
import ohos_app_cangjie_entry.pages.NotificationSoundSelectionPage
import ohos_app_cangjie_entry.pages.PrivacySettingsPage
import ohos_app_cangjie_entry.pages.AppearanceSettingsPage
import ohos_app_cangjie_entry.pages.DataStorageSettingsPage
import ohos_app_cangjie_entry.pages.SavedMessagesPage
import ohos_app_cangjie_entry.pages.DevicesPage
import ohos_app_cangjie_entry.pages.LanguageSettingsPage
import ohos_app_cangjie_entry.pages.UsernameSettingsPage
import ohos_app_cangjie_entry.pages.BlacklistPage
import ohos_app_cangjie_entry.pages.TwoFactorAuthPage
import ohos_app_cangjie_entry.pages.AppLockPage
import ohos_app_cangjie_entry.pages.SettingsBackendPage
import ohos_app_cangjie_entry.pages.CallHistoryPage
import ohos_app_cangjie_entry.pages.CallScreen
import ohos_app_cangjie_entry.pages.VideoCallScreen
import ohos_app_cangjie_entry.pages.ChangePhonePage
import ohos_app_cangjie_entry.pages.TelegramVoipPage
import ohos_app_cangjie_entry.pages.TelegramCallsPage

import ohos_app_cangjie_entry.pages.PassportPage
import ohos_app_cangjie_entry.pages.PassportDocumentPage
import ohos_app_cangjie_entry.pages.PeersNearbyPage
import ohos_app_cangjie_entry.pages.LanguageLinkPreviewPage
import ohos_app_cangjie_entry.services.setPendingLanguagePreviewIdentifier
import ohos_app_cangjie_entry.pages.UpdateInfoPage
import ohos_app_cangjie_entry.pages.PermissionPage
import ohos_app_cangjie_entry.pages.PremiumPage
import ohos_app_cangjie_entry.services.getCallService
import ohos_app_cangjie_entry.models.CallSession
import ohos_app_cangjie_entry.core.storage.initAppTheme
import ohos_app_cangjie_entry.core.storage.initDownloadPolicy
import ohos_app_cangjie_entry.core.storage.initI18n

/**
 * 主页 Tab 框架（iOS Telegram 4-Tab 风格）
 * 对应 iOS TelegramRootController + TabBarControllerImpl
 *
 * iOS Tab 顺序:
 * 0: Contacts (联系人)
 * 1: Calls (通话)
 * 2: Chats (聊天) - 默认选中
 * 3: Settings (设置)
 * 右侧: Search (搜索图标)
 *
 * iOS 文件参考:
 * - submodules/TelegramUI/Sources/TelegramRootController.swift
 * - submodules/TabBarUI/Sources/TabBarController.swift
 */
@Component
public class MainTabPage {
    // 当前选中的 Tab 索引，默认为 Contacts (index 0)
    @State var currentIndex: Int32 = 0
    
    // 导航栈，用于页面跳转
    @Provide var pageStack: NavPathStack = NavPathStack()

    // 来电状态 — 用于显示/隐藏来电覆盖层
    @State var showIncomingCall: Bool = false
    @State var incomingCallerName: String = ""
    @State var incomingCallIsVideo: Bool = false

    /**
     * 页面初始化 — 注册来电回调 + 启动状态同步
     * 参考 iOS TelegramRootController 的来电检测机制
     */
    public func aboutToAppear(): Unit {
        // Restore persisted settings at startup
        initAppTheme()
        initDownloadPolicy()
        initI18n()
        Hilog.info(0, "CjTelegram", "[MainTabPage] aboutToAppear — initializing CallService")
        // 确保 CallService 尽早初始化，注册 updateCallback
        let callService = getCallService()

        // 注册来电回调（可能从 spawn 线程调用，需 launch 回主线程）
        callService.setIncomingCallCallback({ session: CallSession =>
            Hilog.info(0, "CjTelegram", "[MainTabPage] Incoming call callback! from=${session.peerName} video=${session.isVideo}")
            let name = session.peerName
            let isVideo = session.isVideo
            launch {
                this.incomingCallerName = name
                this.incomingCallIsVideo = isVideo
                this.showIncomingCall = true
            }
        })

        // 启动轮询 — 备用机制，防止回调线程问题
        spawn {
            while (true) {
                sleep(Duration.millisecond * 500)
                let callOpt = getCallService().getCurrentCall()
                launch {
                    match (callOpt) {
                        case Some(c) =>
                            if (c.state == "ringing" && !this.showIncomingCall) {
                                this.incomingCallerName = c.peerName
                                this.incomingCallIsVideo = c.isVideo
                                this.showIncomingCall = true
                            } else if (c.state != "ringing" && this.showIncomingCall) {
                                this.showIncomingCall = false
                            }
                        case None =>
                            if (this.showIncomingCall) {
                                this.showIncomingCall = false
                            }
                    }
                }
            }
        }
    }

    /**
     * 接听来电
     */
    private func handleAcceptCall(): Unit {
        Hilog.info(0, "CjTelegram", "[MainTabPage] User accepted incoming call")
        this.showIncomingCall = false
        getCallService().acceptCall()
        // 跳转到通话界面
        this.pageStack.pushPathByName("CallScreen", "incoming")
    }

    /**
     * 拒绝来电
     */
    private func handleDeclineCall(): Unit {
        Hilog.info(0, "CjTelegram", "[MainTabPage] User declined incoming call")
        this.showIncomingCall = false
        getCallService().rejectCall()
        // 延迟清理
        spawn {
            sleep(Duration.second * 1)
            getCallService().clearCurrentCall()
        }
    }

    /**
     * Contacts Tab 栏构建器
     */
    @Builder
    func contactsTabBuilder() {
        Column {
            Text("👤")
                .fontSize(22)
                .margin(bottom: 2)
            Text("Contacts")
                .fontSize(10)
                .fontColor(if (this.currentIndex == 0) { 0x317AFF } else { 0x999999 })
                .fontWeight(if (this.currentIndex == 0) { FontWeight.Medium } else { FontWeight.Regular })
        }
        .width(100.percent)
        .height(100.percent)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
    }

    /**
     * Calls Tab 栏构建器
     */
    @Builder
    func callsTabBuilder() {
        Column {
            Text("📞")
                .fontSize(22)
                .margin(bottom: 2)
            Text("Calls")
                .fontSize(10)
                .fontColor(if (this.currentIndex == 1) { 0x317AFF } else { 0x999999 })
                .fontWeight(if (this.currentIndex == 1) { FontWeight.Medium } else { FontWeight.Regular })
        }
        .width(100.percent)
        .height(100.percent)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
    }

    /**
     * Chats Tab 栏构建器
     */
    @Builder
    func chatsTabBuilder() {
        Column {
            Text("💬")
                .fontSize(22)
                .margin(bottom: 2)
            Text("Chats")
                .fontSize(10)
                .fontColor(if (this.currentIndex == 2) { 0x317AFF } else { 0x999999 })
                .fontWeight(if (this.currentIndex == 2) { FontWeight.Medium } else { FontWeight.Regular })
        }
        .width(100.percent)
        .height(100.percent)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
    }

    /**
     * Settings Tab 栏构建器
     */
    @Builder
    func settingsTabBuilder() {
        Column {
            Text("⚙️")
                .fontSize(22)
                .margin(bottom: 2)
            Text("Settings")
                .fontSize(10)
                .fontColor(if (this.currentIndex == 3) { 0x317AFF } else { 0x999999 })
                .fontWeight(if (this.currentIndex == 3) { FontWeight.Medium } else { FontWeight.Regular })
        }
        .width(100.percent)
        .height(100.percent)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
    }

    /**
     * 路由表 Builder - 定义子页面路由
     */
    @Builder
    func pageMap(name: String, param: Any) {
        if (name == "ChatRoomPage") {
            ChatRoomPage()
        } else if (name == "CreateGroupPage") {
            CreateGroupPage()
        } else if (name == "AddContactPage") {
            AddContactPage()
        } else if (name == "CreateChannelPage") {
            CreateChannelPage()
        } else if (name == "GroupDetailsPage") {
            GroupDetailsPage()
        } else if (name == "GroupMembersPage") {
            GroupMembersPage()
        } else if (name == "InviteLinkPage") {
            InviteLinkPage()
        } else if (name == "InviteLinksPage") {
            InviteLinksPage()
        } else if (name == "InviteLinkEditPage") {
            InviteLinkEditPageArguments()
        } else if (name == "AdminManagePage") {
            AdminManagePage()
        } else if (name == "SharedMediaPage") {
            SharedMediaPage()
        } else if (name == "ChatFoldersPage") {
            ChatFoldersPage()
        } else if (name == "ContactListPage") {
            ContactListPage()
        } else if (name == "UserProfilePage") {
            UserProfilePage()
        } else if (name == "EditProfilePage") {
            EditProfilePage()
        } else if (name == "NotificationSettingsPage") {
            NotificationSettingsPage()
        } else if (name == "NotificationSoundSelectionPage") {
            NotificationSoundSelectionPage()
        } else if (name == "PrivacySettingsPage") {
            PrivacySettingsPage()
        } else if (name == "AppearanceSettingsPage") {
            AppearanceSettingsPage()
        } else if (name == "DataStorageSettingsPage") {
            DataStorageSettingsPage()
        } else if (name == "SavedMessagesPage") {
            SavedMessagesPage()
        } else if (name == "DevicesPage") {
            DevicesPage()
        } else if (name == "LanguageSettingsPage") {
            LanguageSettingsPage()
        } else if (name == "UsernameSettingsPage") {
            UsernameSettingsPage()
        } else if (name == "BlacklistPage") {
            BlacklistPage()
        } else if (name == "TwoFactorAuthPage") {
            TwoFactorAuthPage()
        } else if (name == "AppLockPage") {
            AppLockPage()
        } else if (name == "SettingsBackendPage") {
            SettingsBackendPage()
        } else if (name == "CallHistoryPage") {
            CallHistoryPage()
        } else if (name == "CallScreen") {
            CallScreen()
        } else if (name == "VideoCallScreen") {
            VideoCallScreen()
        } else if (name == "ChangePhonePage") {
            ChangePhonePage()
        } else if (name == "TelegramVoipPage") {
            TelegramVoipPage()
        } else if (name == "TelegramCallsPage") {
            TelegramCallsPage()
        } else if (name == "PassportPage") {
            PassportPage()
        } else if (name == "PassportDocumentPage") {
            PassportDocumentPage()
        } else if (name == "PeersNearbyPage") {
            PeersNearbyPage()
        } else if (name == "LanguageLinkPreviewPage") {
            LanguageLinkPreviewPage()
        } else if (name == "UpdateInfoPage") {
            UpdateInfoPage()
        } else if (name == "PermissionPage") {
            PermissionPage()
        } else if (name == "PremiumPage") {
            PremiumPage()
        }
    }

    /**
     * 来电覆盖层构建器
     * 全屏半透明背景 + 来电卡片 (参考 iOS CallController incoming UI)
     */
    @Builder
    func incomingCallOverlay() {
        Column {
            // 顶部间距
            Blank()
                .height(120)

            // 来电指示文字
            Text(if (this.incomingCallIsVideo) { "Incoming Video Call" } else { "Incoming Voice Call" })
                .fontSize(16)
                .fontColor(0xCCCCCC)
                .margin(bottom: 12)

            // 来电者头像占位
            Text("📞")
                .fontSize(64)
                .margin(bottom: 16)

            // 来电者名字
            Text(this.incomingCallerName)
                .fontSize(28)
                .fontWeight(FontWeight.Bold)
                .fontColor(0xFFFFFF)
                .margin(bottom: 8)

            // 状态文字
            Text("is calling you...")
                .fontSize(16)
                .fontColor(0xCCCCCC)
                .margin(bottom: 60)

            // 按钮行
            Row {
                // 拒绝按钮
                Column {
                    Text("✕")
                        .fontSize(32)
                        .fontColor(0xFFFFFF)
                        .textAlign(TextAlign.Center)
                        .width(64)
                        .height(64)
                        .borderRadius(32)
                        .backgroundColor(0xE53935)
                        .onClick({ _e: ClickEvent =>
                            this.handleDeclineCall()
                        })
                    Text("Decline")
                        .fontSize(14)
                        .fontColor(0xCCCCCC)
                        .margin(top: 8)
                }
                .alignItems(HorizontalAlign.Center)

                // 间距
                Blank()
                    .width(80)

                // 接听按钮
                Column {
                    Text("✓")
                        .fontSize(32)
                        .fontColor(0xFFFFFF)
                        .textAlign(TextAlign.Center)
                        .width(64)
                        .height(64)
                        .borderRadius(32)
                        .backgroundColor(0x43A047)
                        .onClick({ _e: ClickEvent =>
                            this.handleAcceptCall()
                        })
                    Text("Accept")
                        .fontSize(14)
                        .fontColor(0xCCCCCC)
                        .margin(top: 8)
                }
                .alignItems(HorizontalAlign.Center)
            }
            .justifyContent(FlexAlign.Center)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xCC1B1B1B)
        .justifyContent(FlexAlign.Start)
        .alignItems(HorizontalAlign.Center)
    }

    public func build() {
        // 使用 Stack 包裹，来电时可以在最上层覆盖来电界面
        Stack {
            // 使用 Navigation 包裹以支持页面跳转
            Navigation(this.pageStack) {
                // Tabs 组件 - 底部导航栏（iOS Telegram 4-Tab 布局）
                Tabs(barPosition: BarPosition.End) {
                    // Tab 0: Contacts (联系人)
                    TabContent() {
                        ContactListPage()
                    }
                    .tabBar(bind(this.contactsTabBuilder, this))

                    // Tab 1: Calls (通话) — Phase K5
                    TabContent() {
                        CallHistoryPage()
                    }
                    .tabBar(bind(this.callsTabBuilder, this))

                    // Tab 2: Chats (聊天) - 默认选中
                    TabContent() {
                        ChatListPage()
                    }
                    .tabBar(bind(this.chatsTabBuilder, this))

                    // Tab 3: Settings (设置)
                    TabContent() {
                        SettingsPage()
                    }
                    .tabBar(bind(this.settingsTabBuilder, this))
                }
                .barMode(BarMode.Fixed)           // 固定导航栏（不可滚动）
                .barWidth(100.percent)            // Tab 栏宽度
                .barHeight(56)                    // Tab 栏高度 (iOS 为 49 + 安全区域)
                .animationDuration(300.0)           // 切换动画时长
                .backgroundColor(0xFFFFFF)        // 背景色
                .onChange({ index: Int32 =>
                    // Tab 切换事件 - 对应 iOS TabBarController.selectedIndex setter
                    this.currentIndex = index
                })
            }
            .navDestination(bind<String, Any>(this.pageMap, this))
            .hideTitleBar(true)

            // 来电覆盖层 — 仅在收到来电且状态为 ringing 时显示
            if (this.showIncomingCall) {
                incomingCallOverlay()
            }
        }
    }
}
