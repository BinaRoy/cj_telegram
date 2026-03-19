package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import std.collection.HashMap
import std.sync.*
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.components.{ContactsPeerComponent, PeersNearbyIconComponent}

/**
 * 联系人列表页面（iOS Telegram 风格）
 * 
 * 对应 iOS TelegramUI ContactListController
 * iOS 文件参考:
 * - submodules/TelegramUI/Sources/ContactList/ContactListController.swift
 * - submodules/TelegramUI/Sources/ContactList/ContactListNode.swift
 * 
 * 功能:
 * - iOS 风格标题栏: "Sort" (左) / "Contacts" (中) / "+" (右)
 * - 搜索框
 * - "Invite Friends" 快捷入口
 * - 联系人列表: 头像 + 名字 + last seen 时间
 * - 排序切换: 按名字 / 按最后上线时间
 * - 添加联系人后自动刷新
 * - 点击联系人进入聊天
 */
@Component
public class ContactListPage {
    // 原始联系人数据
    @State var contacts: ArrayList<ContactDisplayData> = ArrayList<ContactDisplayData>()
    // 显示列表（搜索过滤+排序后的结果，使用 ContactEntry 包装以实现 ToString → ForEach 正确 keying）
    @State var displayContacts: ArrayList<ContactEntry> = ArrayList<ContactEntry>()
    // 按名字排序时的分组（A-Z 索引分区）
    @State var displaySections: ArrayList<ContactSection> = ArrayList<ContactSection>()
    // 扁平化的显示项（分区头+联系人，用于 ByName 模式的单 ForEach）
    @State var displayItems: ArrayList<ContactListDisplayItem> = ArrayList<ContactListDisplayItem>()
    
    // 长按上下文菜单
    @State var showContextMenu: Bool = false
    @State var contextMenuUserId: Int64 = 0
    @State var contextMenuAccessHash: Int64 = 0
    @State var contextMenuDisplayName: String = ""
    
    // 搜索
    @State var searchText: String = ""
    @State var isSearching: Bool = false
    
    // 加载状态
    @State var isLoading: Bool = false
    @State var errorText: String = ""
    
    // 排序模式: 0=按名字, 1=按最后上线
    @State var sortMode: Int32 = 0
    // 排序弹窗
    @State var showSortSheet: Bool = false
    
    // 头像版本计数器：photoReadyCallback 触发时递增，驱动 UI 刷新
    @State var avatarVersion: Int64 = 0
    
    // 导航栈
    @Consume var pageStack: NavPathStack
    
    // 同步循环控制标志
    var _syncActive: Bool = false
    var _photoCallbackRegistered: Bool = false
    
    protected override func aboutToAppear(): Unit {
        this.registerPhotoCallback()
        this.loadContacts()
        this.startRefreshSync()
    }
    
    func registerPhotoCallback() {
        if (this._photoCallbackRegistered) { return }
        this._photoCallbackRegistered = true
        getUserPhotoService().addPhotoReadyCallback({ userId: Int64, _dataUrl: String =>
            var relevant = false
            for (c in this.contacts) {
                if (c.userId == userId) { relevant = true; break }
            }
            if (relevant) {
                launch { this.avatarVersion = this.avatarVersion + 1 }
            }
        })
    }
    
    /**
     * 从 MTProto 加载联系人列表
     */
    func loadContacts() {
        this.isLoading = true
        this.errorText = ""
        spawn {
            try {
                let service = getRealContactService()
                let contactList = service.getContacts()
                let userIds = ArrayList<Int64>()
                for (c in contactList) {
                    if (c.userId > 0) { userIds.add(c.userId) }
                }
                if (!userIds.isEmpty()) {
                    getUserPhotoService().requestFullPhotosForUsers(userIds)
                }
                launch {
                    this.contacts = contactList
                    this.applyFilterAndSort()
                    this.isLoading = false
                    Hilog.info(0, "CjTelegram", "[ContactListPage] Loaded ${contactList.size} contacts")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ContactListPage] Load failed: ${e}")
                launch {
                    this.errorText = "Failed to load contacts"
                    this.isLoading = false
                }
            }
        }
    }
    
