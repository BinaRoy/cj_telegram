package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import kit.AbilityKit.UIAbilityContext
import ohos_app_cangjie_entry.core.mtproto.*
import ohos_app_cangjie_entry.core.storage.getAuthStorage
import ohos_app_cangjie_entry.models.*
import std.collection.ArrayList
import std.collection.HashMap
import std.time.DateTime
/**
 * 真实聊天列表服务
 * 
 * 对应 TelegramHarmony 的 RealChatListService.ets
 * 使用 MTProto 客户端获取和管理聊天列表
 */
private var _realChatListServiceInstance: Option<RealChatListService> = None

public func getRealChatListService(): RealChatListService {
    match (_realChatListServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = RealChatListService()
            _realChatListServiceInstance = Some(inst)
            return inst
    }
}

public class RealChatListService {
    // 缓存
    private var usersCache = HashMap<Int64, UserResponse>()
    private var chatsCache = HashMap<Int64, ChatResponse>()

    /**
     * 获取对话列表
     * @param folderId 0=主列表，1=归档
     */
    public func getDialogs(limit!: Int32 = 20, offsetDate!: Int32 = 0, folderId!: Int32 = 0): ArrayList<Chat> {
        let client = getMTProtoClient()

        let getDialogs = MessagesGetDialogs()
        getDialogs.limit = limit
        getDialogs.offsetDate = offsetDate
        getDialogs.folderId = folderId

        Hilog.info(0, "CjTelegram", "[RealChatListService] Sending messages.getDialogs, limit=${limit}, folderId=${folderId}...")
        let responseData = client.sendRequest(getDialogs.toBytes())
        Hilog.info(0, "CjTelegram", "[RealChatListService] Response size: ${responseData.size}")

        if (responseData.size == 0) {
            Hilog.info(0, "CjTelegram", "[RealChatListService] Empty response, returning empty list")
            return ArrayList<Chat>()
        }

        // 检查是否为 RPC 错误
        let checkD = TLDeserializer(responseData)
        let checkConstructor = checkD.readUInt32()
        if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
            let errorCode = checkD.readInt32()
            let errorMessage = checkD.readString()
            Hilog.info(0, "CjTelegram", "[RealChatListService] RPC Error: ${errorCode} - ${errorMessage}")
            return ArrayList<Chat>()
        }

        // 正常响应，从头解析
        Hilog.info(0, "CjTelegram", "[RealChatListService] Deserializing dialogs response...")
        let response = MessagesDialogsResponse.deserialize(responseData)
        Hilog.info(0, "CjTelegram", "[RealChatListService] Parsed: ${response.dialogs.size} dialogs, ${response.messages.size} messages, ${response.users.size} users, ${response.chats.size} chats")

        // 缓存用户和聊天
        let photoService = getUserPhotoService()
        for (user in response.users) {
            usersCache[user.id] = user
            // Phase L1: 缓存用户到 UserPhotoService
            photoService.cacheUser(user)
            if (user.accessHash != 0) {
                getRealMessageService().cacheUserAccessHash(user.id, user.accessHash)
                Hilog.info(0, "CjTelegram", "[RealChatListService] Cached user: id=${user.id}, name='${user.firstName} ${user.lastName}', accessHash=${user.accessHash}, hasPhoto=${user.hasPhoto}")
            } else {
                Hilog.info(0, "CjTelegram", "[RealChatListService] User without accessHash: id=${user.id}, name='${user.firstName}'")
            }
        }
        for (chat in response.chats) {
            chatsCache[chat.id] = chat
            if (chat.isChannel && chat.accessHash != 0) {
                getRealMessageService().cacheChannelAccessHash(chat.id, chat.accessHash)
                Hilog.info(0, "CjTelegram", "[RealChatListService] Cached channel: id=${chat.id}, title='${chat.title}', accessHash=${chat.accessHash}")
            }
        }

        // 构建 Chat 列表
        let result = ArrayList<Chat>()
        for (dialog in response.dialogs) {
            try {
                let chat = dialogToChat(dialog, response.messages)
                match (chat) {
                    case Some(c) => result.add(c)
                    case None => ()
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[RealChatListService] Error converting dialog: ${e}")
                // 跳过这个 dialog，继续处理其他的
            }
        }

        // Phase E: 排序——置顶优先，然后按最后消息时间降序
        let sorted = sortChatList(result)
        
        Hilog.info(0, "CjTelegram", "[RealChatListService] Returning ${sorted.size} chats")
        return sorted
    }

