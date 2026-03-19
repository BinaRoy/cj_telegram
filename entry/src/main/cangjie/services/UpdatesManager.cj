package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.*
import ohos_app_cangjie_entry.core.storage.getAuthStorage
import ohos_app_cangjie_entry.models.Message
import std.collection.ArrayList
import std.collection.HashMap

/**
 * Phase R3: 更新管理器 — 中央调度服务
 * 
 * 职责:
 * 1. 接收 MTProtoClient 推送的 raw updates
 * 2. 按 constructor ID 分类识别更新类型
 * 3. 维护 seq/pts/qts 状态机
 * 4. 检测 gap 并自动触发 getDifference 补差
 * 5. 分发更新到各处理器 (CallService, ChatList, ChatRoom 等)
 * 
 * 对应 Telegram-iOS AccountStateManager + AccountStateSynchronizer
 */

// ==================== 更新类型分类 ====================

/**
 * 更新分类结果
 */
public class ClassifiedUpdate {
    public var updateType: String = "unknown"  // newMessage, deleteMessages, editMessage, readInbox, readOutbox, phoneCall, typing, other
    public var rawData: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var pts: Int32 = 0
    public var ptsCount: Int32 = 0
    public var seq: Int32 = 0
    public var seqStart: Int32 = 0
    public var date: Int32 = 0
    
    public init() {}
}

// ==================== 单例 ====================

private var _updatesManagerInstance: Option<UpdatesManager> = None

public func getUpdatesManager(): UpdatesManager {
    match (_updatesManagerInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = UpdatesManager()
            _updatesManagerInstance = Some(inst)
            return inst
    }
}

public class UpdatesManager {
    // 已知的同步状态
    private var currentPts: Int32 = 0
    private var currentQts: Int32 = 0
    private var currentDate: Int32 = 0
    private var currentSeq: Int32 = 0
    
    // 状态是否已初始化
    private var stateInitialized: Bool = false
    
    // 外部处理器回调
    private var _callHandler: Option<(Array<Byte>) -> Unit> = None
    private var _messageHandler: Option<(String, Array<Byte>) -> Unit> = None  // (updateType, data)
    private var _chatListRefreshHandler: Option<() -> Unit> = None
    // Phase R4: ChatRoom 新消息推送
    private var _chatRoomPushHandler: Option<(Message) -> Unit> = None
    // Phase R5: ChatRoom 编辑/删除推送
    private var _chatRoomEditHandler: Option<(Message) -> Unit> = None
    private var _chatRoomDeleteHandler: Option<(ArrayList<Int64>) -> Unit> = None
    // Phase R6: 已读状态推送
    private var _readInboxHandler: Option<(Int64, Int32, Int32) -> Unit> = None  // (peerId, maxId, unread)
    private var _readOutboxHandler: Option<(Int64, Int32) -> Unit> = None        // (peerId, maxId)
    // Phase R7: 输入指示推送
    private var _typingHandler: Option<(Int64) -> Unit> = None  // (userId)
    // Phase R8: 在线状态推送
    private var _userStatusHandler: Option<(Int64, Bool) -> Unit> = None  // (userId, isOnline)
    // Phase P5-15: 对话状态更新推送（pin/unread/mute）
    // callback(updateType, peerId, value): updateType="pin"|"unread"|"mute", value=true/false
    private var _dialogUpdateHandler: Option<(String, Int64, Bool) -> Unit> = None
    
    // Gap 计数器
    private var gapCount: Int32 = 0
    private let maxGapBeforeSync: Int32 = 3
    
    /**
     * 初始化：从 AuthStorage 加载同步状态
     */
    public func initialize(): Unit {
        let storage = getAuthStorage()
        if (storage.hasSyncState()) {
            let (pts, qts, date, seq) = storage.getSyncState()
            this.currentPts = pts
            this.currentQts = qts
            this.currentDate = date
            this.currentSeq = seq
            this.stateInitialized = true
            Hilog.info(0, "CjTelegram", "[UpdatesManager] Initialized from storage: pts=${pts}, qts=${qts}, date=${date}, seq=${seq}")
        } else {
            Hilog.info(0, "CjTelegram", "[UpdatesManager] No stored sync state, will initialize on first getState")
        }
    }
    
    /**
     * 更新同步状态 (由 R1 的 fetchAndStoreSyncState 或 R2 的 fetchDifference 调用后设置)
     */
    public func updateState(pts: Int32, qts: Int32, date: Int32, seq: Int32): Unit {
        this.currentPts = pts
        this.currentQts = qts
        this.currentDate = date
        this.currentSeq = seq
        this.stateInitialized = true
        
        // 同步写入 AuthStorage
        let storage = getAuthStorage()
        storage.saveSyncState(pts, qts, date, seq)
    }
    