    /**
     * 应用搜索过滤和排序
     * 结果包装为 ContactEntry（实现 ToString）以确保 ForEach 正确 keying
     */
    func applyFilterAndSort() {
        var filtered = this.contacts
        
        // 搜索过滤
        if (!this.searchText.isEmpty()) {
            let query = this.searchText
            let result = ArrayList<ContactDisplayData>()
            for (c in this.contacts) {
                let name = c.getDisplayName()
                if (containsIgnoreCase(name, query) || containsIgnoreCase(c.username, query) || c.phone.contains(query)) {
                    result.add(c)
                }
            }
            filtered = result
        }
        
        // 排序
        let sortedMode = if (this.sortMode == 0) { ContactSortMode.ByName } else { ContactSortMode.ByLastSeen }
        let sorted = sortContacts(filtered, sortedMode)
        
        if (this.sortMode == 0) {
            // 按名字：使用 A-Z 分组
            this.displaySections = buildContactsGroupedBySection(filtered)
            this.displayItems = flattenContactSections(this.displaySections)
            this.displayContacts = ArrayList<ContactEntry>()
        } else {
            // 按最后上线：扁平列表
            this.displaySections = ArrayList<ContactSection>()
            this.displayItems = ArrayList<ContactListDisplayItem>()
            let entries = ArrayList<ContactEntry>()
            for (c in sorted) {
                entries.add(ContactEntry(c))
            }
            this.displayContacts = entries
        }
    }
    
    /**
     * 轮询刷新循环：检测 AddContactPage 添加联系人后的刷新信号
     * 每 1 秒检查一次全局 _contactsNeedRefresh 标记
     */
    @Builder
    func buildContactRow(c: ContactDisplayData) {
        ListItem {
            Column {
                ContactsPeerComponent(
                    contact: c,
                    onClick: { =>
                        setSelectedChat(c.userId, c.getDisplayName(), "user")
                        this.pageStack.pushPathByName("ChatRoomPage", c.getDisplayName())
                    },
                    onLongPress: { =>
                        this.contextMenuUserId = c.userId
                        this.contextMenuAccessHash = c.accessHash
                        this.contextMenuDisplayName = c.getDisplayName()
                        this.showContextMenu = true
                    }
                )
            }
        }
    }
    
    var _touchDownTime: Int64 = 0
    
    func startRefreshSync() {
        if (this._syncActive) { return }
        this._syncActive = true
        spawn {
            Hilog.info(0, "CjTelegram", "[ContactListPage] Refresh sync loop started")
            while (this._syncActive) {
                if (checkAndClearContactsRefresh()) {
                    Hilog.info(0, "CjTelegram", "[ContactListPage] Refresh signal detected, reloading contacts")
                    try {
                        let service = getRealContactService()
                        let contactList = service.getContacts()
                        launch {
                            this.contacts = contactList
                            this.applyFilterAndSort()
                            Hilog.info(0, "CjTelegram", "[ContactListPage] Refreshed contacts")
                        }
                    } catch (e: Exception) {
                        Hilog.info(0, "CjTelegram", "[ContactListPage] Refresh failed: ${e}")
                    }
                }
                sleep(Duration.second)
            }
        }
    }
    
