package ohos_app_cangjie_entry.viewmodels

import kit.ArkUI.*
import kit.PerformanceAnalysisKit.Hilog
import ohos.arkui.state_macro_manage.*
import std.collection.*
import std.sync.*
import ohos_app_cangjie_entry.models.Chat
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.core.storage.getAuthStorage
import ohos_app_cangjie_entry.core.mtproto.*
// 全局引用，用于跨页面更新聊天列表（ChatRoomPage 返回时更新 lastMessage 和 unreadCount）
private var _chatListVMRef: Option<ChatListViewModel> = None

public func registerChatListVM(vm: ChatListViewModel) {
    _chatListVMRef = Some(vm)
}

public func getChatListVM(): Option<ChatListViewModel> {
    return _chatListVMRef
}

/**
 * 聊天列表 ViewModel
 * 
 * Phase 7: 连接 RealChatListService，从 MTProto 获取真实对话列表
 * 
 * 功能:
 * - 管理聊天列表数据（增删改查）
 * - 搜索过滤
 * - 未读角标更新
 * - 通过 RealChatListService 获取真实数据
 */
@Observed
public class ChatListViewModel {
    // 聊天列表（使用 ArrayList 支持动态增删）
    @Publish public var chatList: ArrayList<Chat> = ArrayList<Chat>()
    
    // 归档聊天列表（folder 1）
    @Publish public var archiveChatList: ArrayList<Chat> = ArrayList<Chat>()
    
    // 当前文件夹：0=主列表，1=归档
    @Publish public var currentFolderId: Int32 = 0

    // iOS ChatListController 过滤类型：all / unread / groups / channels
    @Publish public var currentFilterType: String = "all"

    // 搜索关键词
    @Publish public var searchKeyword: String = ""
    
    // 正在输入的用户 ID 集合（用于显示 typing 指示）
    @Publish public var typingUserIds: ArrayList<Int64> = ArrayList<Int64>()
    
    // P5-8: 全局搜索结果
    @Publish public var globalSearchResults: ArrayList<Chat> = ArrayList<Chat>()
    @Publish public var isSearching: Bool = false
    private var _lastSearchQuery: String = ""
    
    // 是否正在加载
    @Publish public var isLoading: Bool = false
    
    // 当前用户 ID
    @Publish public var currentUserId: Int64 = 1
    
    // 轮询控制标志（仅用 Bool，不存储 Timer 对象，避免 @Observed 兼容问题）
    private var _pollingActive: Bool = false
    // 轮询中标志：在实际执行 getDialogs() MTProto 请求期间为 true
    // ChatRoomPage 进入时需等待此标志为 false，避免并发 MTProto 访问
    private var _pollingInProgress: Bool = false
    
    /**
     * 查询轮询是否正在执行 MTProto 请求
     * ChatRoomPage 使用此方法等待 ChatList 轮询完成后再开始自己的 MTProto 操作
     */
    public func isPollingInProgress(): Bool {
        return this._pollingInProgress
    }
    
    
    /**
     * 获取过滤后的聊天列表
     * 根据搜索关键词、当前文件夹、过滤类型（All/Unread/Groups/Channels）过滤
     * iOS ChatListController 关键功能覆盖
     */
    public func getFilteredChats(): ArrayList<Chat> {
        var srcList = if (this.currentFolderId == 1) { this.archiveChatList } else { this.chatList }
        // 过滤类型：all / unread / groups / channels
        if (this.currentFilterType == "unread") {
            let filtered = ArrayList<Chat>()
            for (c in srcList) {
                if (c.unreadCount > 0) { filtered.add(c) }
            }
            srcList = filtered
        } else if (this.currentFilterType == "groups") {
            let filtered = ArrayList<Chat>()
            for (c in srcList) {
                if (c.isGroup || c.isMegagroup) { filtered.add(c) }
            }
            srcList = filtered
        } else if (this.currentFilterType == "channels") {
            let filtered = ArrayList<Chat>()
            for (c in srcList) {
                if (c.isChannel) { filtered.add(c) }
            }
            srcList = filtered
        }
        if (this.searchKeyword.isEmpty()) {
            return srcList
        }
        var result: ArrayList<Chat> = ArrayList<Chat>()
        for (chat in srcList) {
            if (chat.name.contains(this.searchKeyword) || 
                chat.lastMessage.contains(this.searchKeyword)) {
                result.add(chat)
            }
        }
        return result
    }