    /**
     * 将 TLDialog 转换为 Chat 模型（Phase E 增强版）
     * 填充频道/群组字段、媒体消息类型等
     */
    private func dialogToChat(dialog: TLDialog, messages: ArrayList<TLMessage>): Option<Chat> {
        let chat = Chat()

        let peerId = dialog.peer.id
        let peerType = dialog.peer.type_
        chat.peerType = peerType

        // 根据 peer 类型获取聊天信息
        if (peerType == "user") {
            if (usersCache.contains(peerId)) {
                let user = usersCache[peerId]
                chat.id = peerId
                chat.name = user.firstName
                if (user.lastName.size > 0) {
                    chat.name = "${user.firstName} ${user.lastName}"
                }
                chat.avatarText = if (user.firstName.size > 0) { user.firstName.toRuneArray()[0].toString() } else { "U" }
                chat.isGroup = false
                chat.isChannel = false
                chat.username = user.username
                // Phase L3: 尝试加载真实头像
                let avatarPath = getUserPhotoService().getUserPhotoPath(peerId)
                Hilog.info(0, "CjTelegram", "[AVT] dialog user=${peerId} '${chat.name}': pathLen=${avatarPath.size}")
                if (avatarPath.size > 0) {
                    chat.avatarLocalPath = avatarPath
                }
            } else {
                chat.id = peerId
                chat.isGroup = false
                let photoUser = getUserPhotoService().getCachedUser(peerId)
                match (photoUser) {
                    case Some(pu) =>
                        chat.name = pu.firstName
                        if (pu.lastName.size > 0) {
                            chat.name = "${pu.firstName} ${pu.lastName}"
                        }
                        chat.avatarText = if (pu.firstName.size > 0) { pu.firstName.toRuneArray()[0].toString() } else { "U" }
                        chat.username = pu.username
                        Hilog.info(0, "CjTelegram", "[RealChatListService] Resolved user ${peerId} via PhotoService: '${chat.name}'")
                    case None =>
                        chat.name = "User ${peerId}"
                        chat.avatarText = "U"
                        Hilog.info(0, "CjTelegram", "[RealChatListService] User ${peerId} not in usersCache or PhotoService")
                }
            }
        } else if (peerType == "chat") {
            if (chatsCache.contains(peerId)) {
                let chatInfo = chatsCache[peerId]
                chat.id = peerId
                chat.name = chatInfo.title
                chat.avatarText = if (chatInfo.title.size > 0) { chatInfo.title.toRuneArray()[0].toString() } else { "G" }
                chat.isGroup = true
                chat.isChannel = false
                chat.participantsCount = Int64(chatInfo.participantsCount)
            } else {
                chat.id = peerId
                chat.name = "Chat ${peerId}"
                chat.avatarText = "G"
                chat.isGroup = true
            }
        } else if (peerType == "channel") {
            if (chatsCache.contains(peerId)) {
                let chatInfo = chatsCache[peerId]
                chat.id = peerId
                chat.name = chatInfo.title
                chat.avatarText = if (chatInfo.title.size > 0) { chatInfo.title.toRuneArray()[0].toString() } else { "C" }
                chat.isGroup = chatInfo.isMegagroup
                chat.isChannel = true
                chat.isMegagroup = chatInfo.isMegagroup
                chat.username = chatInfo.username
                chat.participantsCount = Int64(chatInfo.participantsCount)
            } else {
                chat.id = peerId
                chat.name = "Channel ${peerId}"
                chat.avatarText = "C"
                chat.isChannel = true
            }
        }

        // 查找最近消息（Phase E: 填充媒体类型信息 + 排序时间戳）
        for (msg in messages) {
            if (msg.id == dialog.topMessage) {
                // 如果有媒体描述且消息文本为空，使用媒体描述
                if (msg.message.isEmpty() && msg.mediaDescription.size > 0) {
                    chat.lastMessage = msg.mediaDescription
                } else if (msg.mediaDescription.size > 0 && msg.message.size > 0) {
                    chat.lastMessage = "${msg.mediaDescription} ${msg.message}"
                } else {
                    chat.lastMessage = msg.message
                }
                chat.time = formatTimestamp(Int64(msg.date))
                chat.lastMessageTimestamp = Int64(msg.date)
                chat.lastMessageType = if (msg.mediaType.size > 0) { msg.mediaType } else { "text" }
                chat.lastMessageViews = Int64(msg.views)
                // Phase E: 判断是否为自己发出的消息
                chat.lastMessageOutgoing = msg.isOutgoing
                break
            }
        }

        chat.unreadCount = Int64(dialog.unreadCount)
        chat.isPinned = dialog.isPinned
        // Phase Q9: 草稿消息
        chat.draftText = dialog.draft
        // Phase P5-11: 缓存 readOutboxMaxId（对方已读到的最大消息 ID）
        if (dialog.readOutboxMaxId > 0) {
            setReadOutboxMaxId(peerId, dialog.readOutboxMaxId)
        }

        return Some(chat)
    }
    