    public func build() {
        Column {
            // ==================== iOS 风格导航栏 ====================
            Row {
                // 左侧: Sort 按钮
                Text("Sort")
                    .fontSize(17)
                    .fontColor(0x317AFF)
                    .onClick({ evt =>
                        this.showSortSheet = true
                    })
                
                Blank()
                    .layoutWeight(1)
                
                // 中间: Contacts 标题
                Text("Contacts")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0x000000)
                
                Blank()
                    .layoutWeight(1)
                
                // 右侧: + 添加按钮
                Text("+")
                    .fontSize(28)
                    .fontColor(0x317AFF)
                    .fontWeight(FontWeight.Regular)
                    .onClick({ evt =>
                        this.pageStack.pushPathByName("AddContactPage", "")
                    })
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .backgroundColor(0xF7F7F7)
            .alignItems(VerticalAlign.Center)
            
            // 分隔线
            Divider()
                .color(0xE5E5EA)
                .strokeWidth(0.5)
            
            // ==================== 搜索栏 ====================
            Row {
                Row {
                    Text("🔍")
                        .fontSize(14)
                        .fontColor(0x8E8E93)
                        .margin(right: 6)
                    
                    TextInput(placeholder: "Search")
                        .layoutWeight(1)
                        .height(36)
                        .backgroundColor(0x00000000)
                        .fontSize(16)
                        .onChange({ value: String =>
                            this.searchText = value
                            this.applyFilterAndSort()
                        })
                }
                .width(100.percent)
                .height(36)
                .backgroundColor(0xE9E9EB)
                .borderRadius(10)
                .padding(left: 10, right: 10)
                .alignItems(VerticalAlign.Center)
            }
            .width(100.percent)
            .padding(left: 16, right: 16, top: 8, bottom: 8)
            .backgroundColor(0xF7F7F7)
            
            // ==================== 联系人列表 ====================
            if (this.isLoading) {
                // 加载中
                Column {
                    LoadingProgress()
                        .width(32)
                        .height(32)
                        .color(0x317AFF)
                    Text("Loading contacts...")
                        .fontSize(14)
                        .fontColor(0x999999)
                        .margin(top: 8)
                }
                .width(100.percent)
                .layoutWeight(1)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
            } else if (this.errorText.size > 0) {
                // 错误状态
                Column {
                    Text(this.errorText)
                        .fontSize(16)
                        .fontColor(0xFF3B30)
                    Text("Tap to retry")
                        .fontSize(14)
                        .fontColor(0x317AFF)
                        .margin(top: 8)
                        .onClick({ evt =>
                            this.loadContacts()
                        })
                }
                .width(100.percent)
                .layoutWeight(1)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
            } else {
                List {
                    // "附近的人" 入口
                    ListItem {
                        Row {
                            Column {
                                PeersNearbyIconComponent(
                                    lat: 0.0,
                                    lng: 0.0,
                                    size: 40,
                                    onClick: { =>
                                        this.pageStack.pushPathByName("PeersNearbyPage", "")
                                    }
                                )
                            }
                            .width(40)
                            .height(40)
                            .margin(right: 14)
                            Text("People Nearby")
                                .fontSize(17)
                                .fontColor(0x317AFF)
                                .layoutWeight(1)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("PeersNearbyPage", "")
                        })
                    }
                    // "Invite Friends" 入口
                    ListItem {
                        Row {
                            Row {
                                Text("👤+")
                                    .fontSize(16)
                                    .fontColor(0x317AFF)
                            }
                            .width(40)
                            .height(40)
                            .borderRadius(20)
                            .backgroundColor(0xF0F8FF)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(VerticalAlign.Center)
                            .margin(right: 14)
                            
                            Text("Invite Friends")
                                .fontSize(17)
                                .fontColor(0x317AFF)
                                .layoutWeight(1)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            Hilog.info(0, "CjTelegram", "[ContactListPage] Invite contacts tapped")
                        })
                    }
                    
                    // 联系人列表项
                    if (this.sortMode == 0 && this.displayItems.isEmpty() && !this.searchText.isEmpty()) {
                        ListItem {
                            Column {
                                Text("No results for '${this.searchText}'")
                                    .fontSize(15)
                                    .fontColor(0x999999)
                                    .margin(top: 40)
                            }
                            .width(100.percent)
                            .alignItems(HorizontalAlign.Center)
                        }
                    }
                    if (this.sortMode == 1 && this.displayContacts.isEmpty() && !this.searchText.isEmpty()) {
                        ListItem {
                            Column {
                                Text("No results for '${this.searchText}'")
                                    .fontSize(15)
                                    .fontColor(0x999999)
                                    .margin(top: 40)
                            }
                            .width(100.percent)
                            .alignItems(HorizontalAlign.Center)
                        }
                    }
                    
                    // 按名字：A-Z 分组（displayItems = section headers + contacts）
                    if (this.sortMode == 0) {
                        ForEach(this.displayItems, { item: ContactListDisplayItem, _idx: Int64 =>
                            if (item.isSection) {
                                ListItem {
                                    Text(item.sectionLetter)
                                        .fontSize(13)
                                        .fontColor(0x8E8E93)
                                        .fontWeight(FontWeight.Medium)
                                        .width(100.percent)
                                        .height(28)
                                        .padding(left: 16, top: 4)
                                        .backgroundColor(0xF2F2F7)
                                }
                            } else {
                                if (item.contact.isSome()) {
                                    this.buildContactRow(item.contact.getOrThrow())
                                } else {
                                    ListItem { Blank().width(1).height(1) }
                                }
                            }
                        })
                    }
                    
                    // 按最后上线：扁平列表
                    if (this.sortMode == 1) {
                        ForEach(this.displayContacts, { entry: ContactEntry, _index: Int64 =>
                            this.buildContactRow(entry.contact)
                        })
                    }
                }
                .width(100.percent)
                .layoutWeight(1)
                .backgroundColor(0xFFFFFF)
                .divider(ListDividerOptions(strokeWidth: 0.5, color: 0xE5E5EA, startMargin: 70, endMargin: 0))
            }
            
