package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.core.mtproto.*

/**
 * 用户资料页面（Phase F2）
 * 
 * 参照 TelegramHarmony UserProfilePage.ets
 * 
 * 功能:
 * - 显示用户头像、名称、用户名、在线状态
 * - 操作按钮（消息、语音通话、视频通话）
 * - 用户详细信息（手机号、Bio）
 * - 共享媒体
 * - 屏蔽/取消屏蔽
 */
@Component
public class UserProfilePage {
    @Consume var pageStack: NavPathStack
    
    @State var displayName: String = ""
    @State var username: String = ""
    @State var phone: String = ""
    @State var bio: String = "Hey, I'm using Telegram!"
    @State var avatarText: String = "U"
    @State var isBlocked: Bool = false
    @State var isLoading: Bool = true
    @State var onlineStatus: String = "最近上线"
    @State var showBlockConfirm: Bool = false
    @State var showDeleteContactConfirm: Bool = false
    
    // Phase P6-7: 头像大图查看
    @State var showAvatarViewer: Bool = false
    @State var avatarPhotoPath: String = ""
    
    // Phase P6-8: 每用户独立通知
    @State var isMuted: Bool = false
    @State var deleteContactResult: String = ""
    
    protected override func aboutToAppear(): Unit {
        // 从选中的聊天中获取用户信息
        let chatId = getSelectedChatId()
        let chatName = getSelectedChatName()
        let peerType = getSelectedChatPeerType()
        
        this.displayName = chatName
        this.avatarText = if (chatName.size > 0) { chatName.toRuneArray()[0].toString() } else { "U" }
        
        // 从缓存获取详细用户信息
        let chatListService = getRealChatListService()
        match (chatListService.getCachedUser(chatId)) {
            case Some(user) =>
                this.displayName = user.firstName
                if (user.lastName.size > 0) {
                    this.displayName = "${user.firstName} ${user.lastName}"
                }
                this.username = user.username
                this.phone = user.phone
                this.avatarText = if (user.firstName.size > 0) { user.firstName.toRuneArray()[0].toString() } else { "U" }
            case None =>
                Hilog.info(0, "CjTelegram", "[UserProfilePage] User not in cache: ${chatId}")
        }
        
        // Phase P6-7: 加载用户头像
        this.avatarPhotoPath = getUserPhotoService().getUserPhotoPath(chatId)
        
        // Phase P6-8: 加载用户通知设置
        this.loadUserNotifySettings(chatId)
        
        this.isLoading = false
    }
    