    // ==================== Phase E: 聊天列表操作 ====================
    
    /**
     * 删除对话
     */
    /**
     * Phase P1-1: 删除对话 — 真实 API 调用
     *
     * 数据流:
     *   用户对话/普通群 → messages.deleteHistory(peer, maxId=0, revoke=true)
     *   频道/超级群 → channels.leaveChannel(channel)
     *
     * 返回 true 表示服务器确认删除成功
     */
    public func deleteDialog(peerType: String, peerId: Int64): Bool {
        Hilog.info(0, "CjTelegram", "[RealChatListService] deleteDialog: ${peerType} ${peerId}")
        let client = getMTProtoClient()
        let msgService = getRealMessageService()

        try {
            if (peerType == "channel") {
                let channelPeer = msgService.buildInputPeer(peerType, peerId)
                let req = ChannelsLeaveChannel()
                req.channel = channelPeer
                let responseData = client.sendRequest(req.toBytes())
                if (responseData.size >= 4) {
                    let checkD = TLDeserializer(responseData)
                    let ctor = checkD.readUInt32()
                    if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                        let errCode = checkD.readInt32()
                        let errMsg = checkD.readString()
                        Hilog.info(0, "CjTelegram", "[RealChatListService] leaveChannel RPC Error: ${errCode} - ${errMsg}")
                        return false
                    }
                }
                Hilog.info(0, "CjTelegram", "[RealChatListService] leaveChannel success: ${responseData.size} bytes")
                return responseData.size > 0
            } else {
                let peer = msgService.buildInputPeer(peerType, peerId)
                let req = MessagesDeleteHistory()
                req.justClear = false
                req.revoke = true
                req.peer = peer
                req.maxId = 0
                let responseData = client.sendRequest(req.toBytes())
                if (responseData.size >= 4) {
                    let checkD = TLDeserializer(responseData)
                    let ctor = checkD.readUInt32()
                    if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                        let errCode = checkD.readInt32()
                        let errMsg = checkD.readString()
                        Hilog.info(0, "CjTelegram", "[RealChatListService] deleteHistory RPC Error: ${errCode} - ${errMsg}")
                        return false
                    }
                }
                Hilog.info(0, "CjTelegram", "[RealChatListService] deleteHistory success: ${responseData.size} bytes")
                return responseData.size > 0
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[RealChatListService] deleteDialog exception: ${e}")
            return false
        }
    }
    
    /**
     * 置顶/取消置顶对话
     */
    /**
     * Phase P1-2: 置顶/取消置顶对话 — 真实 API 调用
     *
     * 数据流: messages.toggleDialogPin(flags.pinned, InputDialogPeer(InputPeer))
     * pinned=true → 置顶, pinned=false → 取消置顶
     */
    public func togglePinDialog(peerType: String, peerId: Int64, pinned: Bool): Bool {
        Hilog.info(0, "CjTelegram", "[RealChatListService] togglePinDialog: ${peerType} ${peerId} pin=${pinned}")
        let client = getMTProtoClient()
        let msgService = getRealMessageService()

        try {
            let inputPeer = msgService.buildInputPeer(peerType, peerId)
            let dialogPeer = InputDialogPeer()
            dialogPeer.peer = inputPeer

            let req = MessagesToggleDialogPin()
            req.pinned = pinned
            req.peer = dialogPeer

            let responseData = client.sendRequest(req.toBytes())
            if (responseData.size >= 4) {
                let checkD = TLDeserializer(responseData)
                let ctor = checkD.readUInt32()
                if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                    let errCode = checkD.readInt32()
                    let errMsg = checkD.readString()
                    Hilog.info(0, "CjTelegram", "[RealChatListService] toggleDialogPin RPC Error: ${errCode} - ${errMsg}")
                    return false
                }
            }
            Hilog.info(0, "CjTelegram", "[RealChatListService] toggleDialogPin success: ${responseData.size} bytes")
            return responseData.size > 0
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[RealChatListService] togglePinDialog exception: ${e}")
            return false
        }
    }
    
    /**
     * 静音/取消静音对话
     */
    /**
     * Phase P1-3: 静音/取消静音对话 — 真实 API 调用
     *
     * 数据流: account.updateNotifySettings(inputNotifyPeer(InputPeer), InputPeerNotifySettings)
     * muted=true → muteUntil=2147483647 (永久静音), muted=false → muteUntil=0 (取消)
     */
    public func toggleMuteDialog(peerType: String, peerId: Int64, muted: Bool): Bool {
        Hilog.info(0, "CjTelegram", "[RealChatListService] toggleMuteDialog: ${peerType} ${peerId} mute=${muted}")
        let client = getMTProtoClient()
        let msgService = getRealMessageService()

        try {
            let inputPeer = msgService.buildInputPeer(peerType, peerId)
            let req = AccountUpdatePeerNotifySettings()
            req.peer = inputPeer
            req.muteUntil = if (muted) { Int32(2147483647) } else { Int32(0) }
            req.silent = muted
            req.showPreviews = !muted

            let responseData = client.sendRequest(req.toBytes())
            if (responseData.size >= 4) {
                let checkD = TLDeserializer(responseData)
                let ctor = checkD.readUInt32()
                if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                    let errCode = checkD.readInt32()
                    let errMsg = checkD.readString()
                    Hilog.info(0, "CjTelegram", "[RealChatListService] updateNotifySettings RPC Error: ${errCode} - ${errMsg}")
                    return false
                }
            }
            Hilog.info(0, "CjTelegram", "[RealChatListService] toggleMuteDialog success: ${responseData.size} bytes")
            return responseData.size > 0
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[RealChatListService] toggleMuteDialog exception: ${e}")
            return false
        }
    }
    
    /**
     * 归档对话（移至 folder 1）
     */
    public func archiveChat(peerType: String, peerId: Int64): Bool {
        return editPeerFolder(peerType, peerId, 1)
    }

    /**
     * 取消归档（移回 folder 0）
     */
    public func unarchiveChat(peerType: String, peerId: Int64): Bool {
        return editPeerFolder(peerType, peerId, 0)
    }

    /**
     * 将对话移至指定文件夹（0=主列表，1=归档）
     */
    private func editPeerFolder(peerType: String, peerId: Int64, folderId: Int32): Bool {
        Hilog.info(0, "CjTelegram", "[RealChatListService] editPeerFolder: ${peerType} ${peerId} -> folder ${folderId}")
        let client = getMTProtoClient()
        let msgService = getRealMessageService()
        try {
            let inputPeer = msgService.buildInputPeer(peerType, peerId)
            let fp = InputFolderPeer()
            fp.peer = inputPeer
            fp.folderId = folderId
            let req = FoldersEditPeerFolders()
            req.folderPeers.add(fp)
            let responseData = client.sendRequest(req.toBytes())
            if (responseData.size >= 4) {
                let checkD = TLDeserializer(responseData)
                let ctor = checkD.readUInt32()
                if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                    let errCode = checkD.readInt32()
                    let errMsg = checkD.readString()
                    Hilog.info(0, "CjTelegram", "[RealChatListService] editPeerFolders RPC Error: ${errCode} - ${errMsg}")
                    return false
                }
            }
            Hilog.info(0, "CjTelegram", "[RealChatListService] editPeerFolders success")
            return responseData.size > 0
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[RealChatListService] editPeerFolder exception: ${e}")
            return false
        }
    }

    /**
     * 标记对话已读
     */
    public func markDialogAsRead(peerType: String, peerId: Int64): Bool {
        let client = getMTProtoClient()
        let msgService = getRealMessageService()
        try {
            if (peerType == "channel") {
                let channelPeer = msgService.buildInputPeer(peerType, peerId)
                let req = ChannelsReadHistory()
                req.channel = channelPeer
                req.maxId = 0  // 0 = read all
                let responseData = client.sendRequest(req.toBytes())
                Hilog.info(0, "CjTelegram", "[RealChatListService] markAsRead channel response: ${responseData.size} bytes")
                return responseData.size > 0
            } else {
                let peer = msgService.buildInputPeer(peerType, peerId)
                let readHistory = MessagesReadHistory()
                readHistory.peer = peer
                readHistory.maxId = 0  // 0 = read all
                let responseData = client.sendRequest(readHistory.toBytes())
                Hilog.info(0, "CjTelegram", "[RealChatListService] markAsRead response: ${responseData.size} bytes")
                return responseData.size > 0
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[RealChatListService] markAsRead failed: ${e}")
            return false
        }
    }

    // 对话过滤器预设缓存（内存存储，待 messages.getDialogFilters 集成后同步服务端）
    private var _dialogFiltersCache: ArrayList<ChatFolder> = ArrayList<ChatFolder>()

    /**
     * 获取对话过滤器预设列表
     */
    public func getDialogFilters(): ArrayList<ChatFolder> {
        let result = ArrayList<ChatFolder>()
        for (f in this._dialogFiltersCache) {
            result.add(f)
        }
        return result
    }

    /**
     * 从服务器响应替换过滤器缓存（由 ChatListFilterSettingsHeaderService 调用）
     */
    public func replaceDialogFiltersCache(filters: ArrayList<ChatFolder>): Unit {
        this._dialogFiltersCache = ArrayList<ChatFolder>()
        for (f in filters) {
            this._dialogFiltersCache.add(f)
        }
        Hilog.info(0, "CjTelegram", "[RealChatListService] replaceDialogFiltersCache: ${filters.size} filters")
    }

    /**
     * 添加对话过滤器
     */
    public func addDialogFilter(filter: ChatFolder): Bool {
        this._dialogFiltersCache.add(filter)
        Hilog.info(0, "CjTelegram", "[RealChatListService] addDialogFilter: ${filter.name}")
        return true
    }

    /**
     * 更新对话过滤器
     */
    public func updateDialogFilter(id: Int32, filter: ChatFolder): Bool {
        let idx = Int64(id)
        if (idx >= 0 && idx < this._dialogFiltersCache.size) {
            this._dialogFiltersCache.remove(at: idx)
            this._dialogFiltersCache.add(filter, at: idx)
            Hilog.info(0, "CjTelegram", "[RealChatListService] updateDialogFilter: id=${id}")
            return true
        }
        return false
    }

    /**
     * 删除对话过滤器
     */
    public func removeDialogFilter(id: Int32): Bool {
        let idx = Int64(id)
        if (idx >= 0 && idx < this._dialogFiltersCache.size) {
            this._dialogFiltersCache.remove(at: idx)
            Hilog.info(0, "CjTelegram", "[RealChatListService] removeDialogFilter: id=${id}")
            return true
        }
        return false
    }

    /**
     * 获取缓存的用户
     */
    public func getCachedUser(userId: Int64): Option<UserResponse> {
        if (usersCache.contains(userId)) {
            return Some(usersCache[userId])
        }
        return None
    }

    /**
     * 获取缓存的聊天
     */
    public func getCachedChat(chatId: Int64): Option<ChatResponse> {
        if (chatsCache.contains(chatId)) {
            return Some(chatsCache[chatId])
        }
        return None
    }

    // ==================== Phase R1: 同步状态管理 ====================

    /**
     * 向服务器请求 updates.getState，获取 (pts, qts, date, seq) 四元组。
     * 将结果持久化到 AuthStorage，作为后续增量更新 (getDifference) 的基准。
     * 
     * 返回 true 表示成功获取并存储。
     */
    public func fetchAndStoreSyncState(): Bool {
        try {
            let client = getMTProtoClient()
            let request = UpdatesGetState()
            let responseData = client.sendRequest(request.toBytes())
            
            if (responseData.size < 20) {
                Hilog.info(0, "CjTelegram", "[SyncState] Response too small: ${responseData.size} bytes")
                return false
            }
            
            let state = UpdatesStateResponse.deserialize(responseData)
            
            if (state.pts == 0 && state.seq == 0) {
                Hilog.info(0, "CjTelegram", "[SyncState] Empty state returned, skipping store")
                return false
            }
            
            // 持久化到 AuthStorage
            let storage = getAuthStorage()
            storage.saveSyncState(state.pts, state.qts, state.date, state.seq)
            
            Hilog.info(0, "CjTelegram", "[SyncState] Stored: pts=${state.pts}, qts=${state.qts}, date=${state.date}, seq=${state.seq}, unread=${state.unreadCount}")
            return true
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[SyncState] fetchAndStoreSyncState failed: ${e}")
            return false
        }
    }

    /**
     * Phase R2: 获取离线期间的增量更新
     * 
     * 使用 AuthStorage 中存储的 (pts, qts, date) 调用 updates.getDifference。
     * 解析响应中的 new_messages，并更新存储的同步状态。
     * 
     * 如果返回 differenceSlice，自动循环继续拉取直到 difference 或 empty。
     * 
     * 返回所有新消息的 TLMessage 列表。
     */
    public func fetchDifference(): ArrayList<TLMessage> {
        let allNewMessages = ArrayList<TLMessage>()
        let storage = getAuthStorage()
        
        if (!storage.hasSyncState()) {
            Hilog.info(0, "CjTelegram", "[Difference] No stored sync state, skipping getDifference")
            return allNewMessages
        }
        
        var (pts, qts, date, _seq) = storage.getSyncState()
        var loopCount = 0
        let maxLoops = 10  // 安全限制
        
        while (loopCount < maxLoops) {
            loopCount += 1
            try {
                let client = getMTProtoClient()
                let request = UpdatesGetDifference()
                request.pts = pts
                request.qts = qts
                request.date = date
                
                Hilog.info(0, "CjTelegram", "[Difference] Requesting getDifference #${loopCount}: pts=${pts}, qts=${qts}, date=${date}")
                
                let responseData = client.sendRequest(request.toBytes())
                
                if (responseData.size < 4) {
                    Hilog.info(0, "CjTelegram", "[Difference] Response too small: ${responseData.size} bytes")
                    break
                }
                
                let diff = UpdatesDifferenceResponse.deserialize(responseData)
                
                if (diff.responseType == "empty") {
                    // 没有新更新
                    Hilog.info(0, "CjTelegram", "[Difference] No new updates (empty)")
                    // 更新 date 和 seq
                    if (diff.date > 0) {
                        storage.saveSyncState(pts, qts, diff.date, diff.seq)
                    }
                    break
                }
                
                if (diff.responseType == "differenceTooLong") {
                    // 离线太久，需要完全重新同步
                    Hilog.info(0, "CjTelegram", "[Difference] Too long offline, new pts=${diff.tooLongPts}")
                    storage.saveSyncState(diff.tooLongPts, qts, date, _seq)
                    break
                }
                
                if (diff.responseType == "difference" || diff.responseType == "differenceSlice") {
                    // 收集新消息
                    for (msg in diff.newMessages) {
                        allNewMessages.add(msg)
                    }
                    
                    Hilog.info(0, "CjTelegram", "[Difference] Got ${diff.newMessages.size} new messages (total: ${allNewMessages.size}), type: ${diff.responseType}")
                    
                    // 更新同步状态
                    if (diff.pts > 0) {
                        pts = diff.pts
                        qts = diff.qts
                        date = diff.date
                        _seq = diff.seq
                        storage.saveSyncState(pts, qts, date, _seq)
                    }
                    
                    // difference = 最终结果，differenceSlice = 还有更多
                    if (!diff.hasMore) {
                        break
                    }
                    // differenceSlice: 继续循环拉取
                    continue
                }
                
                // 未知响应类型
                Hilog.info(0, "CjTelegram", "[Difference] Unknown response type: ${diff.responseType}")
                break
                
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[Difference] fetchDifference failed: ${e}")
                break
            }
        }
        
        if (loopCount >= maxLoops) {
            Hilog.info(0, "CjTelegram", "[Difference] Reached max loop limit (${maxLoops})")
        }
        
        Hilog.info(0, "CjTelegram", "[Difference] Total new messages from getDifference: ${allNewMessages.size}")
        return allNewMessages
    }
}

