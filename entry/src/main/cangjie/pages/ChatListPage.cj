package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import std.sync.*
import ohos_app_cangjie_entry.models.Chat
import ohos_app_cangjie_entry.models.ChatEntry
import ohos_app_cangjie_entry.viewmodels.*
import ohos_app_cangjie_entry.components.ChatListItem
import ohos_app_cangjie_entry.components.ChatListSearchRecentPeersComponent
import ohos_app_cangjie_entry.components.ChatListSearchItemHeaderComponent
import ohos_app_cangjie_entry.components.HorizontalPeerComponent
import ohos_app_cangjie_entry.components.ItemListPeerActionComponent
import ohos_app_cangjie_entry.services.*

/**
 * 聊天列表页面（Phase E 增强版）
 * 
 * 参照 TelegramHarmony ChatListPage.ets：
 * - 下拉刷新（Refresh 组件）
 * - 滑动操作（ListItem.swipeAction: 静音/置顶/删除）
 * - 长按菜单（ActionSheet: 置顶/静音/标记已读/删除）
 * - 改进的空状态
 * - ViewModel 负责服务器通信，Page 通过 sync 循环拉取数据
 */
@Component
public class ChatListPage {
    // ViewModel（负责服务器通信和数据管理）
    @State var viewModel: ChatListViewModel = ChatListViewModel()
    
    // 本地显示列表：ChatEntry 实现 ToString
    @State var displayList: ArrayList<ChatEntry> = ArrayList<ChatEntry>()
    
    // 本地加载状态
    @State var isPageLoading: Bool = true
    
    // 搜索关键词
    @State var searchKeyword: String = ""
    
    // 是否显示搜索框
    @State var showSearch: Bool = false
    
    // Compose 菜单状态 (iOS-style: New Message/Group/Channel/Secret Chat/Contact)
    @State var showComposeMenu: Bool = false
    
    // 长按菜单状态
    @State var showActionSheet: Bool = false
    @State var selectedChatId: Int64 = 0
    @State var selectedChatName: String = ""
    @State var selectedChatPeerType: String = ""
    @State var selectedChatPinned: Bool = false
    @State var selectedChatMuted: Bool = false
    
    // 从父组件消费导航栈
    @Consume var pageStack: NavPathStack
    
    // 同步循环控制标志
    var _syncActive: Bool = false
    
    /**
     * 页面初始化
     */
    protected override func aboutToAppear(): Unit {
        registerChatListVM(this.viewModel)
        if (this.viewModel.chatList.isEmpty()) {
            this.viewModel.loadRealDialogs()
        }
        this.startDisplaySync()
        
        // 初始化 CallService 并注册 updateCallback
        // 这样才能在主页面就接收到来电推送
        let _ = getCallService()
    }
    
    /**
     * 同步循环：每秒将 ViewModel.chatList → ArrayList<ChatEntry> → @State displayList
     */
    func startDisplaySync() {
        if (this._syncActive) { return }
        this._syncActive = true
        spawn {
            Hilog.info(0, "CjTelegram", "[ChatListPage] Display sync loop started")
            while (this._syncActive) {
                let srcList = if (this.viewModel.searchKeyword.size > 0 && this.viewModel.globalSearchResults.size > 0) {
                    this.viewModel.globalSearchResults
                } else {
                    this.viewModel.getFilteredChats()
                }
                let entries = ArrayList<ChatEntry>()
                for (c in srcList) {
                    entries.add(ChatEntry(c))
                }
                let loading = this.viewModel.isLoading || this.viewModel.isSearching
                launch {
                    this.displayList = entries
                    this.isPageLoading = loading
                }
                sleep(Duration.second)
            }
        }
    }
    