    // ==================== 处理器注册 ====================
    
    /**
     * 注册通话更新处理器 (CallService)
     */
    public func setCallHandler(handler: (Array<Byte>) -> Unit): Unit {
        this._callHandler = Some(handler)
    }
    
    /**
     * 注册消息更新处理器 (ChatRoomViewModel)
     * callback(updateType, rawData) 其中 updateType = "newMessage" | "editMessage" | "deleteMessages"
     */
    public func setMessageHandler(handler: (String, Array<Byte>) -> Unit): Unit {
        this._messageHandler = Some(handler)
    }
    
    /**
     * 注册聊天列表刷新处理器 (ChatListViewModel)
     */
    public func setChatListRefreshHandler(handler: () -> Unit): Unit {
        this._chatListRefreshHandler = Some(handler)
    }
    
    /**
     * Phase R4: 注册 ChatRoom 新消息推送处理器
     * ChatRoomViewModel 注册此回调以接收实时新消息
     */
    public func setChatRoomPushHandler(handler: (Message) -> Unit): Unit {
        this._chatRoomPushHandler = Some(handler)
    }
    
    /**
     * Phase R5: 注册 ChatRoom 编辑消息推送处理器
     */
    public func setChatRoomEditHandler(handler: (Message) -> Unit): Unit {
        this._chatRoomEditHandler = Some(handler)
    }
    
    /**
     * Phase R5: 注册 ChatRoom 删除消息推送处理器
     */
    public func setChatRoomDeleteHandler(handler: (ArrayList<Int64>) -> Unit): Unit {
        this._chatRoomDeleteHandler = Some(handler)
    }
    
    /**
     * Phase R7: 注册输入指示处理器 (userId)
     */
    public func setTypingHandler(handler: (Int64) -> Unit): Unit {
        this._typingHandler = Some(handler)
    }
    
    /**
     * Phase R8: 注册在线状态处理器 (userId, isOnline)
     */
    public func setUserStatusHandler(handler: (Int64, Bool) -> Unit): Unit {
        this._userStatusHandler = Some(handler)
    }
    
    /**
     * Phase R6: 注册已读 Inbox 处理器 (peerId, maxId, stillUnread)
     */
    public func setReadInboxHandler(handler: (Int64, Int32, Int32) -> Unit): Unit {
        this._readInboxHandler = Some(handler)
    }
    
    /**
     * Phase R6: 注册已读 Outbox 处理器 (peerId, maxId)
     */
    public func setReadOutboxHandler(handler: (Int64, Int32) -> Unit): Unit {
        this._readOutboxHandler = Some(handler)
    }
    
    /**
     * Phase P5-15: 注册对话状态更新处理器 (updateType, peerId, value)
     * updateType: "pin" | "unread" | "mute"
     */
    public func setDialogUpdateHandler(handler: (String, Int64, Bool) -> Unit): Unit {
        this._dialogUpdateHandler = Some(handler)
    }

    /**
     * Phase R4: 取消 ChatRoom 推送处理器（离开聊天室时调用）
     */
    public func clearChatRoomPushHandler(): Unit {
        this._chatRoomPushHandler = None
        this._chatRoomEditHandler = None
        this._chatRoomDeleteHandler = None
    }
    
    // ==================== 核心入口: 处理 raw update ====================
    
