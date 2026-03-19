package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.*

/**
 * 添加联系人页面（iOS Telegram 风格）
 * 
 * 对应 iOS TelegramUI ContactAddController
 * 
 * 功能:
 * - 通过手机号搜索并添加联系人
 * - 通过用户名搜索并添加联系人
 * - 添加成功后可直接发起聊天
 * - 返回联系人列表时自动刷新
 */
@Component
public class AddContactPage {
    // 搜索模式: 0 = 手机号, 1 = 用户名
    @State var searchMode: Int32 = 0
    
    // 用户名搜索字段
    @State var username: String = ""
    
    // 手机号搜索字段
    @State var phoneNumber: String = ""
    @State var firstName: String = ""
    @State var lastName: String = ""
    
    // 搜索状态
    @State var isSearching: Bool = false
    @State var errorText: String = ""
    @State var hasResult: Bool = false
    @State var resultUserId: Int64 = 0
    @State var resultAccessHash: Int64 = 0
    @State var resultDisplayName: String = ""
    @State var resultUsername: String = ""
    @State var resultPhone: String = ""
    @State var resultInitial: String = ""
    @State var resultFirstName: String = ""
    @State var resultLastName: String = ""
    
    // 添加联系人状态
    @State var isAdding: Bool = false
    @State var addSuccess: Bool = false
    
    @Consume var pageStack: NavPathStack
    