    public func build() {
        Column {
            // 1. 标题栏 (iOS-style: Edit ... Chats ... Compose)
            Row {
                Text("Edit")
                    .fontSize(17)
                    .fontColor(0x317AFF)
                    .onClick({ evt =>
                        this.pageStack.pushPathByName("ChatFoldersPage", "")
                    })
                
                Blank()
                    .layoutWeight(1)
                
                Text("Chats")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0x000000)
                
                Blank()
                    .layoutWeight(1)
                
                // 搜索按钮
                Text("🔍")
                    .fontSize(18)
                    .margin(right: 12)
                    .onClick({ evt =>
                        this.showSearch = !this.showSearch
                        if (!this.showSearch) {
                            this.searchKeyword = ""
                            this.viewModel.searchKeyword = ""
                            this.viewModel.searchGlobal("")
                        }
                    })
                
                // Compose 按钮 (iOS-style pencil icon)
                Text("✏️")
                    .fontSize(20)
                    .onClick({ evt =>
                        this.showComposeMenu = true
                    })
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .backgroundColor(0xFFFFFF)
            .alignItems(VerticalAlign.Center)
            
            // 2. 文件夹标签（All / Archive）
            Row {
                Text("All")
                    .fontSize(15)
                    .fontWeight(if (this.viewModel.currentFolderId == 0) { FontWeight.Bold } else { FontWeight.Normal })
                    .fontColor(if (this.viewModel.currentFolderId == 0) { 0x317AFF } else { 0x8E8E93 })
                    .padding(left: 16, right: 20, top: 8, bottom: 8)
                    .onClick({ evt =>
                        this.viewModel.setCurrentFolder(0)
                    })
                Text("Archive")
                    .fontSize(15)
                    .fontWeight(if (this.viewModel.currentFolderId == 1) { FontWeight.Bold } else { FontWeight.Normal })
                    .fontColor(if (this.viewModel.currentFolderId == 1) { 0x317AFF } else { 0x8E8E93 })
                    .padding(left: 20, right: 16, top: 8, bottom: 8)
                    .onClick({ evt =>
                        this.viewModel.setCurrentFolder(1)
                    })
            }
            .width(100.percent)
            .backgroundColor(0xFFFFFF)
            .alignItems(VerticalAlign.Center)

            // 2b. iOS ChatListController 过滤标签（All / Unread / Groups / Channels）
            Row {
                Text("All")
                    .fontSize(13)
                    .fontWeight(if (this.viewModel.currentFilterType == "all") { FontWeight.Bold } else { FontWeight.Normal })
                    .fontColor(if (this.viewModel.currentFilterType == "all") { 0x317AFF } else { 0x8E8E93 })
                    .padding(left: 16, right: 12, top: 4, bottom: 4)
                    .onClick({ evt =>
                        this.viewModel.setFilterType("all")
                    })
                Text("Unread")
                    .fontSize(13)
                    .fontWeight(if (this.viewModel.currentFilterType == "unread") { FontWeight.Bold } else { FontWeight.Normal })
                    .fontColor(if (this.viewModel.currentFilterType == "unread") { 0x317AFF } else { 0x8E8E93 })
                    .padding(left: 12, right: 12, top: 4, bottom: 4)
                    .onClick({ evt =>
                        this.viewModel.setFilterType("unread")
                    })
                Text("Groups")
                    .fontSize(13)
                    .fontWeight(if (this.viewModel.currentFilterType == "groups") { FontWeight.Bold } else { FontWeight.Normal })
                    .fontColor(if (this.viewModel.currentFilterType == "groups") { 0x317AFF } else { 0x8E8E93 })
                    .padding(left: 12, right: 12, top: 4, bottom: 4)
                    .onClick({ evt =>
                        this.viewModel.setFilterType("groups")
                    })
                Text("Channels")
                    .fontSize(13)
                    .fontWeight(if (this.viewModel.currentFilterType == "channels") { FontWeight.Bold } else { FontWeight.Normal })
                    .fontColor(if (this.viewModel.currentFilterType == "channels") { 0x317AFF } else { 0x8E8E93 })
                    .padding(left: 12, right: 16, top: 4, bottom: 4)
                    .onClick({ evt =>
                        this.viewModel.setFilterType("channels")
                    })
            }
            .width(100.percent)
            .backgroundColor(0xFFFFFF)
            .alignItems(VerticalAlign.Center)
            
            // 3. 搜索框（条件显示）
            if (this.showSearch) {
                Row {
                    TextInput(placeholder: "搜索聊天...")
                        .width(100.percent)
                        .height(40)
                        .backgroundColor(0xF0F0F0)
                        .borderRadius(20)
                        .padding(left: 16, right: 16)
                        .onChange({ value: String =>
                            this.searchKeyword = value
                            this.viewModel.searchKeyword = value
                            this.viewModel.searchGlobal(value)
                        })
                    
                    Text("取消")
                        .fontSize(16)
                        .fontColor(0x317AFF)
                        .margin(left: 8)
                        .onClick({ evt =>
                            this.showSearch = false
                            this.searchKeyword = ""
                            this.viewModel.searchKeyword = ""
                            this.viewModel.searchGlobal("")
                        })
                }
                .width(100.percent)
                .padding(left: 16, right: 16, bottom: 8)
                .backgroundColor(0xFFFFFF)
            }

            // 3b. 搜索结果分区（搜索时显示）
            if (this.showSearch) {
                Column {
                    // RECENT 分区头 + 最近联系人水平列表
                    Column {
                        ChatListSearchItemHeaderComponent(headerType: ChatListSearchHeaderType.RecentPeers)
                        ChatListSearchRecentPeersComponent()
                    }
                    .width(100.percent)
                    .alignItems(HorizontalAlign.Start)
                    // CONTACTS 分区头 + 水平联系人列表
                    Column {
                        ChatListSearchItemHeaderComponent(headerType: ChatListSearchHeaderType.Contacts)
                        Column {
                            HorizontalPeerComponent(
                                onPeerClick: { peerId: Int64, name: String, ptype: String =>
                                    setSelectedChat(peerId, name, ptype)
                                    setSelectedChatDraft("")
                                    setSelectedChatUsername("")
                                    this.pageStack.pushPathByName("ChatRoomPage", name)
                                }
                            )
                        }
                        .width(100.percent)
                    }
                    .width(100.percent)
                    .alignItems(HorizontalAlign.Start)
                }
                .width(100.percent)
            }
            
            // 4. 加载状态 / 空状态 / 聊天列表（带下拉刷新）
            if (this.isPageLoading) {
                Column {
                    LoadingProgress()
                        .width(32)
                        .height(32)
                        .color(0x317AFF)
                    Text("正在加载对话...")
                        .fontSize(14)
                        .fontColor(0x999999)
                        .margin(top: 8)
                }
                .width(100.percent)
                .layoutWeight(1)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
            } else if (this.displayList.isEmpty()) {
                // Phase E: 改进的空状态
                Column {
                    Text("📭")
                        .fontSize(64)
                        .margin(bottom: 16)
                    
                    Text(if (this.showSearch) { "没有搜索结果" } else { "还没有聊天" })
                        .fontSize(20)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0x000000)
                        .margin(bottom: 8)
                    
                    Text(if (this.showSearch) { "试试其他关键词" } else { "开始和好友聊天吧" })
                        .fontSize(15)
                        .fontColor(0x999999)
                        .textAlign(TextAlign.Center)
                        .margin(bottom: 24)
                    
                    if (!this.showSearch) {
                        Button("开始聊天")
                            .fontSize(17)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(0xFFFFFF)
                            .backgroundColor(0x317AFF)
                            .borderRadius(12)
                            .padding(left: 24, right: 24, top: 12, bottom: 12)
                            .onClick({ evt =>
                                this.pageStack.pushPathByName("ContactListPage", "")
                            })
                    }
                }
                .width(100.percent)
                .layoutWeight(1)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .padding(left: 40, right: 40)
            } else {
                // 聊天列表 + 滑动操作（搜索时显示分区头）
                List {
                    if (this.showSearch && !this.displayList.isEmpty()) {
                        ListItem {
                            ChatListSearchItemHeaderComponent(
                                headerType: if (this.viewModel.searchKeyword.size > 0 && this.viewModel.globalSearchResults.size > 0) {
                                    ChatListSearchHeaderType.GlobalPeers
                                } else {
                                    ChatListSearchHeaderType.LocalPeers
                                }
                            )
                        }
                        .width(100.percent)
                    }
                    ForEach(this.displayList, { entry: ChatEntry, index: Int64 =>
                        ListItem {
                            ChatListItem(
                                chat: entry.chat,
                                isTyping: this.viewModel.isTyping(entry.chat.id) && entry.chat.peerType == "user",
                                onClick: { =>
                                this.viewModel.clearUnreadCount(entry.chat.id)
                                setSelectedChat(entry.chat.id, entry.chat.name, entry.chat.peerType)
                                // Phase Q9: 传递草稿文本到聊天室
                                setSelectedChatDraft(entry.chat.draftText)
                                // Phase P7B-3: 传递频道用户名
                                setSelectedChatUsername(entry.chat.username)
                                this.pageStack.pushPathByName("ChatRoomPage", entry.chat.name)
                            }, onLongPress: { =>
                                this.selectedChatId = entry.chat.id
                                this.selectedChatName = entry.chat.name
                                this.selectedChatPeerType = entry.chat.peerType
                                this.selectedChatPinned = entry.chat.isPinned
                                this.selectedChatMuted = entry.chat.isMuted
                                this.showActionSheet = true
                            })
                        }
                        .swipeAction(
                            end: { =>
                                Row {
                                    // 归档/取消归档（主列表显示归档，归档列表显示取消归档）
                                    if (this.viewModel.currentFolderId == 1) {
                                        Column {
                                            Text("📂")
                                                .fontSize(20)
                                            Text("Unarchive")
                                                .fontSize(11)
                                                .fontColor(0xFFFFFF)
                                                .margin(top: 4)
                                        }
                                        .width(74)
                                        .height(100.percent)
                                        .backgroundColor(0x34C759)
                                        .justifyContent(FlexAlign.Center)
                                        .alignItems(HorizontalAlign.Center)
                                        .onClick({ evt =>
                                            this.viewModel.unarchiveChat(entry.chat.id)
                                        })
                                    } else {
                                        Column {
                                            Text("📁")
                                                .fontSize(20)
                                            Text("Archive")
                                                .fontSize(11)
                                                .fontColor(0xFFFFFF)
                                                .margin(top: 4)
                                        }
                                        .width(74)
                                        .height(100.percent)
                                        .backgroundColor(0x8E8E93)
                                        .justifyContent(FlexAlign.Center)
                                        .alignItems(HorizontalAlign.Center)
                                        .onClick({ evt =>
                                            this.viewModel.archiveChat(entry.chat.id)
                                        })
                                    }
                                    // 静音/取消静音
                                    Column {
                                        Text(if (entry.chat.isMuted) { "🔔" } else { "🔇" })
                                            .fontSize(20)
                                        Text(if (entry.chat.isMuted) { "取消静音" } else { "静音" })
                                            .fontSize(11)
                                            .fontColor(0xFFFFFF)
                                            .margin(top: 4)
                                    }
                                    .width(74)
                                    .height(100.percent)
                                    .backgroundColor(0x8E8E93)
                                    .justifyContent(FlexAlign.Center)
                                    .alignItems(HorizontalAlign.Center)
                                    .onClick({ evt =>
                                        this.viewModel.toggleMuteChat(entry.chat.id)
                                    })
                                    
                                    // 置顶/取消置顶
                                    Column {
                                        Text(if (entry.chat.isPinned) { "📌" } else { "📌" })
                                            .fontSize(20)
                                        Text(if (entry.chat.isPinned) { "取消置顶" } else { "置顶" })
                                            .fontSize(11)
                                            .fontColor(0xFFFFFF)
                                            .margin(top: 4)
                                    }
                                    .width(74)
                                    .height(100.percent)
                                    .backgroundColor(0xFF9500)
                                    .justifyContent(FlexAlign.Center)
                                    .alignItems(HorizontalAlign.Center)
                                    .onClick({ evt =>
                                        this.viewModel.togglePinChat(entry.chat.id)
                                    })
                                    
                                    // 删除
                                    Column {
                                        Text("🗑")
                                            .fontSize(20)
                                        Text("删除")
                                            .fontSize(11)
                                            .fontColor(0xFFFFFF)
                                            .margin(top: 4)
                                    }
                                    .width(74)
                                    .height(100.percent)
                                    .backgroundColor(0xFF3B30)
                                    .justifyContent(FlexAlign.Center)
                                    .alignItems(HorizontalAlign.Center)
                                    .onClick({ evt =>
                                        this.viewModel.deleteChat(entry.chat.id)
                                    })
                                }
                            }
                        )
                    })
                }
                .width(100.percent)
                .layoutWeight(1)
                .backgroundColor(0xFFFFFF)
                .divider(ListDividerOptions(strokeWidth: 1, color: 0xF0F0F0, startMargin: 74, endMargin: 0))
                
                // 主列表底部：归档入口（有归档聊天时显示）
                if (this.viewModel.currentFolderId == 0 && this.viewModel.archiveChatList.size > 0) {
                    Row {
                        Text("📁")
                            .fontSize(20)
                            .margin(right: 12)
                        Text("Archived (${this.viewModel.archiveChatList.size})")
                            .fontSize(16)
                            .fontColor(0x317AFF)
                            .layoutWeight(1)
                        Text("›")
                            .fontSize(20)
                            .fontColor(0xC7C7CC)
                    }
                    .width(100.percent)
                    .padding(left: 16, right: 16, top: 12, bottom: 12)
                    .backgroundColor(0xFFFFFF)
                    .onClick({ evt =>
                        this.viewModel.setCurrentFolder(1)
                    })
                }
            }
            
            // Phase E: 长按操作菜单
            if (this.showActionSheet) {
                Column {
                    // 遮罩
                    Column { }
                        .width(100.percent)
                        .layoutWeight(1)
                        .backgroundColor(0x66000000)
                        .onClick({ evt =>
                            this.showActionSheet = false
                        })
                    
                    // 操作菜单
                    Column {
                        // 聊天名称
                        Row {
                            Text(this.selectedChatName)
                                .fontSize(17)
                                .fontWeight(FontWeight.Medium)
                                .fontColor(0x000000)
                                .margin(left: 16)
                        }
                        .width(100.percent)
                        .height(56)
                        .alignItems(VerticalAlign.Center)
                        
                        Divider()
                            .color(0xE5E5EA)
                            .strokeWidth(1)
                        
                        // 置顶/取消置顶
                        Row {
                            Text(if (this.selectedChatPinned) { "📌 取消置顶" } else { "📌 置顶" })
                                .fontSize(17)
                                .fontColor(0x000000)
                                .margin(left: 16)
                            Blank().layoutWeight(1)
                        }
                        .width(100.percent)
                        .height(56)
                        .onClick({ evt =>
                            this.viewModel.togglePinChat(this.selectedChatId)
                            this.showActionSheet = false
                        })
                        
                        Divider().color(0xF0F0F0).strokeWidth(1).margin(left: 52)
                        
                        // 静音/取消静音
                        Row {
                            Text(if (this.selectedChatMuted) { "🔔 取消静音" } else { "🔇 静音" })
                                .fontSize(17)
                                .fontColor(0x000000)
                                .margin(left: 16)
                            Blank().layoutWeight(1)
                        }
                        .width(100.percent)
                        .height(56)
                        .onClick({ evt =>
                            this.viewModel.toggleMuteChat(this.selectedChatId)
                            this.showActionSheet = false
                        })
                        
                        Divider().color(0xF0F0F0).strokeWidth(1).margin(left: 52)
                        
                        // 标记已读（ItemListPeerActionComponent 调用 ItemListPeerActionService）
                        Column {
                            ItemListPeerActionComponent(
                                icon: "✓",
                                title: "标记已读",
                                color: "accent",
                                onClick: { =>
                                    let _ = getItemListPeerActionService().markAsRead(this.selectedChatPeerType, this.selectedChatId)
                                    this.viewModel.clearUnreadCount(this.selectedChatId)
                                    this.showActionSheet = false
                                }
                            )
                        }
                        .width(100.percent)
                        
                        Divider().color(0xF0F0F0).strokeWidth(1).margin(left: 52)
                        
                        // 归档/取消归档
                        Row {
                            Text(if (this.viewModel.currentFolderId == 1) { "📂 取消归档" } else { "📁 归档" })
                                .fontSize(17)
                                .fontColor(0x000000)
                                .margin(left: 16)
                            Blank().layoutWeight(1)
                        }
                        .width(100.percent)
                        .height(56)
                        .onClick({ evt =>
                            if (this.viewModel.currentFolderId == 1) {
                                this.viewModel.unarchiveChat(this.selectedChatId)
                            } else {
                                this.viewModel.archiveChat(this.selectedChatId)
                            }
                            this.showActionSheet = false
                        })
                        
                        Divider().color(0xF0F0F0).strokeWidth(1).margin(left: 52)
                        
                        // 删除
                        Row {
                            Text("🗑 删除")
                                .fontSize(17)
                                .fontColor(0xFF3B30)
                                .margin(left: 16)
                            Blank().layoutWeight(1)
                        }
                        .width(100.percent)
                        .height(56)
                        .onClick({ evt =>
                            this.viewModel.deleteChat(this.selectedChatId)
                            this.showActionSheet = false
                        })
                        
                        // 取消按钮
                        Column {
                            Button("取消")
                                .width(100.percent)
                                .height(56)
                                .fontSize(17)
                                .fontColor(0x317AFF)
                                .backgroundColor(0xFFFFFF)
                                .borderRadius(14)
                                .onClick({ evt =>
                                    this.showActionSheet = false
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
            // Phase T1: Compose 菜单 (iOS-style action sheet)
            if (this.showComposeMenu) {
                Column {
                    // 遮罩
                    Column { }
                        .width(100.percent)
                        .layoutWeight(1)
                        .backgroundColor(0x66000000)
                        .onClick({ evt =>
                            this.showComposeMenu = false
                        })
                    
                    // 操作菜单
                    Column {
                        // 标题
                        Row {
                            Text("New")
                                .fontSize(17)
                                .fontWeight(FontWeight.Bold)
                                .fontColor(0x000000)
                        }
                        .width(100.percent)
                        .height(50)
                        .justifyContent(FlexAlign.Center)
                        
                        Divider().color(0xE5E5EA).strokeWidth(1)
                        
                        // New Message
                        Row {
                            Text("✉️")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("New Message")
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
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.showComposeMenu = false
                            this.pageStack.pushPathByName("ContactListPage", "")
                        })
                        
                        Divider().color(0xF0F0F0).strokeWidth(1).margin(left: 48)
                        
                        // New Group
                        Row {
                            Text("👥")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("New Group")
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
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.showComposeMenu = false
                            this.pageStack.pushPathByName("CreateGroupPage", "")
                        })
                        
                        Divider().color(0xF0F0F0).strokeWidth(1).margin(left: 48)
                        
                        // New Channel
                        Row {
                            Text("📢")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("New Channel")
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
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.showComposeMenu = false
                            this.pageStack.pushPathByName("CreateChannelPage", "")
                        })
                        
                        Divider().color(0xF0F0F0).strokeWidth(1).margin(left: 48)
                        
                        // New Secret Chat
                        Row {
                            Text("🔒")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("New Secret Chat")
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
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.showComposeMenu = false
                            Hilog.info(0, "CjTelegram", "[ChatListPage] New Secret Chat tapped (not yet implemented)")
                        })
                        
                        Divider().color(0xF0F0F0).strokeWidth(1).margin(left: 48)
                        
                        // New Contact
                        Row {
                            Text("👤")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("New Contact")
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
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.showComposeMenu = false
                            this.pageStack.pushPathByName("AddContactPage", "")
                        })
                        
                        // Cancel 按钮
                        Column {
                            Button("Cancel")
                                .width(100.percent)
                                .height(56)
                                .fontSize(17)
                                .fontColor(0x317AFF)
                                .backgroundColor(0xFFFFFF)
                                .borderRadius(14)
                                .onClick({ evt =>
                                    this.showComposeMenu = false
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
        .backgroundColor(0xF2F2F7)
    }
}