// ==================== 选中聊天状态（用于页面间传递） ====================

private var _selectedChatId: Int64 = 0
private var _selectedChatName: String = ""
private var _selectedChatPeerType: String = "user"
// Phase Q9: 选中聊天的草稿文本
private var _selectedChatDraft: String = ""
// Phase P7B-3: 选中聊天的用户名
private var _selectedChatUsername: String = ""

public func setSelectedChat(chatId: Int64, chatName: String, peerType: String) {
    _selectedChatId = chatId
    _selectedChatName = chatName
    _selectedChatPeerType = peerType
}

/**
 * Phase Q9: 设置选中聊天的草稿（导航到聊天室前调用）
 */
public func setSelectedChatDraft(draft: String) {
    _selectedChatDraft = draft
}

public func getSelectedChatId(): Int64 { return _selectedChatId }
public func getSelectedChatName(): String { return _selectedChatName }
public func getSelectedChatPeerType(): String { return _selectedChatPeerType }
public func getSelectedChatDraft(): String { return _selectedChatDraft }
public func setSelectedChatUsername(username: String) { _selectedChatUsername = username }
public func getSelectedChatUsername(): String { return _selectedChatUsername }

// 获取当前登录用户 ID
public func getCurrentUserId(): Int64 {
    let authService = getRealAuthService()
    match (authService.getCurrentUser()) {
        case Some(user) => return user.id
        case None => return 0
    }
}