    /**
     * 处理从 MTProtoClient 收到的 raw update 数据
     * 
     * 顶层构造器类型:
     * - updateShort#78d4dec1: 单个 update + date
     * - updateShortMessage#313bc7f8: 快捷新私聊消息
     * - updateShortChatMessage#4d6deea5: 快捷新群聊消息
     * - updateShortSentMessage#9015e101: 发送消息成功确认
     * - updates#74ae4240: 完整 updates (含 Vector<Update> + users + chats + date + seq)
     * - updatesCombined#725b04c3: 合并 updates (含 seqStart)
     * - updatesTooLong#e317af7e: 更新过多，需要 getDifference
     */
    public func handleRawUpdate(data: Array<Byte>): Unit {
        if (data.size < 4) { return }
        
        try {
            let d = TLDeserializer(data)
            let constructor = d.readUInt32()
            
            // gzip 解压递归
            if (constructor == 0x3072cfa1) {
                let compressedData = d.readBytes()
                let decompressed = decompress(compressedData)
                if (decompressed.size >= 4) {
                    handleRawUpdate(decompressed)
                }
                return
            }
            
            // updatesTooLong — 需要 getDifference
            if (constructor == 0xe317af7e) {
                Hilog.info(0, "CjTelegram", "[UpdatesManager] updatesTooLong received, triggering getDifference")
                triggerDifferenceSync()
                return
            }
            
            // updateShort — 单个 update
            if (constructor == 0x78d4dec1) {
                handleUpdateShort(d, data)
                return
            }
            
            // updateShortMessage — 快捷新私聊消息
            if (constructor == 0x313bc7f8) {
                handleUpdateShortMessage(d)
                return
            }
            
            // updateShortChatMessage — 快捷新群聊消息
            if (constructor == 0x4d6deea5) {
                handleUpdateShortChatMessage(d)
                return
            }
            
            // updateShortSentMessage — 发送确认
            if (constructor == 0x9015e101) {
                // 发送确认在 RealMessageService 中处理，这里不需要额外动作
                Hilog.info(0, "CjTelegram", "[UpdatesManager] updateShortSentMessage (handled by sender)")
                return
            }
            
            // updates — 完整更新包
            if (constructor == 0x74ae4240) {
                handleUpdates(d, data)
                return
            }
            
            // updatesCombined — 合并更新包
            if (constructor == 0x725b04c3) {
                handleUpdatesCombined(d, data)
                return
            }
            
            // 未知构造器 — 转发给已注册的处理器（向后兼容 CallService）
            Hilog.info(0, "CjTelegram", "[UpdatesManager] Unknown update constructor: 0x${UInt32ToHex(constructor)}")
            forwardToCallHandler(data)
            
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[UpdatesManager] Error handling update: ${e}")
            // 回退：转发给 CallService 做字节扫描
            forwardToCallHandler(data)
        }
    }
    
    // ==================== 各类更新处理 ====================
    
    /**
     * updateShort#78d4dec1 update:Update date:int
     */
    private func handleUpdateShort(d: TLDeserializer, rawData: Array<Byte>): Unit {
        // 读 inner update constructor
        let innerCtor = d.readUInt32()
        Hilog.info(0, "CjTelegram", "[UpdatesManager] updateShort inner: 0x${UInt32ToHex(innerCtor)}")
        
        // 通话相关 update — 转发给 CallService + 标记通话记录需要刷新
        if (innerCtor == 0xab0f6b1e || // updatePhoneCall
            innerCtor == 0x2661BF09) {  // updatePhoneCallSignalingData
            forwardToCallHandler(rawData)
            markCallHistoryNeedsRefresh()
            return
        }
        
        // Phase R7: typing in updateShort
        if (innerCtor == 0xc01e857f) {
            // updateUserTyping: flags + user_id + action
            let _ = d.readInt32()  // flags
            let typUserId = d.readInt64()
            Hilog.info(0, "CjTelegram", "[UpdatesManager] updateShort typing: userId=${typUserId}")
            notifyUserTyping(typUserId)
            return
        }
        
        // Phase P5-15: updateDialogPinned in updateShort
        if (innerCtor == 0x6e6fe51c) {
            let pinFlags = d.readInt32()
            let isPinned = (pinFlags & 1) != 0
            if ((pinFlags & 2) != 0) { let _ = d.readInt32() }  // folder_id
            let peerId = parseDialogPeerGetId(d)
            if (peerId > 0) {
                notifyDialogUpdate("pin", peerId, isPinned)
            }
            return
        }

        // Phase P5-15: updateDialogUnreadMark in updateShort
        if (innerCtor == 0xe16459c3) {
            let unreadFlags = d.readInt32()
            let isUnread = (unreadFlags & 1) != 0
            let peerId = parseDialogPeerGetId(d)
            if (peerId > 0) {
                notifyDialogUpdate("unread", peerId, isUnread)
            }
            return
        }

        // Phase P5-15: updateNotifySettings in updateShort
        if (innerCtor == 0xbec268ef) {
            let npCtor = d.readUInt32()
            var notifyPeerId: Int64 = 0
            if (npCtor == 0x9fd40bd8) {
                let peer = PeerResponse.deserializeBoxed(d)
                notifyPeerId = peer.id
            }
            // Skip PeerNotifySettings — just trigger refresh
            if (notifyPeerId > 0) {
                notifyDialogUpdate("mute", notifyPeerId, true)
            }
            return
        }

        // 其他 update — 通知刷新
        notifyChatListRefresh()
    }
    