            // ==================== 长按上下文菜单 ====================
            if (this.showContextMenu) {
                Column {
                    Column {}
                        .width(100.percent)
                        .layoutWeight(1)
                        .backgroundColor(0x66000000)
                        .onClick({ evt =>
                            this.showContextMenu = false
                        })
                    Column {
                        Text("Message")
                            .fontSize(17)
                            .fontColor(0x000000)
                            .width(100.percent)
                            .height(52)
                            .padding(left: 16)
                            .textAlign(TextAlign.Start)
                            .onClick({ evt =>
                                setSelectedChat(this.contextMenuUserId, this.contextMenuDisplayName, "user")
                                this.pageStack.pushPathByName("ChatRoomPage", this.contextMenuDisplayName)
                                this.showContextMenu = false
                            })
                        Divider().color(0xE5E5EA).strokeWidth(0.5)
                        Text("Call")
                            .fontSize(17)
                            .fontColor(0x000000)
                            .width(100.percent)
                            .height(52)
                            .padding(left: 16)
                            .textAlign(TextAlign.Start)
                            .onClick({ evt =>
                                setSelectedChat(this.contextMenuUserId, this.contextMenuDisplayName, "user")
                                let _ = getCallService().requestCall(this.contextMenuUserId, this.contextMenuAccessHash, this.contextMenuDisplayName, false)
                                this.pageStack.pushPathByName("CallScreen", "outgoing")
                                this.showContextMenu = false
                            })
                        Divider().color(0xE5E5EA).strokeWidth(0.5)
                        Text("Video Call")
                            .fontSize(17)
                            .fontColor(0x000000)
                            .width(100.percent)
                            .height(52)
                            .padding(left: 16)
                            .textAlign(TextAlign.Start)
                            .onClick({ evt =>
                                setSelectedChat(this.contextMenuUserId, this.contextMenuDisplayName, "user")
                                let _ = getCallService().requestCall(this.contextMenuUserId, this.contextMenuAccessHash, this.contextMenuDisplayName, true)
                                this.pageStack.pushPathByName("VideoCallScreen", "outgoing")
                                this.showContextMenu = false
                            })
                        Divider().color(0xE5E5EA).strokeWidth(0.5)
                        Text("Info")
                            .fontSize(17)
                            .fontColor(0x000000)
                            .width(100.percent)
                            .height(52)
                            .padding(left: 16)
                            .textAlign(TextAlign.Start)
                            .onClick({ evt =>
                                setSelectedChat(this.contextMenuUserId, this.contextMenuDisplayName, "user")
                                this.pageStack.pushPathByName("UserProfilePage", "")
                                this.showContextMenu = false
                            })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(topLeft: 14, topRight: 14)
                }
                .width(100.percent)
                .height(100.percent)
                .position(x: 0, y: 0)
            }
            
            // ==================== 排序弹窗 ====================
            if (this.showSortSheet) {
                Column {
                    // 半透明遮罩
                    Column { }
                        .width(100.percent)
                        .layoutWeight(1)
                        .backgroundColor(0x66000000)
                        .onClick({ evt =>
                            this.showSortSheet = false
                        })
                    
                    // 排序选项面板
                    Column {
                        // 标题
                        Text("Sort Contacts By")
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                            .margin(top: 16, bottom: 8)
                        
                        Divider().color(0xE5E5EA).strokeWidth(0.5)
                        
                        // 按名字排序
                        Row {
                            Text("Name")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            if (this.sortMode == 0) {
                                Text("✓")
                                    .fontSize(17)
                                    .fontColor(0x317AFF)
                                    .fontWeight(FontWeight.Bold)
                            }
                        }
                        .width(100.percent)
                        .height(52)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.sortMode = 0
                            this.applyFilterAndSort()
                            this.showSortSheet = false
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(0.5).margin(left: 16)
                        
                        // 按最后上线排序
                        Row {
                            Text("Last Seen")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            if (this.sortMode == 1) {
                                Text("✓")
                                    .fontSize(17)
                                    .fontColor(0x317AFF)
                                    .fontWeight(FontWeight.Bold)
                            }
                        }
                        .width(100.percent)
                        .height(52)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.sortMode = 1
                            this.applyFilterAndSort()
                            this.showSortSheet = false
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(0.5)
                        
                        // 取消按钮
                        Column {
                            Button("Cancel")
                                .width(100.percent)
                                .height(52)
                                .fontSize(17)
                                .fontWeight(FontWeight.Bold)
                                .fontColor(0x317AFF)
                                .backgroundColor(0xFFFFFF)
                                .borderRadius(14)
                                .onClick({ evt =>
                                    this.showSortSheet = false
                                })
                        }
                        .padding(left: 8, right: 8, top: 8, bottom: 34)
                        .backgroundColor(0xF2F2F7)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(topLeft: 14, topRight: 14)
                }
                .width(100.percent)
                .height(100.percent)
                .position(x: 0, y: 0)
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xFFFFFF)
    }
}

/**
 * 根据 userId 生成一致的头像颜色（iOS Telegram 风格）
 */
func getAvatarColor(userId: Int64): UInt32 {
    let colors: Array<UInt32> = [
        0xE91E63,  // Pink
        0x9C27B0,  // Purple
        0x3F51B5,  // Indigo
        0x03A9F4,  // Light Blue
        0x009688,  // Teal
        0x4CAF50,  // Green
        0xFF9800,  // Orange
        0xFF5722   // Deep Orange
    ]
    let index = Int64(userId % 8)
    if (index < 0) {
        return colors[Int64(-index)]
    }
    return colors[index]
}

/**
 * 大小写无关的 Unicode 子串搜索
 * 
 * 参考 Telegram-iOS: localizedCaseInsensitiveContains
 * 参考 TelegramHarmony: name.toLowerCase().includes(lowerQuery)
 * 
 * 实现: 基于 Rune (Unicode 码点) 的逐字符比较
 * - ASCII 大小写 (A-Z / a-z) 不敏感
 * - 中文/其他 Unicode 字符精确匹配
 * - 注意: String.size 返回 UTF-8 字节数，不是字符数，
 *   所以必须用 toRuneArray() 做字符级比较
 */
func containsIgnoreCase(text: String, query: String): Bool {
    if (query.isEmpty()) { return true }
    
    // 使用 Rune 数组（Unicode 码点），避免 String.size 字节数与字符数不一致
    let textRunes = text.toRuneArray()
    let queryRunes = query.toRuneArray()
    
    if (queryRunes.size > textRunes.size) { return false }
    if (queryRunes.size == 0) { return true }
    
    var i: Int64 = 0
    while (i <= textRunes.size - queryRunes.size) {
        var matched = true
        var j: Int64 = 0
        while (j < queryRunes.size) {
            let a = Int64(UInt32(textRunes[i + j]))
            let b = Int64(UInt32(queryRunes[j]))
            // ASCII 大小写转换 (A=65..Z=90 → a=97..z=122)
            let aLower = if (a >= 65 && a <= 90) { a + 32 } else { a }
            let bLower = if (b >= 65 && b <= 90) { b + 32 } else { b }
            if (aLower != bLower) {
                matched = false
                break
            }
            j = j + 1
        }
        if (matched) { return true }
        i = i + 1
    }
    return false
}