    /**
     * 设置过滤类型（iOS ChatListController 过滤标签）
     * DEFERRED: 拖拽排序需平台 LazyVStack 等能力
     */
    public func setFilterType(filterType: String): Unit {
        this.currentFilterType = filterType
    }

    /**
     * 设置当前文件夹并加载对应列表
     */
    public func setCurrentFolder(folderId: Int32) {
        this.currentFolderId = folderId
        if (folderId == 1 && this.archiveChatList.isEmpty()) {
            this.loadArchivedDialogs()
        }
    }

    /**
     * 加载归档对话列表
     */
    public func loadArchivedDialogs() {
        this.isLoading = true
        spawn {
            try {
                let svc = getRealChatListService()
                let archived = svc.getDialogs(limit: 50, offsetDate: 0, folderId: 1)
                launch {
                    this.archiveChatList = archived
                    this.isLoading = false
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatListVM] loadArchivedDialogs failed: ${e}")
                launch { this.isLoading = false }
            }
        }
    }

    /**
     * 是否正在输入（用于聊天列表显示 typing 指示）
     */
    public func isTyping(peerId: Int64): Bool {
        for (uid in this.typingUserIds) {
            if (uid == peerId) { return true }
        }
        return false
    }

    private func addTypingUserId(userId: Int64): Unit {
        for (uid in this.typingUserIds) {
            if (uid == userId) { return }
        }
        this.typingUserIds.add(userId)
    }

    private func clearTypingAfterDelay(userId: Int64): Unit {
        let uid = userId
        spawn {
            sleep(Duration.second * 6)
            launch {
                let newList = ArrayList<Int64>()
                for (id in this.typingUserIds) {
                    if (id != uid) { newList.add(id) }
                }
                this.typingUserIds = newList
                setChatListNeedsRefresh(true)
            }
        }
    }