// 应用文件目录缓存（启动时由 MainAbility 设置）
private var _appFilesDir: String = ""

public func setAppFilesDir(dir: String): Unit {
    _appFilesDir = dir
    Hilog.info(0, "CjTelegram", "[setAppFilesDir] Set to: ${dir}")
}

public func getAppFilesDir(): String {
    return _appFilesDir
}

// 全局 UIAbilityContext 缓存（启动时由 MainAbility 设置）
private var _globalAbilityContext: Option<UIAbilityContext> = None

public func setGlobalAbilityContext(ctx: UIAbilityContext): Unit {
    _globalAbilityContext = Some(ctx)
}

public func getGlobalAbilityContext(): Option<UIAbilityContext> {
    return _globalAbilityContext
}

// ==================== 聊天列表刷新标志 ====================
private var _chatListNeedsRefresh: Bool = false

public func setChatListNeedsRefresh(value: Bool) {
    _chatListNeedsRefresh = value
}

public func getChatListNeedsRefresh(): Bool {
    return _chatListNeedsRefresh
}

// ==================== Phase P5-11: 已读回执 readOutboxMaxId 缓存 ====================

private var _readOutboxMaxIdCache: HashMap<Int64, Int32> = HashMap<Int64, Int32>()

public func setReadOutboxMaxId(peerId: Int64, maxId: Int32): Unit {
    _readOutboxMaxIdCache[peerId] = maxId
}

