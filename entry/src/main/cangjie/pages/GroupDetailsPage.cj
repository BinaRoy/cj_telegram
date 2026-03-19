package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import kit.CoreFileKit.*
import ohos_app_cangjie_entry.services.*

/**
 * Phase S2: 群组/频道详情页面（增强版）
 * 对应 TelegramHarmony GroupDetailsPage.ets
 * 
 * 显示群组/频道的详细信息和操作:
 * - 头像 + 名称 + 类型
 * - 群组描述（about）
 * - 成员数 + 在线数
 * - 操作列表: 成员、邀请链接、搜索消息、共享媒体、通知、退出
 */
@Component
public class GroupDetailsPage {
    @State var groupName: String = ""
    @State var groupType: String = ""  // chat/channel
    @State var membersCount: Int32 = 0
    @State var onlineCount: Int32 = 0
    @State var aboutText: String = ""
    @State var isLoading: Bool = true
    @State var username: String = ""
    @State var showEditName: Bool = false
    @State var showEditAbout: Bool = false
    @State var editNameText: String = ""
    @State var editAboutText: String = ""
    @State var toastMessage: String = ""
    @State var showToast: Bool = false
    
    // Phase P6-6: 群组头像上传
    @State var showPhotoPicker: Bool = false
    @State var isUploadingPhoto: Bool = false
    
    // Phase P7B-3: 频道公开/私有切换
    @State var showChannelType: Bool = false
    @State var isPublicChannel: Bool = false
    @State var channelUsernameInput: String = ""
    
    @Consume var pageStack: NavPathStack
    
    protected override func aboutToAppear(): Unit {
        this.groupName = getSelectedChatName()
        this.groupType = getSelectedChatPeerType()
        // P7B-3: 加载频道用户名
        this.username = getSelectedChatUsername()
        this.isPublicChannel = this.username.size > 0
        this.channelUsernameInput = this.username
        this.loadFullInfo()
    }
    