    /**
     * 归档对话
     */
    public func archiveChat(chatId: Int64) {
        var peerType = "user"
        for (chat in this.chatList) {
            if (chat.id == chatId) {
                peerType = chat.peerType
                break
            }
        }
        let pt = peerType
        let cid = chatId
        spawn {
            try {
                let svc = getRealChatListService()
                if (svc.archiveChat(pt, cid)) {
                    let newMain = ArrayList<Chat>()
                    var archivedChat: Option<Chat> = None
                    for (c in this.chatList) {
                        if (c.id != cid) {
                            newMain.add(c)
                        } else {
                            archivedChat = Some(c)
                        }
                    }
                    let acOpt = archivedChat
                    launch {
                        this.chatList = newMain
                        match (acOpt) {
                            case Some(ac) => this.archiveChatList.add(ac)
                            case None => ()
                        }
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatListVM] archiveChat failed: ${e}")
            }
        }
    }

    /**
     * 取消归档对话
     */
    public func unarchiveChat(chatId: Int64) {
        var peerType = "user"
        for (chat in this.archiveChatList) {
            if (chat.id == chatId) {
                peerType = chat.peerType
                break
            }
        }
        let pt = peerType
        let cid = chatId
        spawn {
            try {
                let svc = getRealChatListService()
                if (svc.unarchiveChat(pt, cid)) {
                    let newArchive = ArrayList<Chat>()
                    var unarchivedChat: Option<Chat> = None
                    for (c in this.archiveChatList) {
                        if (c.id != cid) {
                            newArchive.add(c)
                        } else {
                            unarchivedChat = Some(c)
                        }
                    }
                    let ucOpt = unarchivedChat
                    launch {
                        this.archiveChatList = newArchive
                        match (ucOpt) {
                            case Some(uc) => this.chatList.add(uc)
                            case None => ()
                        }
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatListVM] unarchiveChat failed: ${e}")
            }
        }
    }
    
    private var _photoCallbackRegistered: Bool = false

    private func registerPhotoCallback(): Unit {
        if (this._photoCallbackRegistered) { return }
        this._photoCallbackRegistered = true
        getUserPhotoService().addPhotoReadyCallback({ userId: Int64, dataUrl: String =>
            var found = false
            let newList = ArrayList<Chat>()
            for (c in this.chatList) {
                if (c.id == userId && c.peerType == "user") {
                    c.avatarLocalPath = dataUrl
                    found = true
                }
                newList.add(c)
            }
            if (found) {
                launch { this.chatList = newList }
                Hilog.info(0, "CjTelegram", "[ChatListVM] Avatar updated for userId=${userId}")
            }
        })
    }

    /**
     * 从 MTProto 加载真实对话列表
     */
    public func loadRealDialogs() {
        this.isLoading = true
        this.registerPhotoCallback()
        
        spawn {
            this._pollingInProgress = true
            try {
                Hilog.info(0, "CjTelegram", "[ChatListVM] Loading real dialogs...")
                let chatListService = getRealChatListService()
                
                let storage = getAuthStorage()
                if (storage.hasSyncState()) {
                    let newMsgs = chatListService.fetchDifference()
                    if (newMsgs.size > 0) {
                        Hilog.info(0, "CjTelegram", "[ChatListVM] Got ${newMsgs.size} offline messages via getDifference")
                    }
                } else {
                    let _ = chatListService.fetchAndStoreSyncState()
                }
                
                let dialogs = chatListService.getDialogs()
                
                launch {
                    if (!dialogs.isEmpty() || this.chatList.isEmpty()) {
                        this.chatList = dialogs
                    }
                    this.isLoading = false
                }

                triggerFullPhotoDownloads(dialogs)
                
                // 预加载归档列表（用于显示归档入口）
                let archived = chatListService.getDialogs(limit: 10, offsetDate: 0, folderId: 1)
                launch {
                    this.archiveChatList = archived
                }
                
                let updMgr = getUpdatesManager()
                updMgr.initialize()
                updMgr.setChatListRefreshHandler({ =>
                    setChatListNeedsRefresh(true)
                })

                updMgr.setDialogUpdateHandler({ updateType: String, peerId: Int64, value: Bool =>
                    launch {
                        this.applyDialogUpdate(updateType, peerId, value)
                    }
                })
                
                updMgr.setTypingHandler({ userId: Int64 =>
                    launch {
                        this.addTypingUserId(userId)
                        setChatListNeedsRefresh(true)
                    }
                    this.clearTypingAfterDelay(userId)
                })
                
                this.startPolling()
                
                Hilog.info(0, "CjTelegram", "[ChatListVM] Loaded ${dialogs.size} dialogs")
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatListVM] Failed to load dialogs: ${e}")
                launch {
                    this.isLoading = false
                }
            }
            this._pollingInProgress = false
        }
    }

    /**
     * 启动轮询：spawn 协程 + sleep 循环，每 15 秒从服务器刷新对话列表
     * 仅在 loadRealDialogs 成功后调用（确保用户已认证）
     * 
     * 参照 TelegramHarmony ChatListViewModel.ets：
     * - 使用 _pollingInProgress 标志保护 MTProto 并发访问
     * - 只在获得有效数据时才更新 chatList，避免空数据覆盖
     */
    public func startPolling() {
        if (this._pollingActive) { return }
        this._pollingActive = true
        spawn {
            Hilog.info(0, "CjTelegram", "[ChatListVM] Polling started (60s backup, 2s on update)")
            while (this._pollingActive) {
                let waitTime = if (getChatListNeedsRefresh()) { 2 } else { 60 }
                sleep(Duration.second * Int64(waitTime))
                if (this._pollingActive && !this.isLoading) {
                    setChatListNeedsRefresh(false)
                    this._pollingInProgress = true
                    try {
                        let chatListService = getRealChatListService()
                        let dialogs = chatListService.getDialogs()
                        if (!dialogs.isEmpty()) {
                            launch {
                                this.chatList = dialogs
                            }
                        }
                        Hilog.info(0, "CjTelegram", "[ChatListVM] Polling refresh: ${dialogs.size} dialogs")
                    } catch (e: Exception) {
                        Hilog.info(0, "CjTelegram", "[ChatListVM] Polling failed: ${e}")
                    }
                    this._pollingInProgress = false
                }
            }
            this._pollingInProgress = false
            Hilog.info(0, "CjTelegram", "[ChatListVM] Polling loop exited")
        }
    }

    /**
     * 停止轮询（进入 ChatRoom 时调用，避免并发 MTProto 请求）
     */
    public func stopPolling() {
        this._pollingActive = false
    }

    // ==================== Phase P5-15: 即时对话状态更新 ====================

    /**
     * 根据推送更新直接修改聊天列表中对应对话的状态
     * 
     * @param updateType "pin" | "unread" | "mute"
     * @param peerId 对话 peer ID
     * @param value 新状态值
     */
    private func applyDialogUpdate(updateType: String, peerId: Int64, value: Bool): Unit {
        for (chat in this.chatList) {
            if (chat.id == peerId) {
                if (updateType == "pin") {
                    chat.isPinned = value
                    Hilog.info(0, "CjTelegram", "[ChatListVM] P5-15: Pin updated for ${peerId} → ${value}")
                } else if (updateType == "unread") {
                    // unread mark: 如果设置为已读，清除 unreadCount
                    if (!value && chat.unreadCount > 0) {
                        chat.unreadCount = 0
                    }
                    Hilog.info(0, "CjTelegram", "[ChatListVM] P5-15: Unread mark updated for ${peerId} → ${value}")
                } else if (updateType == "mute") {
                    chat.isMuted = value
                    Hilog.info(0, "CjTelegram", "[ChatListVM] P5-15: Mute updated for ${peerId} → ${value}")
                }
                break
            }
        }
        // 也标记需要从服务器刷新，确保数据最终一致
        setChatListNeedsRefresh(true)
    }

    /**
     * 加载 Mock 数据（回退模式）
     */
    public func loadMockData() {
        this.isLoading = true
        
        this.chatList = ArrayList<Chat>()
        let c1 = Chat(); c1.id = 1; c1.name = "Alice"; c1.lastMessage = "你好！最近怎么样？"
        c1.time = "下午 3:42"; c1.unreadCount = 2; c1.avatarText = "A"; c1.avatarColor = 0xFF5722; c1.isPinned = true
        this.chatList.add(c1)
        let c2 = Chat(); c2.id = 2; c2.name = "Bob"; c2.lastMessage = "明天见！"
        c2.time = "下午 2:30"; c2.avatarText = "B"; c2.avatarColor = 0x2196F3
        this.chatList.add(c2)
        let c3 = Chat(); c3.id = 3; c3.name = "工作群"; c3.lastMessage = "[图片]"
        c3.time = "上午 11:20"; c3.unreadCount = 5; c3.avatarText = "工"; c3.avatarColor = 0x4CAF50; c3.isGroup = true
        this.chatList.add(c3)
        let c4 = Chat(); c4.id = 4; c4.name = "Charlie"; c4.lastMessage = "收到，谢谢！"
        c4.time = "昨天"; c4.avatarText = "C"; c4.avatarColor = 0x9C27B0
        this.chatList.add(c4)
        let c5 = Chat(); c5.id = 5; c5.name = "家庭群"; c5.lastMessage = "周末一起吃饭吧"
        c5.time = "昨天"; c5.unreadCount = 10; c5.avatarText = "家"; c5.avatarColor = 0xE91E63; c5.isGroup = true
        this.chatList.add(c5)
        
        this.isLoading = false
    }
    
    /**
     * 添加新聊天
     */
    public func addChat(chat: Chat) {
        this.chatList.add(chat, at: 0)
    }
    
    /**
     * Phase P1-1: 删除聊天 — 先调用服务端 API，成功后移除本地对话
     *
     * 数据流: UI → deleteChat → spawn → RealChatListService.deleteDialog
     *   → messages.deleteHistory / channels.leaveChannel → 本地移除
     */
    public func deleteChat(chatId: Int64) {
        var targetPeerType = "user"
        for (chat in this.chatList) {
            if (chat.id == chatId) {
                targetPeerType = chat.peerType
                break
            }
        }
        let peerTypeCopy = targetPeerType
        let chatIdCopy = chatId

        spawn {
            try {
                let svc = getRealChatListService()
                let success = svc.deleteDialog(peerTypeCopy, chatIdCopy)
                if (success) {
                    Hilog.info(0, "CjTelegram", "[ChatListVM] deleteChat success, removing from local list")
                    let newList = ArrayList<Chat>()
                    for (c in this.chatList) {
                        if (c.id != chatIdCopy) {
                            newList.add(c)
                        }
                    }
                    launch { this.chatList = newList }
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatListVM] deleteChat API failed, keeping in list")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatListVM] deleteChat exception: ${e}")
            }
        }
    }
    