public func getReadOutboxMaxId(peerId: Int64): Int32 {
    if (_readOutboxMaxIdCache.contains(peerId)) {
        return _readOutboxMaxIdCache[peerId]
    }
    return 0
}

// ==================== Phase P5-3: 简单剪贴板 ====================

private var _clipboardText: String = ""

public func setClipboardText(text: String): Unit {
    _clipboardText = text
    Hilog.info(0, "CjTelegram", "[Clipboard] Set: ${text}")
}

public func getClipboardText(): String {
    return _clipboardText
}

// ====================

/**
 * Phase E: 聊天列表排序
 * 置顶聊天优先，非置顶按最后消息时间降序
 */
func sortChatList(items: ArrayList<Chat>): ArrayList<Chat> {
    // 分离置顶和非置顶
    let pinned = ArrayList<Chat>()
    let normal = ArrayList<Chat>()
    for (item in items) {
        if (item.isPinned) {
            pinned.add(item)
        } else {
            normal.add(item)
        }
    }
    
    // 非置顶按时间降序排序（简单冒泡）
    let n = normal.size
    var i: Int64 = 0
    while (i < n) {
        var j: Int64 = 0
        while (j < n - 1 - i) {
            if (normal[j].lastMessageTimestamp < normal[j + 1].lastMessageTimestamp) {
                let tmp = normal[j]
                normal[j] = normal[j + 1]
                normal[j + 1] = tmp
            }
            j += 1
        }
        i += 1
    }
    
    // 合并：置顶在前
    let result = ArrayList<Chat>()
    for (p in pinned) {
        result.add(p)
    }
    for (nm in normal) {
        result.add(nm)
    }
    return result
}

func formatTimestamp(timestamp: Int64): String {
    // 简单格式化：显示时间
    let now = DateTime.now().toUnixTimeStamp().toMilliseconds() / 1000
    let diff = now - timestamp

    if (diff < 60) {
        return "刚刚"
    } else if (diff < 3600) {
        return "${diff / 60}分钟前"
    } else if (diff < 86400) {
        return "${diff / 3600}小时前"
    } else {
        return "${diff / 86400}天前"
    }
}