    /**
     * updateShortMessage#313bc7f8 — 新私聊消息（不含完整 Message 对象）
     * flags:# out:flags.1?true mentioned:flags.4?true media_unread:flags.5?true silent:flags.13?true
     * id:int user_id:long message:string pts:int pts_count:int date:int
     * fwd_from:flags.2?MessageFwdHeader via_bot_id:flags.11?long 
     * reply_to:flags.3?MessageReplyHeader entities:flags.7?Vector<MessageEntity>
     * ttl_period:flags.25?int
     */
    private func handleUpdateShortMessage(d: TLDeserializer): Unit {
        let flags = d.readInt32()
        let _id = d.readInt32()
        let _userId = d.readInt64()
        let _message = d.readString()
        let pts = d.readInt32()
        let ptsCount = d.readInt32()
        let date = d.readInt32()
        
        Hilog.info(0, "CjTelegram", "[UpdatesManager] updateShortMessage: id=${_id}, pts=${pts}, ptsCount=${ptsCount}")
        
        // 更新 pts
        if (pts > 0) {
            checkAndUpdatePts(pts, ptsCount)
        }
        if (date > this.currentDate) {
            this.currentDate = date
        }
        
        // 通知聊天列表刷新
        notifyChatListRefresh()
    }
    
    /**
     * updateShortChatMessage#4d6deea5 — 新群聊消息
     */
    private func handleUpdateShortChatMessage(d: TLDeserializer): Unit {
        let flags = d.readInt32()
        let _id = d.readInt32()
        let _fromId = d.readInt64()
        let _chatId = d.readInt64()
        let _message = d.readString()
        let pts = d.readInt32()
        let ptsCount = d.readInt32()
        let date = d.readInt32()
        
        Hilog.info(0, "CjTelegram", "[UpdatesManager] updateShortChatMessage: id=${_id}, pts=${pts}, ptsCount=${ptsCount}")
        
        if (pts > 0) {
            checkAndUpdatePts(pts, ptsCount)
        }
        if (date > this.currentDate) {
            this.currentDate = date
        }
        
        notifyChatListRefresh()
    }
    