    func searchByUsername() {
        if (this.username.isEmpty()) { return }
        this.isSearching = true
        this.errorText = ""
        this.hasResult = false
        this.addSuccess = false
        let usernameCopy = this.username
        spawn {
            try {
                let service = getRealContactService()
                let result = service.resolveUsername(usernameCopy)
                match (result) {
                    case Some(contact) =>
                        let uid = contact.userId
                        let hash = contact.accessHash
                        let displayName = contact.getDisplayName()
                        let uname = contact.username
                        let phone = contact.phone
                        let initial = contact.getInitial()
                        let fname = contact.firstName
                        let lname = contact.lastName
                        launch {
                            this.resultUserId = uid
                            this.resultAccessHash = hash
                            this.resultDisplayName = displayName
                            this.resultUsername = uname
                            this.resultPhone = phone
                            this.resultInitial = initial
                            this.resultFirstName = fname
                            this.resultLastName = lname
                            this.hasResult = true
                            this.isSearching = false
                        }
                    case None =>
                        launch {
                            this.hasResult = false
                            this.errorText = "User '@${usernameCopy}' not found"
                            this.isSearching = false
                        }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[AddContactPage] Search error: ${e}")
                launch {
                    this.errorText = "Search failed"
                    this.isSearching = false
                }
            }
        }
    }
    
    func searchByPhone() {
        if (this.phoneNumber.isEmpty()) { return }
        if (this.firstName.isEmpty()) {
            this.errorText = "Please enter a first name"
            return
        }
        this.isSearching = true
        this.errorText = ""
        this.hasResult = false
        this.addSuccess = false
        let phoneCopy = this.phoneNumber
        let firstNameCopy = this.firstName
        let lastNameCopy = this.lastName
        spawn {
            try {
                let service = getRealContactService()
                let result = service.importContact(phoneCopy, firstNameCopy, lastNameCopy)
                match (result) {
                    case Some(contact) =>
                        let uid = contact.userId
                        let hash = contact.accessHash
                        let displayName = contact.getDisplayName()
                        let uname = contact.username
                        let phone = contact.phone
                        let initial = contact.getInitial()
                        let fname = contact.firstName
                        let lname = contact.lastName
                        // importContacts 已经将联系人添加到服务端，通知 ContactListPage 刷新
                        setContactsNeedRefresh()
                        Hilog.info(0, "CjTelegram", "[AddContactPage] importContact succeeded, refresh signal sent")
                        launch {
                            this.resultUserId = uid
                            this.resultAccessHash = hash
                            this.resultDisplayName = displayName
                            this.resultUsername = uname
                            this.resultPhone = phone
                            this.resultInitial = initial
                            this.resultFirstName = fname
                            this.resultLastName = lname
                            this.hasResult = true
                            this.isSearching = false
                        }
                    case None =>
                        launch {
                            this.hasResult = false
                            this.errorText = "Phone '${phoneCopy}' is not registered on Telegram"
                            this.isSearching = false
                        }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[AddContactPage] Phone search error: ${e}")
                launch {
                    this.errorText = "Search failed"
                    this.isSearching = false
                }
            }
        }
    }
    
    func doAddContact() {
        this.isAdding = true
        let userIdCopy = this.resultUserId
        let accessHashCopy = this.resultAccessHash
        let firstNameCopy = this.resultFirstName
        let lastNameCopy = this.resultLastName
        let phoneCopy = this.resultPhone
        spawn {
            try {
                let service = getRealContactService()
                let success = service.addContact(userIdCopy, accessHashCopy, firstNameCopy, lastNameCopy, phoneCopy)
                if (success) {
                    // 通知 ContactListPage 刷新列表
                    setContactsNeedRefresh()
                    Hilog.info(0, "CjTelegram", "[AddContactPage] Contact added successfully: ${firstNameCopy} ${lastNameCopy}")
                    launch {
                        this.addSuccess = true
                        this.isAdding = false
                    }
                } else {
                    launch {
                        this.errorText = "Failed to add contact"
                        this.isAdding = false
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[AddContactPage] Add contact error: ${e}")
                launch {
                    this.errorText = "Failed to add contact"
                    this.isAdding = false
                }
            }
        }
    }
    
    public func build() {
        NavDestination() {
            Column {
                // ==================== 模式切换 Segmented Control ====================
                Row {
                    // Phone Number 标签
                    Row {
                        Text("Phone Number")
                            .fontSize(14)
                            .fontColor(if (this.searchMode == 0) { 0xFFFFFF } else { 0x317AFF })
                    }
                    .layoutWeight(1)
                    .height(32)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor(if (this.searchMode == 0) { 0x317AFF } else { 0x00000000 })
                    .borderRadius(7)
                    .onClick({ evt =>
                        this.searchMode = 0
                        this.hasResult = false
                        this.errorText = ""
                        this.addSuccess = false
                    })
                    
                    // Username 标签
                    Row {
                        Text("Username")
                            .fontSize(14)
                            .fontColor(if (this.searchMode == 1) { 0xFFFFFF } else { 0x317AFF })
                    }
                    .layoutWeight(1)
                    .height(32)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor(if (this.searchMode == 1) { 0x317AFF } else { 0x00000000 })
                    .borderRadius(7)
                    .onClick({ evt =>
                        this.searchMode = 1
                        this.hasResult = false
                        this.errorText = ""
                        this.addSuccess = false
                    })
                }
                .width(100.percent)
                .height(36)
                .padding(left: 2, right: 2)
                .margin(left: 16, right: 16, top: 16, bottom: 16)
                .backgroundColor(0xE9E9EB)
                .borderRadius(9)
                
                // ==================== 手机号搜索 ====================
                if (this.searchMode == 0) {
                    Column {
                        Text("Search by Phone Number")
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                            .margin(bottom: 8)
                        
                        TextInput(placeholder: "+1234567890")
                            .width(100.percent)
                            .height(44)
                            .backgroundColor(0xF2F2F7)
                            .borderRadius(10)
                            .padding(left: 14, right: 14)
                            .margin(bottom: 10)
                            .onChange({ value: String =>
                                this.phoneNumber = value
                            })
                        
                        Row {
                            TextInput(placeholder: "First name")
                                .layoutWeight(1)
                                .height(44)
                                .backgroundColor(0xF2F2F7)
                                .borderRadius(10)
                                .padding(left: 14, right: 14)
                                .margin(right: 6)
                                .onChange({ value: String =>
                                    this.firstName = value
                                })
                            
                            TextInput(placeholder: "Last name")
                                .layoutWeight(1)
                                .height(44)
                                .backgroundColor(0xF2F2F7)
                                .borderRadius(10)
                                .padding(left: 14, right: 14)
                                .margin(left: 6)
                                .onChange({ value: String =>
                                    this.lastName = value
                                })
                        }
                        .width(100.percent)
                        .margin(bottom: 16)
                        
                        Button("Search")
                            .width(100.percent)
                            .height(44)
                            .fontSize(17)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(0xFFFFFF)
                            .backgroundColor(if (this.phoneNumber.isEmpty() || this.firstName.isEmpty() || this.isSearching) { 0xC7C7CC } else { 0x317AFF })
                            .borderRadius(10)
                            .onClick({ evt =>
                                this.searchByPhone()
                            })
                    }
                    .width(100.percent)
                    .padding(left: 16, right: 16)
                }
                
                // ==================== 用户名搜索 ====================
                if (this.searchMode == 1) {
                    Column {
                        Text("Search by Username")
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                            .margin(bottom: 8)
                        
                        Row {
                            Text("@")
                                .fontSize(18)
                                .fontColor(0x8E8E93)
                                .margin(right: 6)
                            
                            TextInput(placeholder: "username")
                                .layoutWeight(1)
                                .height(44)
                                .backgroundColor(0xF2F2F7)
                                .borderRadius(10)
                                .padding(left: 14, right: 14)
                                .onChange({ value: String =>
                                    this.username = value
                                })
                            
                            Button("Search")
                                .width(80)
                                .height(44)
                                .fontSize(15)
                                .fontColor(0xFFFFFF)
                                .backgroundColor(if (this.username.isEmpty() || this.isSearching) { 0xC7C7CC } else { 0x317AFF })
                                .borderRadius(10)
                                .margin(left: 10)
                                .onClick({ evt =>
                                    this.searchByUsername()
                                })
                        }
                        .width(100.percent)
                        .alignItems(VerticalAlign.Center)
                    }
                    .width(100.percent)
                    .padding(left: 16, right: 16)
                }
                
                // ==================== 搜索状态 ====================
                if (this.isSearching) {
                    Row {
                        LoadingProgress()
                            .width(20)
                            .height(20)
                            .color(0x317AFF)
                        Text("Searching...")
                            .fontSize(15)
                            .fontColor(0x8E8E93)
                            .margin(left: 8)
                    }
                    .margin(top: 24)
                    .justifyContent(FlexAlign.Center)
                }
                
                if (this.errorText.size > 0 && !this.isSearching) {
                    Text(this.errorText)
                        .fontSize(15)
                        .fontColor(0xFF3B30)
                        .margin(top: 24)
                        .padding(left: 16, right: 16)
                        .textAlign(TextAlign.Center)
                }
                
                // ==================== 搜索结果卡片 ====================
                if (this.hasResult) {
                    Column {
                        // 用户信息卡片
                        Row {
                            // 头像
                            Row {
                                Text(this.resultInitial)
                                    .fontSize(22)
                                    .fontWeight(FontWeight.Medium)
                                    .fontColor(0xFFFFFF)
                            }
                            .width(56)
                            .height(56)
                            .borderRadius(28)
                            .backgroundColor(0x317AFF)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(VerticalAlign.Center)
                            .margin(right: 16)
                            
                            Column {
                                Text(this.resultDisplayName)
                                    .fontSize(17)
                                    .fontColor(0x000000)
                                    .fontWeight(FontWeight.Medium)
                                
                                if (this.resultUsername.size > 0) {
                                    Text("@${this.resultUsername}")
                                        .fontSize(14)
                                        .fontColor(0x8E8E93)
                                        .margin(top: 2)
                                }
                                
                                if (this.resultPhone.size > 0) {
                                    Text(this.resultPhone)
                                        .fontSize(14)
                                        .fontColor(0x8E8E93)
                                        .margin(top: 2)
                                }
                            }
                            .layoutWeight(1)
                            .alignItems(HorizontalAlign.Start)
                        }
                        .width(100.percent)
                        .alignItems(VerticalAlign.Center)
                        
                        // 操作按钮
                        Row {
                            if (!this.addSuccess) {
                                Button(if (this.isAdding) { "Adding..." } else { "Add Contact" })
                                    .layoutWeight(1)
                                    .height(44)
                                    .fontSize(15)
                                    .fontWeight(FontWeight.Medium)
                                    .fontColor(0xFFFFFF)
                                    .backgroundColor(if (this.isAdding) { 0xC7C7CC } else { 0x34C759 })
                                    .borderRadius(10)
                                    .margin(right: 8)
                                    .onClick({ evt =>
                                        if (!this.isAdding) {
                                            this.doAddContact()
                                        }
                                    })
                            }
                            
                            if (this.addSuccess) {
                                Row {
                                    Text("✓")
                                        .fontSize(16)
                                        .fontColor(0x34C759)
                                        .fontWeight(FontWeight.Bold)
                                        .margin(right: 4)
                                    Text("Added!")
                                        .fontSize(15)
                                        .fontColor(0x34C759)
                                        .fontWeight(FontWeight.Medium)
                                }
                                .layoutWeight(1)
                                .height(44)
                                .justifyContent(FlexAlign.Center)
                                .alignItems(VerticalAlign.Center)
                                .margin(right: 8)
                            }
                            
                            Button("Send Message")
                                .layoutWeight(1)
                                .height(44)
                                .fontSize(15)
                                .fontWeight(FontWeight.Medium)
                                .fontColor(0xFFFFFF)
                                .backgroundColor(0x317AFF)
                                .borderRadius(10)
                                .onClick({ evt =>
                                    setSelectedChat(this.resultUserId, this.resultDisplayName, "user")
                                    this.pageStack.pushPathByName("ChatRoomPage", this.resultDisplayName)
                                })
                        }
                        .width(100.percent)
                        .margin(top: 20)
                    }
                    .width(100.percent)
                    .padding(left: 16, right: 16, top: 24, bottom: 24)
                    .margin(top: 16, left: 16, right: 16)
                    .backgroundColor(0xF9F9F9)
                    .borderRadius(14)
                }
                
                // 占位空间
                Blank().layoutWeight(1)
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)
        }
        .title("Add Contact")
    }
}