    /**
     * 更新聊天的最后一条消息（整体赋值触发 @Publish UI 刷新）
     */
    public func updateLastMessage(chatId: Int64, message: String, time: String) {
        let newList = ArrayList<Chat>()
        for (chat in this.chatList) {
            if (chat.id == chatId) {
                chat.lastMessage = message
                chat.time = time
                chat.unreadCount = 0  // 从聊天详情返回时清除未读
            }
            newList.add(chat)
        }
        this.chatList = newList  // 整体赋值强制触发 @Publish UI 刷新
    }
    
    /**
     * 清除聊天的未读数
     */
    public func clearUnreadCount(chatId: Int64) {
        let newList = ArrayList<Chat>()
        for (chat in this.chatList) {
            if (chat.id == chatId) {
                chat.unreadCount = 0
            }
            newList.add(chat)
        }
        this.chatList = newList  // 整体赋值强制触发 @Publish UI 刷新
    }
    
    /**
     * Phase E: 标记对话已读（调用服务端 API）
     */
    public func markAsRead(chatId: Int64, peerType: String) {
        // 本地立即清零
        this.clearUnreadCount(chatId)
        // 异步通知服务端
        spawn {
            try {
                let chatListService = getRealChatListService()
                chatListService.markDialogAsRead(peerType, chatId)
                Hilog.info(0, "CjTelegram", "[ChatListVM] markAsRead: ${chatId}")
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatListVM] markAsRead failed: ${e}")
            }
        }
    }
    
    /**
     * 增加未读数
     */
    public func incrementUnreadCount(chatId: Int64) {
        for (chat in this.chatList) {
            if (chat.id == chatId) {
                chat.unreadCount += 1
                break
            }
        }
    }
    
    /**
     * Phase P1-2: 置顶/取消置顶聊天 — 先调 API，成功后翻转本地状态并重排序
     *
     * 数据流: UI → togglePinChat → spawn → RealChatListService.togglePinDialog
     *   → messages.toggleDialogPin → 本地翻转 isPinned + 重排序
     */
    public func togglePinChat(chatId: Int64) {
        var targetPeerType = "user"
        var currentPinned = false
        for (chat in this.chatList) {
            if (chat.id == chatId) {
                targetPeerType = chat.peerType
                currentPinned = chat.isPinned
                break
            }
        }
        let peerTypeCopy = targetPeerType
        let chatIdCopy = chatId
        let newPinned = !currentPinned

        spawn {
            try {
                let svc = getRealChatListService()
                let success = svc.togglePinDialog(peerTypeCopy, chatIdCopy, newPinned)
                if (success) {
                    Hilog.info(0, "CjTelegram", "[ChatListVM] togglePin success, updating local state")
                    let pinned = ArrayList<Chat>()
                    let unpinned = ArrayList<Chat>()
                    for (c in this.chatList) {
                        if (c.id == chatIdCopy) {
                            c.isPinned = newPinned
                        }
                        if (c.isPinned) { pinned.add(c) } else { unpinned.add(c) }
                    }
                    let newList = ArrayList<Chat>()
                    for (p in pinned) { newList.add(p) }
                    for (u in unpinned) { newList.add(u) }
                    launch { this.chatList = newList }
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatListVM] togglePin API failed")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatListVM] togglePin exception: ${e}")
            }
        }
    }
    
    /**
     * Phase P1-3: 静音/取消静音聊天 — 先调 API，成功后翻转本地状态
     *
     * 数据流: UI → toggleMuteChat → spawn → RealChatListService.toggleMuteDialog
     *   → account.updateNotifySettings → 本地翻转 isMuted
     */
    public func toggleMuteChat(chatId: Int64) {
        var targetPeerType = "user"
        var currentMuted = false
        for (chat in this.chatList) {
            if (chat.id == chatId) {
                targetPeerType = chat.peerType
                currentMuted = chat.isMuted
                break
            }
        }
        let peerTypeCopy = targetPeerType
        let chatIdCopy = chatId
        let newMuted = !currentMuted

        spawn {
            try {
                let svc = getRealChatListService()
                let success = svc.toggleMuteDialog(peerTypeCopy, chatIdCopy, newMuted)
                if (success) {
                    Hilog.info(0, "CjTelegram", "[ChatListVM] toggleMute success")
                    let newList = ArrayList<Chat>()
                    for (c in this.chatList) {
                        if (c.id == chatIdCopy) {
                            c.isMuted = newMuted
                        }
                        newList.add(c)
                    }
                    launch { this.chatList = newList }
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatListVM] toggleMute API failed")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatListVM] toggleMute exception: ${e}")
            }
        }
    }
    
    /**
     * 获取总未读数
     */
    public func getTotalUnreadCount(): Int64 {
        var total: Int64 = 0
        for (chat in this.chatList) {
            if (!chat.isMuted) {
                total += chat.unreadCount
            }
        }
        return total
    }
    
    /**
     * Phase P5-8: 全局搜索 messages.searchGlobal
     * 搜索关键词 → API 调用 → 解析消息结果 → 组装 Chat 列表
     */
    public func searchGlobal(query: String): Unit {
        if (query.isEmpty()) {
            this.globalSearchResults = ArrayList<Chat>()
            this.isSearching = false
            this._lastSearchQuery = ""
            return
        }
        if (query == this._lastSearchQuery) { return }
        this._lastSearchQuery = query
        this.isSearching = true
        let queryCopy = query
        spawn {
            try {
                let client = getMTProtoClient()
                let req = MessagesSearchGlobal()
                req.q = queryCopy
                req.limit = 30

                Hilog.info(0, "CjTelegram", "[ChatListVM] searchGlobal: q='${queryCopy}'")
                let responseData = client.sendRequest(req.toBytes())
                if (responseData.size < 8) {
                    launch { this.isSearching = false }
                    return
                }

                let d = TLDeserializer(responseData)
                let ctor = d.readUInt32()
                if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                    let errCode = d.readInt32()
                    let errMsg = d.readString()
                    Hilog.info(0, "CjTelegram", "[ChatListVM] searchGlobal error: ${errCode} ${errMsg}")
                    launch { this.isSearching = false }
                    return
                }

                let response = MessagesHistoryResponse.deserialize(responseData)
                Hilog.info(0, "CjTelegram", "[ChatListVM] searchGlobal: ${response.messages.size} messages, ${response.users.size} users, ${response.chats.size} chats")

                let userMap = HashMap<Int64, String>()
                let userHashMap = HashMap<Int64, Int64>()
                for (u in response.users) {
                    var name = u.firstName
                    if (u.lastName.size > 0) { name = "${name} ${u.lastName}" }
                    userMap[u.id] = name
                    userHashMap[u.id] = u.accessHash
                }
                let chatMap = HashMap<Int64, String>()
                for (ch in response.chats) {
                    chatMap[ch.id] = ch.title
                }

                let peerOrder = ArrayList<Int64>()
                let peerChatMap = HashMap<Int64, Chat>()
                for (msg in response.messages) {
                    let peerId = msg.peerId.id
                    if (!peerChatMap.contains(peerId)) {
                        let chat = Chat()
                        chat.id = peerId
                        if (chatMap.contains(peerId)) {
                            chat.name = chatMap[peerId]
                            chat.peerType = "channel"
                        } else if (userMap.contains(peerId)) {
                            chat.name = userMap[peerId]
                            chat.peerType = "user"
                        } else {
                            chat.name = "Chat ${peerId}"
                            chat.peerType = "user"
                        }
                        chat.lastMessage = msg.message
                        chat.avatarText = if (chat.name.size > 0) { chat.name.toRuneArray()[0].toString() } else { "?" }
                        peerChatMap[peerId] = chat
                        peerOrder.add(peerId)
                    }
                }

                let results = ArrayList<Chat>()
                for (pid in peerOrder) {
                    results.add(peerChatMap[pid])
                }

                launch {
                    if (queryCopy == this._lastSearchQuery) {
                        this.globalSearchResults = results
                    }
                    this.isSearching = false
                }
                Hilog.info(0, "CjTelegram", "[ChatListVM] searchGlobal: ${results.size} unique chats")
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatListVM] searchGlobal error: ${e}")
                launch { this.isSearching = false }
            }
        }
    }

    /**
     * 根据 ID 获取聊天
     */
    public func getChatById(chatId: Int64): Option<Chat> {
        for (chat in this.chatList) {
            if (chat.id == chatId) {
                return Some(chat)
            }
        }
        return None<Chat>
    }
}

func triggerFullPhotoDownloads(dialogs: ArrayList<Chat>): Unit {
    let userIds = ArrayList<Int64>()
    for (chat in dialogs) {
        if (chat.peerType == "user" && chat.id > 0) {
            userIds.add(chat.id)
        }
    }
    if (!userIds.isEmpty()) {
        getUserPhotoService().requestFullPhotosForUsers(userIds)
    }
}