    /**
     * updates#74ae4240 — 完整更新包
     * updates:Vector<Update> users:Vector<User> chats:Vector<Chat> date:int seq:int
     * 
     * Phase R4: 解析 Vector<Update> 提取 updateNewMessage
     */
    private func handleUpdates(d: TLDeserializer, rawData: Array<Byte>): Unit {
        // 先转发给 CallService（它会扫描通话相关的 update）
        forwardToCallHandler(rawData)
        
        // 解析 updates Vector
        let newTLMessages = ArrayList<TLMessage>()
        let editedTLMessages = ArrayList<TLMessage>()  // Phase R5
        let deletedMessageIds = ArrayList<Int32>()      // Phase R5
        var hasNewMessages = false
        
        try {
            let vecCtor = d.readUInt32()
            if (vecCtor == TLConstructors.VECTOR) {
                let count = d.readInt32()
                for (_i in 0..Int64(count)) {
                    let updateCtor = d.readUInt32()
                    
                    // updateNewMessage#1f2b0afd message:Message pts:int pts_count:int
                    if (updateCtor == 0x1f2b0afd) {
                        let msg = TLMessage.deserializeBoxed(d)
                        let pts = d.readInt32()
                        let ptsCount = d.readInt32()
                        if (msg.id != 0) {
                            newTLMessages.add(msg)
                            hasNewMessages = true
                        }
                        checkAndUpdatePts(pts, ptsCount)
                        continue
                    }
                    
                    // updateEditMessage#e40370a3 message:Message pts:int pts_count:int
                    // Phase R5: 捕获编辑的消息
                    if (updateCtor == 0xe40370a3) {
                        let editMsg = TLMessage.deserializeBoxed(d)
                        let pts = d.readInt32()
                        let ptsCount = d.readInt32()
                        if (editMsg.id != 0) {
                            editedTLMessages.add(editMsg)
                        }
                        checkAndUpdatePts(pts, ptsCount)
                        continue
                    }
                    
                    // updateDeleteMessages#a20db0e5 messages:Vector<int> pts:int pts_count:int
                    // Phase R5: 捕获删除的消息 ID
                    if (updateCtor == 0xa20db0e5) {
                        let innerVec = d.readUInt32()
                        if (innerVec == TLConstructors.VECTOR) {
                            let delCount = d.readInt32()
                            for (_j in 0..Int64(delCount)) {
                                let delId = d.readInt32()
                                deletedMessageIds.add(delId)
                            }
                        }
                        let pts = d.readInt32()
                        let ptsCount = d.readInt32()
                        checkAndUpdatePts(pts, ptsCount)
                        continue
                    }
                    
                    // updateReadHistoryInbox#9c974fdf
                    // Phase R6: 捕获已读状态 — 对方阅读了我发的消息
                    if (updateCtor == 0x9c974fdf) {
                        let flags = d.readInt32()
                        if ((flags & 1) != 0) { let _ = d.readInt32() }  // folder_id
                        let peer = PeerResponse.deserializeBoxed(d)
                        let maxId = d.readInt32()
                        let stillUnread = d.readInt32()
                        let pts = d.readInt32()
                        let ptsCount = d.readInt32()
                        checkAndUpdatePts(pts, ptsCount)
                        Hilog.info(0, "CjTelegram", "[UpdatesManager] ReadInbox: peer=${peer.id}, maxId=${maxId}, unread=${stillUnread}")
                        notifyReadInbox(peer.id, maxId, stillUnread)
                        continue
                    }
                    
                    // updateReadHistoryOutbox#2f2f21bf
                    // Phase R6: 对方读了我发的消息 → 双勾变蓝
                    if (updateCtor == 0x2f2f21bf) {
                        let peer = PeerResponse.deserializeBoxed(d)
                        let maxId = d.readInt32()
                        let pts = d.readInt32()
                        let ptsCount = d.readInt32()
                        checkAndUpdatePts(pts, ptsCount)
                        Hilog.info(0, "CjTelegram", "[UpdatesManager] ReadOutbox: peer=${peer.id}, maxId=${maxId}")
                        notifyReadOutbox(peer.id, maxId)
                        continue
                    }
                    
                    // Phase R7: updateUserTyping#c01e857f flags:# user_id:long action:SendMessageAction
                    if (updateCtor == 0xc01e857f) {
                        let typFlags = d.readInt32()
                        let typUserId = d.readInt64()
                        let actionCtor = d.readUInt32()
                        // sendMessageTypingAction = 0x16bf744e (no fields)
                        // 其他 action 类型可能有额外字段，但最常见的 typing 无额外数据
                        if (actionCtor != 0x16bf744e && actionCtor != 0xfd5ec8f5) {
                            // 非 typing/cancel → 可能有未知字段，停止
                            break
                        }
                        Hilog.info(0, "CjTelegram", "[UpdatesManager] UserTyping: userId=${typUserId}")
                        notifyUserTyping(typUserId)
                        continue
                    }
                    
                    // Phase R8: updateUserStatus#e5bdf8de user_id:long status:UserStatus
                    if (updateCtor == 0xe5bdf8de) {
                        let statusUserId = d.readInt64()
                        let statusCtor = d.readUInt32()
                        // userStatusOnline#edb93949 expires:int
                        if (statusCtor == 0xedb93949) {
                            let _ = d.readInt32()  // expires
                            notifyUserStatus(statusUserId, true)
                        }
                        // userStatusOffline#008c703f was_online:int
                        if (statusCtor == 0x008c703f) {
                            let _ = d.readInt32()  // was_online
                            notifyUserStatus(statusUserId, false)
                        }
                        // userStatusEmpty = 0x09d05049 — no fields
                        // userStatusRecently etc — no extra fields we care about
                        continue
                    }
                    
                    // updatePhoneCall#ab0f6b1e phone_call:PhoneCall — 通话信令
                    // updatePhoneCallSignalingData#2661bf09 — 通话数据
                    if (updateCtor == 0xab0f6b1e || updateCtor == 0x2661BF09) {
                        // 已在 handleUpdates 开头通过 forwardToCallHandler 处理
                        // 标记通话记录需要刷新
                        markCallHistoryNeedsRefresh()
                        // 跳过此 update 的剩余字段 — 无法安全解析，停止向量解析
                        break
                    }
                    
                    // Phase P5-15: updateDialogPinned#6e6fe51c
                    // flags:# pinned:flags.0?true folder_id:flags.1?int peer:DialogPeer
                    if (updateCtor == 0x6e6fe51c) {
                        let pinFlags = d.readInt32()
                        let isPinned = (pinFlags & 1) != 0
                        if ((pinFlags & 2) != 0) { let _ = d.readInt32() }  // folder_id
                        let peerId = parseDialogPeerGetId(d)
                        if (peerId > 0) {
                            notifyDialogUpdate("pin", peerId, isPinned)
                        }
                        continue
                    }

                    // Phase P5-15: updateDialogUnreadMark#e16459c3
                    // flags:# unread:flags.0?true peer:DialogPeer
                    if (updateCtor == 0xe16459c3) {
                        let unreadFlags = d.readInt32()
                        let isUnread = (unreadFlags & 1) != 0
                        let peerId = parseDialogPeerGetId(d)
                        if (peerId > 0) {
                            notifyDialogUpdate("unread", peerId, isUnread)
                        }
                        continue
                    }

                    // Phase P5-15: updateNotifySettings#bec268ef
                    // peer:NotifyPeer settings:PeerNotifySettings
                    if (updateCtor == 0xbec268ef) {
                        // NotifyPeer: notifyPeer#9fd40bd8 peer:Peer | notifyUsers#b4c83b4c | notifyChats#c007cec3 | notifyBroadcasts#d612e8ef
                        let npCtor = d.readUInt32()
                        var notifyPeerId: Int64 = 0
                        if (npCtor == 0x9fd40bd8) {
                            // notifyPeer#9fd40bd8 peer:Peer
                            let peer = PeerResponse.deserializeBoxed(d)
                            notifyPeerId = peer.id
                        }
                        // PeerNotifySettings#99622c0c flags:# ... 
                        let nsCtor = d.readUInt32()
                        if (nsCtor == 0x99622c0c) {
                            let nsFlags = d.readInt32()
                            if ((nsFlags & 1) != 0) { let _ = d.readBool() }  // show_previews
                            if ((nsFlags & 2) != 0) { let _ = d.readBool() }  // silent
                            if ((nsFlags & 4) != 0) { let _ = d.readInt32() }  // mute_until
                            // Check mute state: if mute_until > 0, it's muted
                            let isMuted = (nsFlags & 4) != 0
                            if (notifyPeerId > 0) {
                                notifyDialogUpdate("mute", notifyPeerId, isMuted)
                            }
                            // Skip remaining optional fields
                            if ((nsFlags & 8) != 0) { let _ = d.readUInt32() }  // ios_sound (NotificationSound)
                            if ((nsFlags & 16) != 0) { let _ = d.readUInt32() }  // android_sound
                            if ((nsFlags & 32) != 0) { let _ = d.readUInt32() }  // other_sound
                        }
                        // Even if we can't fully parse, we triggered the refresh
                        continue
                    }

                    // 未知 update 类型 — 无法安全跳过，停止解析
                    Hilog.info(0, "CjTelegram", "[UpdatesManager] Unknown update 0x${UInt32ToHex(updateCtor)} in updates vector, stopping parse")
                    break
                }
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[UpdatesManager] Error parsing updates vector: ${e}")
        }
        
        // 处理新消息
        if (hasNewMessages) {
            Hilog.info(0, "CjTelegram", "[UpdatesManager] Got ${newTLMessages.size} new messages from updates")
            dispatchNewMessages(newTLMessages)
        }
        
        // Phase R5: 处理编辑消息
        if (!editedTLMessages.isEmpty()) {
            Hilog.info(0, "CjTelegram", "[UpdatesManager] Got ${editedTLMessages.size} edited messages")
            dispatchEditedMessages(editedTLMessages)
        }
        
        // Phase R5: 处理删除消息
        if (!deletedMessageIds.isEmpty()) {
            Hilog.info(0, "CjTelegram", "[UpdatesManager] Got ${deletedMessageIds.size} deleted messages")
            dispatchDeletedMessages(deletedMessageIds)
        }
        
        notifyChatListRefresh()
    }
    
    /**
     * updatesCombined — 类似 updates 但有 seqStart
     */
    private func handleUpdatesCombined(d: TLDeserializer, rawData: Array<Byte>): Unit {
        forwardToCallHandler(rawData)
        Hilog.info(0, "CjTelegram", "[UpdatesManager] updatesCombined received, triggering refresh")
        notifyChatListRefresh()
    }
    
    // ==================== pts/seq 状态机 ====================
    
    /**
     * 检查 pts 连续性并更新
     * 如果 newPts != currentPts + ptsCount → gap detected
     */
    private func checkAndUpdatePts(newPts: Int32, ptsCount: Int32): Unit {
        if (!this.stateInitialized) {
            this.currentPts = newPts
            return
        }
        
        let expectedPts = this.currentPts + ptsCount
        if (newPts == expectedPts) {
            // 连续，正常更新
            this.currentPts = newPts
            this.gapCount = 0
        } else if (newPts > expectedPts) {
            // Gap 检测到: 缺少 update
            this.gapCount += 1
            Hilog.info(0, "CjTelegram", "[UpdatesManager] PTS gap detected: expected ${expectedPts}, got ${newPts} (gap #${this.gapCount})")
            this.currentPts = newPts
            
            if (this.gapCount >= this.maxGapBeforeSync) {
                Hilog.info(0, "CjTelegram", "[UpdatesManager] Too many gaps (${this.gapCount}), triggering getDifference")
                triggerDifferenceSync()
                this.gapCount = 0
            }
        } else {
            // newPts < expectedPts: 重复 update, 忽略
            Hilog.info(0, "CjTelegram", "[UpdatesManager] Duplicate update ignored: pts=${newPts}, current=${this.currentPts}")
        }
        
        // 持久化
        let storage = getAuthStorage()
        storage.saveSyncState(this.currentPts, this.currentQts, this.currentDate, this.currentSeq)
    }
    
    /**
     * 触发 getDifference 同步
     */
    private func triggerDifferenceSync(): Unit {
        Hilog.info(0, "CjTelegram", "[UpdatesManager] Triggering getDifference sync...")
        let chatListService = getRealChatListService()
        let newMsgs = chatListService.fetchDifference()
        if (newMsgs.size > 0) {
            Hilog.info(0, "CjTelegram", "[UpdatesManager] getDifference returned ${newMsgs.size} new messages")
        }
        // 刷新状态
        let storage = getAuthStorage()
        if (storage.hasSyncState()) {
            let (pts, qts, date, seq) = storage.getSyncState()
            this.currentPts = pts
            this.currentQts = qts
            this.currentDate = date
            this.currentSeq = seq
        }
        notifyChatListRefresh()
    }
    
    // ==================== 分发回调 ====================
    
    private func forwardToCallHandler(data: Array<Byte>): Unit {
        match (this._callHandler) {
            case Some(handler) => handler(data)
            case None => ()
        }
    }
    
    /**
     * 标记通话记录需要刷新
     * 当检测到通话相关 update（updatePhoneCall、通话 service message）时调用
     * CallHistoryPage 的同步循环会检测此标志并从 API 重新加载
     */
    private func markCallHistoryNeedsRefresh(): Unit {
        try {
            let callService = getCallService()
            callService.markCallHistoryRefresh()
        } catch (_e: Exception) {}
    }
    
    private func notifyChatListRefresh(): Unit {
        match (this._chatListRefreshHandler) {
            case Some(handler) => handler()
            case None => ()
        }
    }
    
    // ==================== Phase R4: 新消息分发 ====================
    
    /**
     * 将 TLMessage 列表转换为 Message 并分发到活跃的 ChatRoom
     */
    private func dispatchNewMessages(tlMessages: ArrayList<TLMessage>): Unit {
        if (tlMessages.isEmpty()) { return }
        
        let msgService = getRealMessageService()
        let currentUserId = getCurrentUserId()
        let selectedChatId = getSelectedChatId()
        
        for (tlMsg in tlMessages) {
            // 检查是否是通话服务消息 — 触发通话记录刷新
            if (tlMsg.callId != 0 || tlMsg.mediaType == "phone_call") {
                Hilog.info(0, "CjTelegram", "[UpdatesManager] Phone call service message detected in updateNewMessage, triggering call history refresh")
                markCallHistoryNeedsRefresh()
            }
            
            // 转换 TLMessage → Message
            let userNames = HashMap<Int64, String>()
            let msg = msgService.parseMessage(tlMsg, currentUserId, userNames)
            
            // 检查是否属于当前打开的聊天
            // 私聊: msg 的 peer 是对方 userId（接收方）或自己（发送方）
            // 群聊: msg 的 peer 是 chatId
            let msgPeerId = this.extractPeerIdFromTLMessage(tlMsg)
            
            if (msgPeerId == selectedChatId && selectedChatId > 0) {
                // 推送到活跃 ChatRoom
                match (this._messageHandler) {
                    case Some(handler) => handler("newMessage", Array<Byte>(0, repeat: 0))
                    case None => ()
                }
                
                // 直接调用 ChatRoomViewModel 的 push 方法
                match (this._chatRoomPushHandler) {
                    case Some(handler) => handler(msg)
                    case None => ()
                }
                
                let pushMsgId = msg.id
                Hilog.info(0, "CjTelegram", "[UpdatesManager] Dispatched new message to active chat: id=${pushMsgId}")
            } else {
                Hilog.info(0, "CjTelegram", "[UpdatesManager] New message for chat ${msgPeerId}, active chat is ${selectedChatId}")
            }
        }
    }
    
    /**
     * 从 TLMessage 提取 peer ID（对话 ID）
     * 
     * peerId 是消息所属对话的 peer:
     * - user: peerId.id 是对方 userId
     * - chat: peerId.id 是 chatId
     * - channel: peerId.id 是 channelId
     */
    private func extractPeerIdFromTLMessage(tlMsg: TLMessage): Int64 {
        return tlMsg.peerId.id
    }
    
    // ==================== Phase R6: 已读状态分发 ====================
    
    private func notifyReadInbox(peerId: Int64, maxId: Int32, stillUnread: Int32): Unit {
        match (this._readInboxHandler) {
            case Some(handler) => handler(peerId, maxId, stillUnread)
            case None => ()
        }
        // 也通知聊天列表刷新未读计数
        notifyChatListRefresh()
    }
    
    private func notifyReadOutbox(peerId: Int64, maxId: Int32): Unit {
        match (this._readOutboxHandler) {
            case Some(handler) => handler(peerId, maxId)
            case None => ()
        }
    }
    
    // ==================== Phase R7/R8: typing + status 分发 ====================
    
    private func notifyUserTyping(userId: Int64): Unit {
        match (this._typingHandler) {
            case Some(handler) => handler(userId)
            case None => ()
        }
    }
    
    private func notifyUserStatus(userId: Int64, isOnline: Bool): Unit {
        match (this._userStatusHandler) {
            case Some(handler) => handler(userId, isOnline)
            case None => ()
        }
    }
    
    // ==================== Phase P5-15: 对话状态分发 ====================

    private func notifyDialogUpdate(updateType: String, peerId: Int64, value: Bool): Unit {
        Hilog.info(0, "CjTelegram", "[UpdatesManager] DialogUpdate: type=${updateType}, peerId=${peerId}, value=${value}")
        match (this._dialogUpdateHandler) {
            case Some(handler) => handler(updateType, peerId, value)
            case None => ()
        }
        // 同时触发聊天列表刷新
        notifyChatListRefresh()
    }

    /**
     * Phase P5-15: 跳过 DialogPeer (boxed)
     * dialogPeer#e56dbf05 peer:Peer → return peerId
     * dialogPeerFolder#514519e2 folder_id:int → return 0
     */
    private func parseDialogPeerGetId(d: TLDeserializer): Int64 {
        let ctor = d.readUInt32()
        if (ctor == 0xe56dbf05) {
            // dialogPeer#e56dbf05 peer:Peer
            let peer = PeerResponse.deserializeBoxed(d)
            return peer.id
        }
        if (ctor == 0x514519e2) {
            // dialogPeerFolder#514519e2 folder_id:int
            let _ = d.readInt32()
            return 0
        }
        return 0
    }

    // ==================== Phase R5: 编辑/删除分发 ====================
    
    /**
     * 将编辑的 TLMessage 转换为 Message 并推送到活跃的 ChatRoom
     */
    private func dispatchEditedMessages(tlMessages: ArrayList<TLMessage>): Unit {
        let msgService = getRealMessageService()
        let currentUserId = getCurrentUserId()
        let selectedChatId = getSelectedChatId()
        
        for (tlMsg in tlMessages) {
            let userNames = HashMap<Int64, String>()
            let msg = msgService.parseMessage(tlMsg, currentUserId, userNames)
            
            let msgPeerId = extractPeerIdFromTLMessage(tlMsg)
            if (msgPeerId == selectedChatId && selectedChatId > 0) {
                match (this._chatRoomEditHandler) {
                    case Some(handler) => handler(msg)
                    case None => ()
                }
            }
        }
    }
    
    /**
     * 推送删除的消息 ID 到活跃的 ChatRoom
     */
    private func dispatchDeletedMessages(ids: ArrayList<Int32>): Unit {
        let idList = ArrayList<Int64>()
        for (id in ids) { idList.add(Int64(id)) }
        
        match (this._chatRoomDeleteHandler) {
            case Some(handler) => handler(idList)
            case None => ()
        }
    }
    
    // ==================== 状态查询 ====================
    
    public func getCurrentPts(): Int32 { return this.currentPts }
    public func getCurrentQts(): Int32 { return this.currentQts }
    public func getCurrentDate(): Int32 { return this.currentDate }
    public func getCurrentSeq(): Int32 { return this.currentSeq }
    public func isInitialized(): Bool { return this.stateInitialized }
    public func getGapCount(): Int32 { return this.gapCount }

    /**
     * Phase P4-11: Public method to force a getDifference sync.
     * Called from SettingsBackendPage "Sync Now" button.
     */
    public func forceDifference(): Unit {
        this.triggerDifferenceSync()
    }
}