    public func build() {
        NavDestination() {
        Column {
            // 导航栏
            Row {
                Text("← 返回")
                    .fontSize(16)
                    .fontColor(0x317AFF)
                    .onClick({ evt =>
                        this.pageStack.pop()
                    })
                
                Text("资料")
                    .fontSize(17)
                    .fontWeight(FontWeight.Medium)
                    .layoutWeight(1)
                    .textAlign(TextAlign.Center)
                
                Row { }.width(60)
            }
            .width(100.percent)
            .height(56)
            .padding(left: 8, right: 8)
            .backgroundColor(0xFFFFFF)
            .alignItems(VerticalAlign.Center)
            
            if (this.isLoading) {
                Column {
                    LoadingProgress()
                        .width(48)
                        .height(48)
                        .color(0x317AFF)
                    Text("加载中...")
                        .fontSize(15)
                        .fontColor(0x8E8E93)
                        .margin(top: 16)
                }
                .width(100.percent)
                .layoutWeight(1)
                .justifyContent(FlexAlign.Center)
            } else {
                List {
                    // 用户头像和名称
                    ListItem {
                        Column {
                            // 头像
                            if (this.avatarPhotoPath.size > 0) {
                                Image(this.avatarPhotoPath)
                                    .width(100)
                                    .height(100)
                                    .borderRadius(50)
                                    .objectFit(ImageFit.Cover)
                                    .onClick({ evt =>
                                        this.showAvatarViewer = true
                                    })
                            } else {
                                Text(this.avatarText)
                                    .fontSize(36)
                                    .fontColor(0xFFFFFF)
                                    .width(100)
                                    .height(100)
                                    .borderRadius(50)
                                    .backgroundColor(0x317AFF)
                                    .textAlign(TextAlign.Center)
                                    .onClick({ evt =>
                                        this.showAvatarViewer = true
                                    })
                            }
                            
                            // 名称
                            Text(this.displayName)
                                .fontSize(24)
                                .fontWeight(FontWeight.Bold)
                                .fontColor(0x000000)
                                .margin(top: 16)
                            
                            // 用户名
                            if (this.username.size > 0) {
                                Text("@${this.username}")
                                    .fontSize(16)
                                    .fontColor(0x317AFF)
                                    .margin(top: 4)
                            }
                            
                            // 在线状态
                            Text(this.onlineStatus)
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 4)
                        }
                        .width(100.percent)
                        .padding(top: 24, bottom: 24)
                        .backgroundColor(0xFFFFFF)
                        .alignItems(HorizontalAlign.Center)
                    }
                    
                    // 操作按钮
                    ListItem {
                        Row {
                            // 消息
                            Column {
                                Column { 
                                    Text("💬")
                                        .fontSize(24)
                                }
                                .width(56)
                                .height(56)
                                .backgroundColor(0xE3F2FD)
                                .borderRadius(16)
                                .justifyContent(FlexAlign.Center)
                                .alignItems(HorizontalAlign.Center)
                                
                                Text("消息")
                                    .fontSize(12)
                                    .fontColor(0x317AFF)
                                    .margin(top: 8)
                            }
                            .onClick({ evt =>
                                this.pageStack.pop()
                                // Navigate to chat
                            })
                            
                            // 语音通话
                            Column {
                                Column {
                                    Text("📞")
                                        .fontSize(24)
                                }
                                .width(56)
                                .height(56)
                                .backgroundColor(0xE8F5E9)
                                .borderRadius(16)
                                .justifyContent(FlexAlign.Center)
                                .alignItems(HorizontalAlign.Center)
                                
                                Text("通话")
                                    .fontSize(12)
                                    .fontColor(0x34C759)
                                    .margin(top: 8)
                            }
                            .margin(left: 24)
                            .onClick({ evt =>
                                let chatId = getSelectedChatId()
                                let _ = getCallService().requestCall(chatId, 0, this.displayName, false)
                                this.pageStack.pushPathByName("CallScreen", "")
                            })
                            
                            // 视频通话
                            Column {
                                Column {
                                    Text("📹")
                                        .fontSize(24)
                                }
                                .width(56)
                                .height(56)
                                .backgroundColor(0xFFF3E0)
                                .borderRadius(16)
                                .justifyContent(FlexAlign.Center)
                                .alignItems(HorizontalAlign.Center)
                                
                                Text("视频")
                                    .fontSize(12)
                                    .fontColor(0xFF9500)
                                    .margin(top: 8)
                            }
                            .margin(left: 24)
                            .onClick({ evt =>
                                let chatId = getSelectedChatId()
                                let _ = getCallService().requestCall(chatId, 0, this.displayName, true)
                                this.pageStack.pushPathByName("VideoCallScreen", "")
                            })
                        }
                        .width(100.percent)
                        .padding(top: 16, bottom: 20)
                        .backgroundColor(0xFFFFFF)
                        .justifyContent(FlexAlign.Center)
                    }
                    
                    // 分隔
                    ListItem {
                        Column { }.width(100.percent).height(20).backgroundColor(0xF2F2F7)
                    }
                    
                    // 用户信息
                    ListItem {
                        Column {
                            // 手机号
                            if (this.phone.size > 0) {
                                Row {
                                    Column {
                                        Text("+${this.phone}")
                                            .fontSize(16)
                                            .fontColor(0x000000)
                                        Text("手机")
                                            .fontSize(13)
                                            .fontColor(0x8E8E93)
                                            .margin(top: 2)
                                    }
                                    .alignItems(HorizontalAlign.Start)
                                    .layoutWeight(1)
                                }
                                .width(100.percent)
                                .padding(left: 16, right: 16, top: 12, bottom: 12)
                                
                                Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                            }
                            
                            // Bio
                            Row {
                                Column {
                                    Text(this.bio)
                                        .fontSize(16)
                                        .fontColor(0x000000)
                                    Text("Bio")
                                        .fontSize(13)
                                        .fontColor(0x8E8E93)
                                        .margin(top: 2)
                                }
                                .alignItems(HorizontalAlign.Start)
                                .layoutWeight(1)
                            }
                            .width(100.percent)
                            .padding(left: 16, right: 16, top: 12, bottom: 12)
                        }
                        .backgroundColor(0xFFFFFF)
                    }
                    
                    // 分隔
                    ListItem {
                        Column { }.width(100.percent).height(20).backgroundColor(0xF2F2F7)
                    }
                    
                    // 更多操作
                    ListItem {
                        Column {
                            // 通知
                            Row {
                                Text(if (this.isMuted) { "🔕" } else { "🔔" })
                                    .fontSize(20)
                                    .margin(right: 12)
                                Text("通知")
                                    .fontSize(17)
                                    .fontColor(0x000000)
                                    .layoutWeight(1)
                                Toggle(ToggleType.Switch, isOn: !this.isMuted)
                                    .selectedColor(0x34C759)
                                    .onChange({ isOn: Bool =>
                                        this.updateUserNotifySettings(!isOn)
                                    })
                            }
                            .width(100.percent)
                            .height(56)
                            .padding(left: 16, right: 16)
                            
                            Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)
                            
                            // 共享媒体
                            Row {
                                Text("🖼")
                                    .fontSize(20)
                                    .margin(right: 12)
                                Text("共享媒体")
                                    .fontSize(17)
                                    .fontColor(0x000000)
                                    .layoutWeight(1)
                                Text("›")
                                    .fontSize(20)
                                    .fontColor(0xC7C7CC)
                            }
                            .width(100.percent)
                            .height(56)
                            .padding(left: 16, right: 16)
                            .onClick({ evt =>
                                this.pageStack.pushPathByName("SharedMediaPage", "")
                            })
                            
                            Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)
                            
                            // 删除联系人
                            Row {
                                Text("👤")
                                    .fontSize(20)
                                    .margin(right: 12)
                                Text("Delete Contact")
                                    .fontSize(17)
                                    .fontColor(0xFF3B30)
                                    .layoutWeight(1)
                            }
                            .width(100.percent)
                            .height(56)
                            .padding(left: 16, right: 16)
                            .onClick({ evt =>
                                this.showDeleteContactConfirm = true
                            })

                            Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)

                            // 屏蔽用户
                            Row {
                                Text("🚫")
                                    .fontSize(20)
                                    .margin(right: 12)
                                Text(if (this.isBlocked) { "取消屏蔽" } else { "屏蔽用户" })
                                    .fontSize(17)
                                    .fontColor(0xFF3B30)
                                    .layoutWeight(1)
                            }
                            .width(100.percent)
                            .height(56)
                            .padding(left: 16, right: 16)
                            .onClick({ evt =>
                                this.showBlockConfirm = true
                            })
                        }
                        .backgroundColor(0xFFFFFF)
                    }
                }
                .width(100.percent)
                .layoutWeight(1)
                .backgroundColor(0xF2F2F7)
            }
            
            // 屏蔽确认对话框
            if (this.showBlockConfirm) {
                Column {
                    Column { }
                        .width(100.percent)
                        .layoutWeight(1)
                        .backgroundColor(0x66000000)
                        .onClick({ evt => this.showBlockConfirm = false })
                    
                    Column {
                        Text(if (this.isBlocked) { "取消屏蔽？" } else { "屏蔽用户？" })
                            .fontSize(17)
                            .fontWeight(FontWeight.Bold)
                            .margin(top: 20)
                        
                        Text(if (this.isBlocked) { "该用户将可以再次向你发送消息。" } else { "该用户将无法向你发送消息。" })
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .textAlign(TextAlign.Center)
                            .margin(top: 8, left: 20, right: 20, bottom: 20)
                        
                        Divider().color(0xE5E5EA).strokeWidth(1)
                        
                        Row {
                            Button("取消")
                                .layoutWeight(1)
                                .height(44)
                                .fontSize(17)
                                .fontColor(0x317AFF)
                                .backgroundColor(0x00000000)
                                .onClick({ evt => this.showBlockConfirm = false })
                            
                            Divider()
                                .vertical(true)
                                .height(44)
                                .color(0xE5E5EA)
                                .strokeWidth(1)
                            
                            Button(if (this.isBlocked) { "取消屏蔽" } else { "屏蔽" })
                                .layoutWeight(1)
                                .height(44)
                                .fontSize(17)
                                .fontWeight(FontWeight.Bold)
                                .fontColor(0xFF3B30)
                                .backgroundColor(0x00000000)
                                .onClick({ evt =>
                                    this.showBlockConfirm = false
                                    this.toggleBlockUser()
                                })
                        }
                    }
                    .width(300)
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(14)
                    .alignItems(HorizontalAlign.Center)
                    .margin(bottom: 100)
                }
                .width(100.percent)
                .height(100.percent)
                .justifyContent(FlexAlign.End)
                .alignItems(HorizontalAlign.Center)
                .position(x: 0, y: 0)
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xFFFFFF)
            // 删除联系人确认对话框
            if (this.showDeleteContactConfirm) {
                Column {
                    Column { }
                        .width(100.percent)
                        .layoutWeight(1)
                        .backgroundColor(0x66000000)
                        .onClick({ evt => this.showDeleteContactConfirm = false })

                    Column {
                        Text("Delete Contact?")
                            .fontSize(17)
                            .fontWeight(FontWeight.Bold)
                            .margin(top: 20)

                        Text("This person will be removed from your contacts.")
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .textAlign(TextAlign.Center)
                            .margin(top: 8, left: 20, right: 20, bottom: 20)

                        Divider().color(0xE5E5EA).strokeWidth(1)

                        Row {
                            Button("Cancel")
                                .layoutWeight(1)
                                .height(44)
                                .fontSize(17)
                                .fontColor(0x317AFF)
                                .backgroundColor(0x00000000)
                                .onClick({ evt => this.showDeleteContactConfirm = false })

                            Divider()
                                .vertical(true)
                                .height(44)
                                .color(0xE5E5EA)
                                .strokeWidth(1)

                            Button("Delete")
                                .layoutWeight(1)
                                .height(44)
                                .fontSize(17)
                                .fontWeight(FontWeight.Bold)
                                .fontColor(0xFF3B30)
                                .backgroundColor(0x00000000)
                                .onClick({ evt =>
                                    this.showDeleteContactConfirm = false
                                    this.doDeleteContact()
                                })
                        }
                    }
                    .width(300)
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(14)
                    .alignItems(HorizontalAlign.Center)
                    .margin(bottom: 200)
                }
                .width(100.percent)
                .height(100.percent)
                .justifyContent(FlexAlign.End)
                .alignItems(HorizontalAlign.Center)
                .position(x: 0, y: 0)
            }
            // Phase P6-7: 全屏头像查看器
            if (this.showAvatarViewer) {
                Column {
                    // 顶部栏（关闭按钮 + 用户名）
                    Row {
                        Text("✕")
                            .fontSize(22)
                            .fontColor(0xFFFFFF)
                            .onClick({ evt =>
                                this.showAvatarViewer = false
                            })
                        Text(this.displayName)
                            .fontSize(17)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0xFFFFFF)
                            .layoutWeight(1)
                            .textAlign(TextAlign.Center)
                        Text(" ")
                            .fontSize(22)
                            .width(22)
                    }
                    .width(100.percent)
                    .padding(left: 16, right: 16, top: 48, bottom: 12)
                    
                    // 头像大图
                    Column {
                        if (this.avatarPhotoPath.size > 0) {
                            Image(this.avatarPhotoPath)
                                .width(100.percent)
                                .objectFit(ImageFit.Contain)
                        } else {
                            Text(this.avatarText)
                                .fontSize(100)
                                .fontColor(0xFFFFFF)
                                .width(200)
                                .height(200)
                                .borderRadius(100)
                                .backgroundColor(0x317AFF)
                                .textAlign(TextAlign.Center)
                        }
                    }
                    .layoutWeight(1)
                    .width(100.percent)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                }
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0x000000)
                .position(x: 0, y: 0)
                .onClick({ evt =>
                    this.showAvatarViewer = false
                })
            }
        }
        .hideTitleBar(true)
    }

    private func doDeleteContact(): Unit {
        let userId = getSelectedChatId()
        spawn {
            try {
                let contactService = getRealContactService()
                let msgService = getRealMessageService()
                let accessHash = msgService.getAccessHashForUser(userId)
                let success = contactService.deleteContact(userId, accessHash)
                let result = if (success) { "Contact deleted" } else { "Failed to delete contact" }
                Hilog.info(0, "CjTelegram", "[UserProfile] Delete contact: ${result}")
                launch { this.deleteContactResult = result }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[UserProfile] Delete contact exception: ${e}")
                launch { this.deleteContactResult = "Error: ${e}" }
            }
        }
    }

    /**
     * 调用 contacts.block 或 contacts.unblock API
     */
    private func toggleBlockUser() {
        let userId = getSelectedChatId()
        let wasBlocked = this.isBlocked
        // Optimistic UI update
        this.isBlocked = !wasBlocked

        spawn {
            try {
                let client = getMTProtoClient()
                let messageService = getRealMessageService()

                let peer = InputPeerUser()
                peer.userId = userId
                peer.accessHash = messageService.getAccessHashForUser(userId)

                var requestBytes = Array<Byte>(0, repeat: 0)
                if (wasBlocked) {
                    let req = ContactsUnblock()
                    req.id = peer
                    requestBytes = req.toBytes()
                    Hilog.info(0, "CjTelegram", "[UserProfile] Unblocking user ${userId}...")
                } else {
                    let req = ContactsBlock()
                    req.id = peer
                    requestBytes = req.toBytes()
                    Hilog.info(0, "CjTelegram", "[UserProfile] Blocking user ${userId}...")
                }

                let responseData = client.sendRequest(requestBytes)
                if (responseData.size >= 4) {
                    let d = TLDeserializer(responseData)
                    let ctor = d.readUInt32()
                    if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                        let errorCode = d.readInt32()
                        let errorMsg = d.readString()
                        Hilog.info(0, "CjTelegram", "[UserProfile] Block/unblock error: ${errorCode} ${errorMsg}")
                        launch { this.isBlocked = wasBlocked }
                    } else {
                        let action = if (wasBlocked) { "Unblocked" } else { "Blocked" }
                        Hilog.info(0, "CjTelegram", "[UserProfile] ${action} user ${userId} successfully")
                    }
                } else {
                    Hilog.info(0, "CjTelegram", "[UserProfile] Empty response for block/unblock")
                    launch { this.isBlocked = wasBlocked }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[UserProfile] Block/unblock exception: ${e}")
                launch { this.isBlocked = wasBlocked }
            }
        }
    }

    /**
     * Phase P6-8: 加载用户独立通知设置
     * account.getNotifySettings#12b3ad31 peer:InputNotifyPeer = PeerNotifySettings
     */
    private func loadUserNotifySettings(userId: Int64) {
        spawn {
            try {
                let client = getMTProtoClient()
                let messageService = getRealMessageService()
                let accessHash = messageService.getAccessHashForUser(userId)

                let serializer = TLSerializer()
                serializer.writeUInt32(0x12b3ad31)
                serializer.writeUInt32(0xb8bc5b0c)
                serializer.writeUInt32(0xdde8a54c)
                serializer.writeInt64(userId)
                serializer.writeInt64(accessHash)

                let responseData = client.sendRequest(serializer.getBytes())
                if (responseData.size >= 4) {
                    let d = TLDeserializer(responseData)
                    let ctor = d.readUInt32()
                    if (ctor == 0x99622c0c) {
                        let flags = d.readInt32()
                        if ((flags & 1) != 0) {
                            let _ = d.readUInt32()
                        }
                        if ((flags & 2) != 0) {
                            let _ = d.readUInt32()
                        }
                        if ((flags & 4) != 0) {
                            let muteUntil = d.readInt32()
                            let muted = muteUntil > 0
                            Hilog.info(0, "CjTelegram", "[UserProfile] Notify settings loaded: mute_until=${muteUntil}")
                            launch { this.isMuted = muted }
                        } else {
                            launch { this.isMuted = false }
                        }
                    } else if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                        let errorCode = d.readInt32()
                        let errorMsg = d.readString()
                        Hilog.info(0, "CjTelegram", "[UserProfile] getNotifySettings error: ${errorCode} ${errorMsg}")
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[UserProfile] loadNotifySettings exception: ${e}")
            }
        }
    }

    /**
     * Phase P6-8: 更新用户独立通知设置
     * account.updateNotifySettings#84be5b93 peer:InputNotifyPeer settings:InputPeerNotifySettings = Bool
     */
    private func updateUserNotifySettings(mute: Bool) {
        let userId = getSelectedChatId()
        let wasMuted = this.isMuted
        this.isMuted = mute

        spawn {
            try {
                let client = getMTProtoClient()
                let messageService = getRealMessageService()
                let accessHash = messageService.getAccessHashForUser(userId)

                let req = AccountUpdatePeerNotifySettings()
                let peer = InputPeerUser()
                peer.userId = userId
                peer.accessHash = accessHash
                req.peer = peer
                req.muteUntil = if (mute) { Int32(2147483647) } else { Int32(0) }
                req.showPreviews = !mute
                req.silent = mute

                let responseData = client.sendRequest(req.toBytes())
                if (responseData.size >= 4) {
                    let d = TLDeserializer(responseData)
                    let ctor = d.readUInt32()
                    if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                        let errorCode = d.readInt32()
                        let errorMsg = d.readString()
                        Hilog.info(0, "CjTelegram", "[UserProfile] updateNotifySettings error: ${errorCode} ${errorMsg}")
                        launch { this.isMuted = wasMuted }
                    } else {
                        let action = if (mute) { "Muted" } else { "Unmuted" }
                        Hilog.info(0, "CjTelegram", "[UserProfile] ${action} user ${userId} successfully")
                    }
                } else {
                    Hilog.info(0, "CjTelegram", "[UserProfile] Empty response for updateNotifySettings")
                    launch { this.isMuted = wasMuted }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[UserProfile] updateNotifySettings exception: ${e}")
                launch { this.isMuted = wasMuted }
            }
        }
    }
}