    private func loadFullInfo(): Unit {
        let peerType = this.groupType
        let peerId = getSelectedChatId()
        spawn {
            try {
                let msgService = getRealMessageService()
                let fullInfo = msgService.getFullChatInfo(peerType, peerId)
                let about = fullInfo.about
                let members = fullInfo.membersCount
                let online = fullInfo.onlineCount
                Hilog.info(0, "CjTelegram", "[GroupDetailsPage] Loaded full info: members=${members}")
                launch {
                    this.aboutText = about
                    this.membersCount = members
                    this.onlineCount = online
                    this.isLoading = false
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[GroupDetailsPage] Load full info failed: ${e}")
                launch { this.isLoading = false }
            }
        }
    }

    private func saveGroupName(): Unit {
        let newName = this.editNameText
        if (newName.size == 0) { return }
        let peerType = this.groupType
        let peerId = getSelectedChatId()
        this.showEditName = false
        spawn {
            try {
                let msgService = getRealMessageService()
                let ok = msgService.editGroupTitle(peerType, peerId, newName)
                let msg = if (ok) { "Name updated" } else { "Failed to update name" }
                launch {
                    if (ok) { this.groupName = newName }
                    this.toastMessage = msg
                    this.showToast = true
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[GroupDetailsPage] Edit name failed: ${e}")
            }
        }
    }

    private func saveGroupAbout(): Unit {
        let newAbout = this.editAboutText
        let peerType = this.groupType
        let peerId = getSelectedChatId()
        this.showEditAbout = false
        spawn {
            try {
                let msgService = getRealMessageService()
                let ok = msgService.editGroupAbout(peerType, peerId, newAbout)
                let msg = if (ok) { "Description updated" } else { "Failed to update description" }
                launch {
                    if (ok) { this.aboutText = newAbout }
                    this.toastMessage = msg
                    this.showToast = true
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[GroupDetailsPage] Edit about failed: ${e}")
            }
        }
    }

    // P7B-3: 保存频道用户名（公开/私有切换）
    private func saveChannelUsername(): Unit {
        let newUsername = if (this.isPublicChannel) { this.channelUsernameInput } else { "" }
        let peerId = getSelectedChatId()
        spawn {
            try {
                let msgService = getRealMessageService()
                let ok = msgService.updateChannelUsername(peerId, newUsername)
                let msg = if (ok) {
                    if (newUsername.size > 0) { "Channel is now public" } else { "Channel is now private" }
                } else { "Failed to update channel type" }
                launch {
                    if (ok) {
                        this.username = newUsername
                        setSelectedChatUsername(newUsername)
                        this.showChannelType = false
                    }
                    this.toastMessage = msg
                    this.showToast = true
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[GroupDetailsPage] updateChannelUsername failed: ${e}")
            }
        }
    }

    private func getAvatarLetter(): String {
        if (this.groupName.size > 0) {
            return this.groupName.toRuneArray()[0].toString()
        }
        return "?"
    }

    private func getTypeLabel(): String {
        if (this.groupType == "channel") { return "Channel" }
        return "Group"
    }

    private func getChannelTypeLabel(): String {
        if (this.username.size > 0) { return "Public" }
        return "Private"
    }

    private func getMembersLabel(): String {
        if (this.membersCount > 0) {
            if (this.onlineCount > 0) {
                return "${this.membersCount} members, ${this.onlineCount} online"
            }
            return "${this.membersCount} members"
        }
        return "Members"
    }

    private func hasAbout(): Bool {
        return this.aboutText.size > 0
    }
    
    public func build() {
        NavDestination() {
            Stack {
                Scroll {
                    Column {
                        // ========== 头像区域 ==========
                        Column {
                            Row {
                                if (this.isUploadingPhoto) {
                                    Text("...")
                                        .fontSize(20)
                                        .fontColor(0xFFFFFF)
                                } else {
                                    Text(this.getAvatarLetter())
                                        .fontSize(32)
                                        .fontWeight(FontWeight.Bold)
                                        .fontColor(0xFFFFFF)
                                }
                            }
                            .width(80)
                            .height(80)
                            .borderRadius(40)
                            .backgroundColor(0x317AFF)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(VerticalAlign.Center)
                            .margin(bottom: 12)
                            .onClick({ evt =>
                                // Phase P6-6: 点击头像 → 选择照片上传
                                this.showPhotoPicker = true
                            })
                            
                            Text(this.groupName)
                                .fontSize(22)
                                .fontWeight(FontWeight.Bold)
                                .fontColor(0x000000)
                                .onClick({ evt =>
                                    this.editNameText = this.groupName
                                    this.showEditName = true
                                })
                            
                            Text("tap avatar to change photo")
                                .fontSize(11)
                                .fontColor(0xCCCCCC)
                                .margin(top: 2)

                            Text(this.getMembersLabel())
                                .fontSize(14)
                                .fontColor(0x999999)
                                .margin(top: 4)
                        }
                        .width(100.percent)
                        .padding(top: 24, bottom: 24)
                        .alignItems(HorizontalAlign.Center)
                        .backgroundColor(0xFFFFFF)

                        // ========== 描述 ==========
                        Column {
                            Row {
                                Text("About")
                                    .fontSize(13)
                                    .fontColor(0x8E8E93)
                                    .layoutWeight(1)
                                Text("Edit")
                                    .fontSize(13)
                                    .fontColor(0x0088CC)
                                    .onClick({ evt =>
                                        this.editAboutText = this.aboutText
                                        this.showEditAbout = true
                                    })
                            }
                            .width(100.percent)
                            .margin(bottom: 4)
                            Text(this.getAboutDisplay())
                                .fontSize(15)
                                .fontColor(0x000000)
                                .maxLines(5)
                        }
                        .width(100.percent)
                        .padding(left: 16, right: 16, top: 12, bottom: 12)
                        .backgroundColor(0xFFFFFF)
                        .margin(top: 8)
                        .alignItems(HorizontalAlign.Start)

                        // ========== P7B-3: 频道类型切换 ==========
                    if (this.groupType == "channel") {
                        Column {
                            Row {
                                Text("Channel Type")
                                    .fontSize(16)
                                    .fontColor(0x000000)
                                    .layoutWeight(1)
                                Text(this.getChannelTypeLabel())
                                    .fontSize(14)
                                    .fontColor(0x999999)
                                Text(" ›")
                                    .fontSize(18)
                                    .fontColor(0xC7C7CC)
                            }
                            .width(100.percent)
                            .height(52)
                            .padding(left: 16, right: 16)
                            .alignItems(VerticalAlign.Center)
                            .onClick({ evt =>
                                this.showChannelType = !this.showChannelType
                            })

                            if (this.showChannelType) {
                                Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16, right: 16)
                                // Public 选项
                                Row {
                                    Text(if (this.isPublicChannel) { "◉" } else { "○" })
                                        .fontSize(20)
                                        .fontColor(0x007AFF)
                                        .margin(right: 12)
                                    Text("Public Channel")
                                        .fontSize(15)
                                        .fontColor(0x000000)
                                        .layoutWeight(1)
                                }
                                .width(100.percent)
                                .height(44)
                                .padding(left: 16, right: 16)
                                .alignItems(VerticalAlign.Center)
                                .onClick({ evt =>
                                    this.isPublicChannel = true
                                })

                                // Private 选项
                                Row {
                                    Text(if (!this.isPublicChannel) { "◉" } else { "○" })
                                        .fontSize(20)
                                        .fontColor(0x007AFF)
                                        .margin(right: 12)
                                    Text("Private Channel")
                                        .fontSize(15)
                                        .fontColor(0x000000)
                                        .layoutWeight(1)
                                }
                                .width(100.percent)
                                .height(44)
                                .padding(left: 16, right: 16)
                                .alignItems(VerticalAlign.Center)
                                .onClick({ evt =>
                                    this.isPublicChannel = false
                                })

                                // Username 输入（公开模式时显示）
                                if (this.isPublicChannel) {
                                    Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16, right: 16)
                                    Row {
                                        Text("t.me/")
                                            .fontSize(15)
                                            .fontColor(0x999999)
                                        TextInput(text: this.channelUsernameInput, placeholder: "username")
                                            .fontSize(15)
                                            .layoutWeight(1)
                                            .backgroundColor(0x00000000)
                                            .onChange({ value: String =>
                                                this.channelUsernameInput = value
                                            })
                                    }
                                    .width(100.percent)
                                    .height(44)
                                    .padding(left: 16, right: 16)
                                    .alignItems(VerticalAlign.Center)
                                }

                                // 保存按钮
                                Row {
                                    Text("Save")
                                        .fontSize(16)
                                        .fontColor(0x007AFF)
                                        .fontWeight(FontWeight.Medium)
                                }
                                .width(100.percent)
                                .height(44)
                                .padding(left: 16, right: 16)
                                .justifyContent(FlexAlign.Center)
                                .onClick({ evt =>
                                    this.saveChannelUsername()
                                })
                            }
                        }
                        .width(100.percent)
                        .backgroundColor(0xFFFFFF)
                        .margin(top: 8)
                    }

                        // ========== 操作列表 ==========
                    Column {
                        // 成员
                        this.menuRow("Members", this.getMembersLabel(), true)
                        
                        // 管理员
                        this.menuRow("Administrators", "", true)
                        
                        // 邀请链接
                        this.menuRow("Invite Links", "", true)
                        
                        // 共享媒体
                        this.menuRow("Shared Media", "", false)
                    }
                    .width(100.percent)
                    .backgroundColor(0xFFFFFF)
                    .margin(top: 8)

                    // ========== 通知设置 ==========
                    Column {
                        Row {
                            Text("Notifications")
                                .fontSize(16)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text("On")
                                .fontSize(14)
                                .fontColor(0x999999)
                        }
                        .width(100.percent)
                        .height(52)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                    }
                    .width(100.percent)
                    .backgroundColor(0xFFFFFF)
                    .margin(top: 8)

                    // ========== 退出/删除 ==========
                    Column {
                        Row {
                            Text(this.getLeaveLabel())
                                .fontSize(16)
                                .fontColor(0xFF3B30)
                        }
                        .width(100.percent)
                        .height(52)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.doLeave()
                        })
                    }
                    .width(100.percent)
                    .backgroundColor(0xFFFFFF)
                    .margin(top: 8, bottom: 40)
                    }
                    .width(100.percent)
                }
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0xF2F2F7)

                // ========== 编辑名称对话框 ==========
                if (this.showEditName) {
                    this.editNameDialog()
                }

                // ========== 编辑描述对话框 ==========
                if (this.showEditAbout) {
                    this.editAboutDialog()
                }

                // ========== Toast ==========
                if (this.showToast) {
                    Column {
                        Text(this.toastMessage)
                            .fontSize(14)
                            .fontColor(0xFFFFFF)
                            .padding(left: 20, right: 20, top: 10, bottom: 10)
                            .backgroundColor(0x333333)
                            .borderRadius(20)
                    }
                    .width(100.percent)
                    .height(100.percent)
                    .justifyContent(FlexAlign.End)
                    .alignItems(HorizontalAlign.Center)
                    .padding(bottom: 100)
                    .onClick({ evt =>
                        this.showToast = false
                    })
                }
                
                // ========== Phase P6-6: 群组头像 PhotoPicker ==========
                if (this.showPhotoPicker) {
                    Column {
                        Column {
                            Text("Select Group Photo")
                                .fontSize(18)
                                .fontWeight(FontWeight.Bold)
                                .margin(bottom: 16)
                            
                            Text("Choose a photo from your device to set as the group avatar.")
                                .fontSize(14)
                                .fontColor(0x666666)
                                .margin(bottom: 20)
                            
                            // 模拟文件选择按钮（复用 FileBrowser 思路）
                            Button("Choose Photo")
                                .fontSize(16)
                                .fontColor(0xFFFFFF)
                                .backgroundColor(0x317AFF)
                                .borderRadius(8)
                                .width(100.percent)
                                .height(44)
                                .onClick({ evt =>
                                    this.showPhotoPicker = false
                                    this.uploadGroupPhoto()
                                })
                            
                            Button("Cancel")
                                .fontSize(16)
                                .fontColor(0x317AFF)
                                .backgroundColor(0xF0F0F0)
                                .borderRadius(8)
                                .width(100.percent)
                                .height(44)
                                .margin(top: 8)
                                .onClick({ evt =>
                                    this.showPhotoPicker = false
                                })
                        }
                        .width(80.percent)
                        .padding(24)
                        .backgroundColor(0xFFFFFF)
                        .borderRadius(16)
                    }
                    .width(100.percent)
                    .height(100.percent)
                    .backgroundColor(0x66000000)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .onClick({ evt =>
                        this.showPhotoPicker = false
                    })
                }
            }
        }
        .title("Info")
    }

    // Phase P6-6: 上传群组头像
    private func uploadGroupPhoto(): Unit {
        this.isUploadingPhoto = true
        let peerId = getSelectedChatId()
        spawn {
            try {
                let filesDir = getAppFilesDir()
                let photoDir = filesDir + "/photos"
                var photoData = Array<Byte>(0, repeat: 0)
                
                try {
                    let dirEntries = FileIo.listFile(photoDir)
                    for (entry in dirEntries) {
                        if (entry.endsWith(".jpg") || entry.endsWith(".png")) {
                            let fullPath = photoDir + "/" + entry
                            let stat = FileIo.stat(fullPath)
                            if (stat.size > 0 && stat.size < 5000000) {
                                let file = FileIo.open(fullPath, mode: 0o0)
                                let buf = Array<Byte>(stat.size, repeat: 0)
                                let _ = FileIo.read(file.fd, buf)
                                FileIo.close(file)
                                photoData = buf
                                break
                            }
                        }
                    }
                } catch (_e: Exception) {}
                
                if (photoData.size == 0) {
                    launch {
                        this.toastMessage = "No photo found to upload"
                        this.showToast = true
                        this.isUploadingPhoto = false
                    }
                    return
                }
                
                let msgService = getRealMessageService()
                let success = msgService.editChannelPhoto(peerId, photoData)
                let msg = if (success) { "Group photo updated" } else { "Failed to update photo" }
                launch {
                    this.toastMessage = msg
                    this.showToast = true
                    this.isUploadingPhoto = false
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[GroupDetailsPage] P6-6: Upload photo error: ${e}")
                launch {
                    this.toastMessage = "Upload error"
                    this.showToast = true
                    this.isUploadingPhoto = false
                }
            }
        }
    }
    
    private func doLeave(): Unit {
        let peerType = this.groupType
        let peerId = getSelectedChatId()
        spawn {
            try {
                let msgService = getRealMessageService()
                let ok = msgService.leaveChannel(peerId)
                let msg = if (ok) { "Left successfully" } else { "Failed to leave" }
                launch {
                    this.toastMessage = msg
                    this.showToast = true
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[GroupDetailsPage] Leave failed: ${e}")
            }
        }
    }

    private func getAboutDisplay(): String {
        if (this.aboutText.size > 0) { return this.aboutText }
        return "No description yet. Tap Edit to add one."
    }

    @Builder private func editNameDialog(): Unit {
        Column {
            Column {
                Text("Edit Group Name")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .margin(bottom: 16)
                TextInput(text: this.editNameText)
                    .width(100.percent)
                    .height(40)
                    .backgroundColor(0xF0F0F0)
                    .borderRadius(8)
                    .padding(left: 12, right: 12)
                    .onChange({ value: String => this.editNameText = value })
                Row {
                    Text("Cancel")
                        .fontSize(17)
                        .fontColor(0x0088CC)
                        .layoutWeight(1)
                        .textAlign(TextAlign.Center)
                        .onClick({ evt => this.showEditName = false })
                    Text("Save")
                        .fontSize(17)
                        .fontColor(0x0088CC)
                        .fontWeight(FontWeight.Bold)
                        .layoutWeight(1)
                        .textAlign(TextAlign.Center)
                        .onClick({ evt => this.saveGroupName() })
                }
                .width(100.percent)
                .margin(top: 16)
            }
            .width(80.percent)
            .padding(20)
            .backgroundColor(0xFFFFFF)
            .borderRadius(14)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0x66000000)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .onClick({ evt => this.showEditName = false })
    }

    @Builder private func editAboutDialog(): Unit {
        Column {
            Column {
                Text("Edit Description")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .margin(bottom: 16)
                TextArea(text: this.editAboutText)
                    .width(100.percent)
                    .height(120)
                    .backgroundColor(0xF0F0F0)
                    .borderRadius(8)
                    .padding(left: 12, right: 12)
                    .onChange({ value: String => this.editAboutText = value })
                Row {
                    Text("Cancel")
                        .fontSize(17)
                        .fontColor(0x0088CC)
                        .layoutWeight(1)
                        .textAlign(TextAlign.Center)
                        .onClick({ evt => this.showEditAbout = false })
                    Text("Save")
                        .fontSize(17)
                        .fontColor(0x0088CC)
                        .fontWeight(FontWeight.Bold)
                        .layoutWeight(1)
                        .textAlign(TextAlign.Center)
                        .onClick({ evt => this.saveGroupAbout() })
                }
                .width(100.percent)
                .margin(top: 16)
            }
            .width(80.percent)
            .padding(20)
            .backgroundColor(0xFFFFFF)
            .borderRadius(14)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0x66000000)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .onClick({ evt => this.showEditAbout = false })
    }

    private func getLeaveLabel(): String {
        if (this.groupType == "channel") { return "Leave Channel" }
        return "Leave Group"
    }

    @Builder private func menuRow(title: String, subtitle: String, hasChevron: Bool): Unit {
        Row {
            Text(title)
                .fontSize(16)
                .fontColor(0x000000)
                .layoutWeight(1)
            if (hasChevron) {
                Text(">")
                    .fontSize(16)
                    .fontColor(0xCCCCCC)
            }
        }
        .width(100.percent)
        .height(52)
        .padding(left: 16, right: 16)
        .alignItems(VerticalAlign.Center)
        .onClick({ evt =>
            this.handleMenuTap(title)
        })
    }

    private func handleMenuTap(title: String): Unit {
        if (title == "Members") {
            this.pageStack.pushPathByName("GroupMembersPage", "")
        } else if (title == "Administrators") {
            this.pageStack.pushPathByName("AdminManagePage", "")
        } else if (title == "Invite Links") {
            this.pageStack.pushPathByName("InviteLinkPage", "")
        } else if (title == "Shared Media") {
            this.pageStack.pushPathByName("SharedMediaPage", "")
        }
    }
}
