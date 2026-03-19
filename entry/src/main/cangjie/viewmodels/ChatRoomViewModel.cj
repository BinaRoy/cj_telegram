package ohos_app_cangjie_entry.viewmodels

import kit.ArkUI.*
import kit.PerformanceAnalysisKit.Hilog
import ohos.arkui.state_macro_manage.*
import std.collection.*
import std.sync.*
import ohos_app_cangjie_entry.models.*
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.core.mtproto.*
import kit.CoreFileKit.*
/**
 * 聊天详情 ViewModel（Phase A5 增强版）
 * 
 * 对应 TelegramHarmony ChatViewModel.ets (457 行)
 * 
 * 新增功能:
 * - 新消息轮询（3s 间隔）— 实时显示新消息
 * - 回复消息状态管理，
 * - 编辑消息状态管理
 * - 服务端删除消息
 * - 服务端编辑消息
 * - 服务端转发消息
 */
@Observed
public class ChatRoomViewModel {
    // ==================== 基础状态 ====================
    
    @Publish public var chatId: Int64 = 0
    @Publish public var chatName: String = ""
    @Publish public var peerType: String = "user"
    @Publish public var messageList: ArrayList<Message> = ArrayList<Message>()
    @Publish public var inputText: String = ""
    @Publish public var isLoading: Bool = false
    @Publish public var hasMoreHistory: Bool = true
    @Publish public var currentUserId: Int64 = 1
    
    // ==================== Phase A5: 回复状态 ====================
    
    // 正在回复的消息 ID（0 = 非回复模式）
    @Publish public var replyToMsgId: Int64 = 0
    // 回复预览文本
    @Publish public var replyToText: String = ""
    // 回复预览发送者名称
    @Publish public var replyToSenderName: String = ""
    
    // ==================== Phase A5: 编辑状态 ====================
    
    // 正在编辑的消息 ID（0 = 非编辑模式）
    @Publish public var editingMsgId: Int64 = 0
    // 编辑中的原始文本
    @Publish public var editingOriginalText: String = ""
    
    // ==================== Phase Q10: 置顶消息 ====================
    
    @Publish public var pinnedMessageId: Int64 = 0
    @Publish public var pinnedMessageText: String = ""

    // ==================== 内部状态（非 @Publish）====================
    
    private var messageIdCounter: Int64 = 100
    public var scrollerRef: Option<Scroller> = None
    
    // Phase A5: 轮询控制
    private var _pollingActive: Bool = false
    // 暂停标志：sendMessage 等操作使用 MTProto 时设为 true，polling 暂停等待
    private var _pollingPaused: Bool = false
    // 轮询忙标志：在实际执行 MTProto 请求期间为 true
    // onBackPressed 需等待此标志为 false，避免并发 MTProto 访问
    private var _pollingBusy: Bool = false
    
    // 照片路径缓存：photoId → "file://..." 路径
    // 避免 polling 创建新 Message 对象时丢失已下载的 photoLocalPath
    private var photoPathCache: HashMap<Int64, String> = HashMap<Int64, String>()
    
    // Phase P5-11: 对方已读到的最大消息 ID（用于蓝色双勾显示）
    private var _readOutboxMaxId: Int32 = 0
    
    /**
     * 查询轮询是否正在执行 MTProto 请求
     * onBackPressed 使用此方法等待轮询完成后再执行 markAsRead / getDialogs
     */
    public func isPollingBusy(): Bool {
        return this._pollingBusy
    }
    
    // ==================== 初始化 ====================

    public func initChatRoom(chatId: Int64, chatName: String) {
        this.chatId = chatId
        this.chatName = chatName
        this.loadMessages()
    }

    public func initChatRoomWithPeer(chatId: Int64, chatName: String, peerType: String) {
        this.chatId = chatId
        this.chatName = chatName
        this.peerType = peerType
        let realUserId = getCurrentUserId()
        if (realUserId != 0) {
            this.currentUserId = realUserId
        }
        // Phase P5-11: 加载 readOutboxMaxId 缓存 + 注册实时回调
        this._readOutboxMaxId = getReadOutboxMaxId(chatId)
        this.registerReadOutboxHandler()
        this.loadMessages()
        // Phase A5: 加载完成后启动轮询
        this.startPolling()
    }

    // ==================== Phase A5: 新消息轮询 ====================
    
    /**
     * 启动新消息轮询（3s 间隔）
     * 
     * 参照 TelegramHarmony ChatViewModel.ets 的 polling 机制：
     * - 使用 merge 模式：只追加新消息，不替换整个列表
     * - 保护已有消息数据（包括已下载的照片路径）
     * - 使用 _pollingBusy 标志防止并发 MTProto 访问
     */
    public func startPolling() {
        if (this._pollingActive) { return }
        this._pollingActive = true
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        spawn {
            // Phase R10: 降级为 10s 备用轮询（实时更新由 UpdatesManager 推送）
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Message polling started (10s backup interval)")
            // 等待初始加载完成（loadMessages 完成后 isLoading=false）
            while (this._pollingActive && this.isLoading) {
                sleep(Duration.millisecond * 500)
            }
            while (this._pollingActive) {
                sleep(Duration.second * 10)
                if (!this._pollingActive) { break }
                // 如果 sendMessage 等操作正在使用 MTProto，跳过这个周期
                if (this._pollingPaused || this.isLoading) { continue }
                this._pollingBusy = true
                try {
                    let messageService = getRealMessageService()
                    let historyResponse = messageService.getHistory(
                        peerTypeCopy,
                        chatIdCopy,
                        limit: 30
                    )
                    
                    if (historyResponse.messages.size > 0) {
                        let serverLatestId = Int64(historyResponse.messages[0].id)
                        var localLatestId: Int64 = 0
                        if (!this.messageList.isEmpty()) {
                            localLatestId = this.messageList[this.messageList.size - 1].id
                        }
                        
                        if (serverLatestId != localLatestId) {
                            let serverMessages = this.convertTLMessages(historyResponse)
                            
                            // 构建现有消息 ID 集合
                            let existingIds = HashMap<Int64, Bool>()
                            for (m in this.messageList) { existingIds[m.id] = true }
                            
                            // 找出真正的新消息（不在现有列表中的）
                            let newMessages = ArrayList<Message>()
                            for (m in serverMessages) {
                                if (!existingIds.contains(m.id)) {
                                    newMessages.add(m)
                                }
                            }
                            
                            if (!newMessages.isEmpty()) {
                                let updatedList = ArrayList<Message>()
                                for (m in this.messageList) { updatedList.add(m) }
                                for (m in newMessages) { updatedList.add(m) }
                                launch { this.messageList = updatedList }
                                
                                this.downloadPhotosForMessages(newMessages)
                                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Polling: merged ${newMessages.size} new messages (total: ${updatedList.size})")
                            }
                        }
                    }
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Polling error: ${e}")
                }
                this._pollingBusy = false
            }
            this._pollingBusy = false
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Message polling stopped")
        }
    }
    
    /**
     * 停止轮询
     */
    public func stopPolling() {
        this._pollingActive = false
    }

    // ==================== 加载消息 ====================

    public func loadMessages() {
        this.isLoading = true
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        
        spawn {
            // 等待 ChatList 轮询完成（避免并发 MTProto 访问）
            match (getChatListVM()) {
                case Some(clvm) =>
                    var waitCount = 0
                    while (clvm.isPollingInProgress() && waitCount < 30) {
                        sleep(Duration.millisecond * 100)
                        waitCount += 1
                    }
                    if (waitCount > 0) {
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Waited ${waitCount * 100}ms for ChatList polling to finish")
                    }
                case None => ()
            }
            try {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Loading messages for chatId=${chatIdCopy}")
                let messageService = getRealMessageService()
                let historyResponse = messageService.getHistory(
                    peerTypeCopy,
                    chatIdCopy,
                    limit: 30
                )
                
                let messages = this.convertTLMessages(historyResponse)
                
                var foundName = ""
                for (user in historyResponse.users) {
                    if (user.accessHash != 0) {
                        messageService.cacheUserAccessHash(user.id, user.accessHash)
                    }
                    if (user.id == chatIdCopy && this.chatName.startsWith("User ")) {
                        var realName = user.firstName
                        if (user.lastName.size > 0) { realName = realName + " " + user.lastName }
                        if (realName.size > 0) {
                            foundName = realName
                            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Updated chatName to: ${realName}")
                        }
                    }
                }
                for (chat in historyResponse.chats) {
                    if (chat.isChannel && chat.accessHash != 0) {
                        messageService.cacheChannelAccessHash(chat.id, chat.accessHash)
                    }
                    if (chat.id == chatIdCopy && this.chatName.startsWith("Chat ")) {
                        if (chat.title.size > 0) {
                            foundName = chat.title
                            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Updated chatName to: ${chat.title}")
                        }
                    }
                }

                let nameToUpdate = foundName
                let hasMore = historyResponse.messages.size >= 30
                launch {
                    if (nameToUpdate.size > 0) { this.chatName = nameToUpdate }
                    this.messageList = messages
                    this.hasMoreHistory = hasMore
                }
                
                Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] About to call downloadPhotosForMessages from loadMessages, msgs=${messages.size}")
                this.downloadPhotosForMessages(messages)
                Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] downloadPhotosForMessages returned from loadMessages")
                launch { this.isLoading = false }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Failed to load messages: ${e}")
                launch { this.isLoading = false }
            }
        }
    }
    
    /**
     * 将 TL 消息转换为 UI Message 列表
     * 
     * Phase Q1: 委托给 RealMessageService.parseMessages() 统一解析管线。
     * ViewModel 仅负责传入 photoPathCache 用于恢复已下载路径。
     */
    private func convertTLMessages(historyResponse: MessagesHistoryResponse): ArrayList<Message> {
        let messages = getRealMessageService().parseMessages(
            historyResponse,
            this.currentUserId,
            this.photoPathCache
        )
        // Phase P5-11: 应用已读回执状态到消息列表
        this.applyReadOutboxStatusToMessages(messages)
        return messages
    }

    /**
     * 为消息列表中的照片消息同步下载照片（必须在 spawn 内调用）
     * 下载完成后更新 Message.photoLocalPath 并刷新列表触发 UI 更新
     * 注意：此函数不会创建新线程，调用者必须保证已在后台线程中
     */
    private func downloadPhotosForMessages(messages: ArrayList<Message>) {
        Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] downloadPhotosForMessages called, msgs=${messages.size}, pollingActive=${this._pollingActive}")
        
        var photoMsgCount: Int64 = 0
        for (msg in messages) {
            if (msg.photoId != 0) { photoMsgCount += 1 }
        }
        Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] msgs with photoId>0: ${photoMsgCount}")
        
        let photosToDownload = ArrayList<Message>()
        let filesDir = getAppFilesDir()
        if (filesDir.isEmpty()) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] filesDir is EMPTY, skip photo download")
            return
        }
        Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] filesDir=${filesDir}")
        let photoDir = filesDir + "/photos"
        try { FileIo.mkdir(photoDir) } catch (_e: Exception) {}
        
        for (msg in messages) {
            if (msg.photoId != 0 && msg.photoLocalPath.isEmpty()) {
                let filePathM = photoDir + "/photo_${msg.photoId}_m.jpg"
                let filePathOld = photoDir + "/photo_${msg.photoId}.jpg"
                var fileExists = false
                var foundPath = ""
                try { fileExists = FileIo.access(filePathM) } catch (_e: Exception) {}
                if (fileExists) {
                    foundPath = filePathM
                } else {
                    try { fileExists = FileIo.access(filePathOld) } catch (_e2: Exception) {}
                    if (fileExists) {
                        foundPath = filePathOld
                    }
                }
                if (foundPath.size > 0) {
                    let localUri = "file://" + foundPath
                    msg.photoLocalPath = localUri
                    this.photoPathCache[msg.photoId] = localUri
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] Disk cache hit: photoId=${msg.photoId} → ${foundPath}")
                } else {
                    photosToDownload.add(msg)
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] Need download: photoId=${msg.photoId}, accessHash=${msg.photoAccessHash}, fileRef=${msg.photoFileReference.size}B")
                }
            } else if (msg.photoId != 0) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] Already has path: photoId=${msg.photoId}, path=${msg.photoLocalPath}")
            }
        }
        
        let downloadService = getFileDownloadService()
        
        Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] photosToDownload=${photosToDownload.size}, pollingActive=${this._pollingActive}")
        
        var dlIdx: Int64 = 0
        while (dlIdx < photosToDownload.size) {
            let msg = photosToDownload[dlIdx]
            dlIdx += 1
            Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] LOOP idx=${dlIdx - 1}, photoId=${msg.photoId}")
            if (!this._pollingActive) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] BREAK: pollingActive=false, skipping remaining downloads")
                break
            }
            
            let photoIdCopy = msg.photoId
            let accessHashCopy = msg.photoAccessHash
            let fileRefCopy = msg.photoFileReference
            
            try {
                let filePath = photoDir + "/photo_${photoIdCopy}_m.jpg"
                Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] Downloading photo id=${photoIdCopy} (size=m), accessHash=${accessHashCopy}, fileRef=${fileRefCopy.size}B")
                // Phase P5-14: 聊天气泡使用 "m" 中等尺寸，加速首屏加载
                let photoBytes = downloadService.downloadPhoto(
                    photoIdCopy,
                    accessHashCopy,
                    fileRefCopy,
                    thumbSize: "m"
                )
                Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] downloadPhoto returned: ${photoBytes.size} bytes for id=${photoIdCopy}")
                
                if (photoBytes.size > 0) {
                    let file = FileIo.open(filePath, mode: 0o1101)
                    FileIo.write(file.fd, photoBytes)
                    FileIo.close(file)
                    let localUri = "file://" + filePath
                    
                    this.photoPathCache[photoIdCopy] = localUri
                    msg.photoLocalPath = localUri
                    
                    for (m in this.messageList) {
                        if (m.photoId == photoIdCopy && m.photoLocalPath.isEmpty()) {
                            m.photoLocalPath = localUri
                        }
                    }
                    
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] Photo SAVED: ${localUri} (${photoBytes.size} bytes)")
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] Photo EMPTY data for id=${photoIdCopy}")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM][PHOTO-DBG] Photo FAILED for id=${photoIdCopy}: ${e}")
            }
        }
        
        // ==================== 视频缩略图下载 ====================
        // 对有 documentId 的视频消息，下载缩略图用于预览显示
        let videosToDownload = ArrayList<Message>()
        let thumbDir = filesDir + "/thumbs"
        try { FileIo.mkdir(thumbDir) } catch (_e: Exception) {}
        
        for (msg in messages) {
            if (msg.documentId != 0 && (msg.messageType == "video" || msg.messageType == "gif") && msg.documentLocalPath.isEmpty()) {
                let filePath = thumbDir + "/thumb_${msg.documentId}.jpg"
                var fileExists = false
                try { fileExists = FileIo.access(filePath) } catch (_e: Exception) {}
                if (fileExists) {
                    let localUri = "file://" + filePath
                    msg.documentLocalPath = localUri
                    this.photoPathCache[msg.documentId] = localUri
                } else {
                    videosToDownload.add(msg)
                }
            }
        }
        
        if (videosToDownload.isEmpty()) { return }
        Hilog.info(0, "CjTelegram", "[ChatRoomVM] ${videosToDownload.size} video thumbs to download")
        
        for (msg in videosToDownload) {
            if (!this._pollingActive) { break }
            
            let docIdCopy = msg.documentId
            let accessHashCopy = msg.documentAccessHash
            let fileRefCopy = msg.documentFileReference
            
            try {
                let filePath = thumbDir + "/thumb_${docIdCopy}.jpg"
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Downloading video thumb id=${docIdCopy}")
                let thumbBytes = downloadService.downloadDocumentThumb(
                    docIdCopy,
                    accessHashCopy,
                    fileRefCopy,
                    thumbSize: "m"
                )
                
                if (thumbBytes.size > 0) {
                    let file = FileIo.open(filePath, mode: 0o1101)
                    FileIo.write(file.fd, thumbBytes)
                    FileIo.close(file)
                    let localUri = "file://" + filePath
                    
                    this.photoPathCache[docIdCopy] = localUri
                    msg.documentLocalPath = localUri
                    
                    for (m in this.messageList) {
                        if (m.documentId == docIdCopy && m.documentLocalPath.isEmpty()) {
                            m.documentLocalPath = localUri
                        }
                    }
                    
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Video thumb saved: ${localUri} (${thumbBytes.size} bytes)")
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Empty thumb for docId=${docIdCopy}")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Video thumb download failed for id=${docIdCopy}: ${e}")
            }
        }
        // ==================== Phase P2-1: 贴纸文件下载 ====================
        let stickersToDownload = ArrayList<Message>()
        let animatedStickersToDownload = ArrayList<Message>()
        let stickerDir = filesDir + "/stickers"
        let animStickerDir = filesDir + "/anim_stickers"
        try { FileIo.mkdir(stickerDir) } catch (_e: Exception) {}
        try { FileIo.mkdir(animStickerDir) } catch (_e: Exception) {}

        for (msg in messages) {
            if (msg.documentId != 0 && msg.messageType == "sticker" && msg.documentLocalPath.isEmpty()) {
                // P7C-1: 动画贴纸走缩略图下载流程
                if (msg.documentMimeType.contains("tgs") || msg.documentMimeType.contains("lottie")) {
                    let thumbPath = animStickerDir + "/animthumb_${msg.documentId}.jpg"
                    var thumbExists = false
                    try { thumbExists = FileIo.access(thumbPath) } catch (_e: Exception) {}
                    if (thumbExists) {
                        let localUri = "file://" + thumbPath
                        msg.documentLocalPath = localUri
                        this.photoPathCache[msg.documentId] = localUri
                    } else if (this.photoPathCache.contains(msg.documentId)) {
                        msg.documentLocalPath = this.photoPathCache[msg.documentId]
                    } else {
                        animatedStickersToDownload.add(msg)
                    }
                    continue
                }
                let ext = if (msg.documentMimeType.contains("png")) { ".png" } else { ".webp" }
                let filePath = stickerDir + "/sticker_${msg.documentId}${ext}"
                var fileExists = false
                try { fileExists = FileIo.access(filePath) } catch (_e: Exception) {}
                if (fileExists) {
                    let localUri = "file://" + filePath
                    msg.documentLocalPath = localUri
                    this.photoPathCache[msg.documentId] = localUri
                } else {
                    stickersToDownload.add(msg)
                }
            }
        }

        if (!stickersToDownload.isEmpty()) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] ${stickersToDownload.size} stickers to download")

            for (msg in stickersToDownload) {
                if (!this._pollingActive) { break }

                let docIdCopy = msg.documentId
                let accessHashCopy = msg.documentAccessHash
                let fileRefCopy = msg.documentFileReference
                let dcIdCopy = msg.documentDcId
                let ext = if (msg.documentMimeType.contains("png")) { ".png" } else { ".webp" }
                let filePath = stickerDir + "/sticker_${docIdCopy}${ext}"

                try {
                    let stickerBytes = downloadService.downloadDocument(
                        docIdCopy, accessHashCopy, fileRefCopy, dcIdCopy,
                        fileSize: msg.documentSize
                    )
                    if (stickerBytes.size > 0) {
                        let file = FileIo.open(filePath, mode: 0o1101)
                        FileIo.write(file.fd, stickerBytes)
                        FileIo.close(file)
                        let localUri = "file://" + filePath

                        this.photoPathCache[docIdCopy] = localUri
                        msg.documentLocalPath = localUri

                        for (m in this.messageList) {
                            if (m.documentId == docIdCopy && m.messageType == "sticker") {
                                if (m.documentLocalPath.isEmpty()) { m.documentLocalPath = localUri }
                            }
                        }
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Sticker saved: ${localUri} (${stickerBytes.size} bytes)")
                    }
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Sticker download failed for id=${docIdCopy}: ${e}")
                }
            }
        }

        // ==================== P7C-1: 动画贴纸缩略图下载 ====================
        if (!animatedStickersToDownload.isEmpty()) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] ${animatedStickersToDownload.size} animated sticker thumbs to download")

            for (msg in animatedStickersToDownload) {
                if (!this._pollingActive) { break }

                let docIdCopy = msg.documentId
                let accessHashCopy = msg.documentAccessHash
                let fileRefCopy = msg.documentFileReference

                try {
                    let thumbPath = animStickerDir + "/animthumb_${docIdCopy}.jpg"
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Downloading anim sticker thumb id=${docIdCopy}")
                    let thumbBytes = downloadService.downloadDocumentThumb(
                        docIdCopy,
                        accessHashCopy,
                        fileRefCopy,
                        thumbSize: "m"
                    )

                    if (thumbBytes.size > 0) {
                        let file = FileIo.open(thumbPath, mode: 0o1101)
                        FileIo.write(file.fd, thumbBytes)
                        FileIo.close(file)
                        let localUri = "file://" + thumbPath

                        this.photoPathCache[docIdCopy] = localUri
                        msg.documentLocalPath = localUri

                        for (m in this.messageList) {
                            if (m.documentId == docIdCopy && m.messageType == "sticker") {
                                if (m.documentLocalPath.isEmpty()) { m.documentLocalPath = localUri }
                            }
                        }
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Anim sticker thumb saved: ${localUri} (${thumbBytes.size} bytes)")
                    } else {
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Empty anim sticker thumb for id=${docIdCopy}")
                    }
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Anim sticker thumb download failed for id=${docIdCopy}: ${e}")
                }
            }
        }
        // ==================== Phase P2-2: GIF 文件下载 ====================
        let gifsToDownload = ArrayList<Message>()
        let gifDir = filesDir + "/gifs"
        try { FileIo.mkdir(gifDir) } catch (_e: Exception) {}

        for (msg in messages) {
            if (msg.documentId != 0 && msg.messageType == "gif" && msg.documentLocalPath.isEmpty()) {
                let ext = if (msg.documentMimeType.contains("gif")) { ".gif" } else { ".mp4" }
                let filePath = gifDir + "/gif_${msg.documentId}${ext}"
                var fileExists = false
                try { fileExists = FileIo.access(filePath) } catch (_e: Exception) {}
                if (fileExists) {
                    let localUri = "file://" + filePath
                    msg.documentLocalPath = localUri
                    this.photoPathCache[msg.documentId] = localUri
                } else {
                    gifsToDownload.add(msg)
                }
            }
        }

        if (!gifsToDownload.isEmpty()) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] ${gifsToDownload.size} GIFs to download")
            let downloadService = getFileDownloadService()

            for (msg in gifsToDownload) {
                if (!this._pollingActive) { break }

                let docIdCopy = msg.documentId
                let ext = if (msg.documentMimeType.contains("gif")) { ".gif" } else { ".mp4" }
                let filePath = gifDir + "/gif_${docIdCopy}${ext}"

                try {
                    let gifBytes = downloadService.downloadDocument(
                        docIdCopy, msg.documentAccessHash, msg.documentFileReference, msg.documentDcId,
                        fileSize: msg.documentSize
                    )
                    if (gifBytes.size > 0) {
                        let file = FileIo.open(filePath, mode: 0o1101)
                        FileIo.write(file.fd, gifBytes)
                        FileIo.close(file)
                        let localUri = "file://" + filePath

                        this.photoPathCache[docIdCopy] = localUri
                        msg.documentLocalPath = localUri

                        for (m in this.messageList) {
                            if (m.documentId == docIdCopy && m.messageType == "gif") {
                                if (m.documentLocalPath.isEmpty()) { m.documentLocalPath = localUri }
                            }
                        }
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] GIF saved: ${localUri} (${gifBytes.size} bytes)")
                    }
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] GIF download failed for id=${docIdCopy}: ${e}")
                }
            }
        }
        // ==================== Phase P7B-1: 网页预览缩略图下载 ====================
        let webThumbsToDownload = ArrayList<Message>()
        let webThumbDir = filesDir + "/web_thumbs"
        try { FileIo.mkdir(webThumbDir) } catch (_e: Exception) {}

        for (msg in messages) {
            if (msg.webPagePhotoId != 0 && msg.webPagePhotoLocalPath.isEmpty()) {
                let filePath = webThumbDir + "/webthumb_${msg.webPagePhotoId}_m.jpg"
                var fileExists = false
                try { fileExists = FileIo.access(filePath) } catch (_e: Exception) {}
                if (fileExists) {
                    let localUri = "file://" + filePath
                    msg.webPagePhotoLocalPath = localUri
                    this.photoPathCache[msg.webPagePhotoId] = localUri
                } else {
                    // 也查内存缓存
                    if (this.photoPathCache.contains(msg.webPagePhotoId)) {
                        msg.webPagePhotoLocalPath = this.photoPathCache[msg.webPagePhotoId]
                    } else {
                        webThumbsToDownload.add(msg)
                    }
                }
            }
        }

        if (!webThumbsToDownload.isEmpty()) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] ${webThumbsToDownload.size} web page thumbs to download")

            for (msg in webThumbsToDownload) {
                if (!this._pollingActive) { break }

                let wpPhotoId = msg.webPagePhotoId
                let wpAccessHash = msg.webPagePhotoAccessHash
                let wpFileRef = msg.webPagePhotoFileReference

                try {
                    let filePath = webThumbDir + "/webthumb_${wpPhotoId}_m.jpg"
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Downloading webPage thumb id=${wpPhotoId}")
                    let photoBytes = downloadService.downloadPhoto(
                        wpPhotoId,
                        wpAccessHash,
                        wpFileRef,
                        thumbSize: "m"
                    )

                    if (photoBytes.size > 0) {
                        let file = FileIo.open(filePath, mode: 0o1101)
                        FileIo.write(file.fd, photoBytes)
                        FileIo.close(file)
                        let localUri = "file://" + filePath

                        this.photoPathCache[wpPhotoId] = localUri
                        msg.webPagePhotoLocalPath = localUri

                        for (m in this.messageList) {
                            if (m.webPagePhotoId == wpPhotoId && m.webPagePhotoLocalPath.isEmpty()) {
                                m.webPagePhotoLocalPath = localUri
                            }
                        }
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] WebPage thumb saved: ${localUri} (${photoBytes.size} bytes)")
                    } else {
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Empty webPage thumb for id=${wpPhotoId}")
                    }
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] WebPage thumb download failed for id=${wpPhotoId}: ${e}")
                }
            }
        }
    }
    
    // ==================== Phase P5-14: 全屏高清照片下载 ====================

    /**
     * 下载全分辨率照片（用于 ImageViewer 全屏查看）
     * 
     * 使用 thumbSize "y" 获取最高分辨率，下载完成后返回本地 URI。
     * 如果 "y" 已缓存在磁盘则直接返回。
     * 调用者需在 spawn 内调用此方法。
     */
    public func downloadFullResPhoto(msg: Message): String {
        if (msg.photoId == 0) { return "" }
        let filesDir = getAppFilesDir()
        if (filesDir.isEmpty()) { return "" }

        let photoDir = filesDir + "/photos"
        try { FileIo.mkdir(photoDir) } catch (_e: Exception) {}

        let filePathY = photoDir + "/photo_${msg.photoId}_y.jpg"
        var fileExists = false
        try { fileExists = FileIo.access(filePathY) } catch (_e: Exception) {}
        if (fileExists) {
            return "file://" + filePathY
        }

        // 也检查旧的 _x 文件（作为 fallback）
        let filePathX = photoDir + "/photo_${msg.photoId}_x.jpg"
        try { fileExists = FileIo.access(filePathX) } catch (_e: Exception) {}
        if (fileExists) {
            return "file://" + filePathX
        }

        let downloadService = getFileDownloadService()
        try {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Downloading full-res photo id=${msg.photoId} (size=y)")
            let photoBytes = downloadService.downloadPhoto(
                msg.photoId,
                msg.photoAccessHash,
                msg.photoFileReference,
                thumbSize: "y"
            )
            if (photoBytes.size > 0) {
                let file = FileIo.open(filePathY, mode: 0o1101)
                FileIo.write(file.fd, photoBytes)
                FileIo.close(file)
                let localUri = "file://" + filePathY
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Full-res photo saved: ${localUri} (${photoBytes.size} bytes)")
                return localUri
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Full-res photo download failed: ${e}")
        }
        return ""
    }

    // ==================== Phase H5: 文档/文件下载 ====================
    
    /**
     * 下载文档/文件消息到本地
     * 
     * 下载完成后更新 Message.documentLocalPath 并刷新列表
     * 支持所有文档类型（视频、语音、文件、GIF 等）
     * 
     * 注意：此方法应在 spawn 内调用
     */
    public func downloadDocumentForMessage(msg: Message): Unit {
        if (msg.documentId == 0 || msg.documentLocalPath.size > 0) { return }
        if (msg.isFileDownloading) { return }  // 防止重复下载
        
        // 标记下载开始
        msg.isFileDownloading = true
        for (m in this.messageList) {
            if (m.documentId == msg.documentId) { m.isFileDownloading = true }
        }
        
        let filesDir = getAppFilesDir()
        if (filesDir.isEmpty()) {
            msg.isFileDownloading = false
            return
        }
        
        let docDir = filesDir + "/documents"
        try { FileIo.mkdir(docDir) } catch (_e: Exception) {}
        
        // 根据 MIME 类型确定文件扩展名
        var ext = ""
        if (msg.documentFileName.size > 0) {
            let parts = msg.documentFileName.split(".")
            if (parts.size > 1) {
                ext = "." + parts[parts.size - 1]
            }
        }
        if (ext.size == 0) {
            if (msg.documentMimeType.contains("video")) { ext = ".mp4" }
            else if (msg.documentMimeType.contains("audio") || msg.documentMimeType.contains("ogg")) { ext = ".ogg" }
            else if (msg.documentMimeType.contains("pdf")) { ext = ".pdf" }
            else if (msg.documentMimeType.contains("gif")) { ext = ".gif" }
            else { ext = ".bin" }
        }
        
        let filePath = docDir + "/doc_${msg.documentId}${ext}"
        
        // 检查磁盘缓存
        var fileExists = false
        try { fileExists = FileIo.access(filePath) } catch (_e: Exception) {}
        if (fileExists) {
            let localUri = "file://" + filePath
            msg.documentLocalPath = localUri
            msg.isFileDownloading = false
            this.photoPathCache[msg.documentId] = localUri
            for (m in this.messageList) {
                if (m.documentId == msg.documentId) {
                    if (m.documentLocalPath.isEmpty()) { m.documentLocalPath = localUri }
                    m.isFileDownloading = false
                }
            }
            let updatedList = ArrayList<Message>()
            for (m in this.messageList) { updatedList.add(m) }
            launch { this.messageList = updatedList }
            return
        }
        
        // 下载文件
        this._pollingPaused = true
        try {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Downloading document: id=${msg.documentId}, size=${msg.documentSize}")
            let downloadService = getFileDownloadService()
            let docBytes = downloadService.downloadDocument(
                msg.documentId,
                msg.documentAccessHash,
                msg.documentFileReference,
                msg.documentDcId,
                fileSize: msg.documentSize
            )
            
            if (docBytes.size > 0) {
                let file = FileIo.open(filePath, mode: 0o1101)
                FileIo.write(file.fd, docBytes)
                FileIo.close(file)
                let localUri = "file://" + filePath
                
                this.photoPathCache[msg.documentId] = localUri
                msg.documentLocalPath = localUri
                msg.isFileDownloading = false
                
                for (m in this.messageList) {
                    if (m.documentId == msg.documentId) {
                        if (m.documentLocalPath.isEmpty()) { m.documentLocalPath = localUri }
                        m.isFileDownloading = false
                    }
                }
                
                // 触发 UI 刷新
                let updatedList = ArrayList<Message>()
                for (m in this.messageList) { updatedList.add(m) }
                launch { this.messageList = updatedList }
                
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Document saved: ${localUri} (${docBytes.size} bytes)")
            } else {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Empty document data for id=${msg.documentId}")
                msg.isFileDownloading = false
                for (m in this.messageList) {
                    if (m.documentId == msg.documentId) { m.isFileDownloading = false }
                }
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Document download failed: ${e}")
            msg.isFileDownloading = false
            for (m in this.messageList) {
                if (m.documentId == msg.documentId) { m.isFileDownloading = false }
            }
        }
        this._pollingPaused = false
    }
    
    /**
     * 下载语音文件 — 专用方法，不依赖 isFileDownloading 防重复
     * 下载完成后设置 msg.documentLocalPath，调用方可直接播放
     */
    public func downloadVoiceForMessage(msg: Message): Unit {
        if (msg.documentId == 0 || msg.documentLocalPath.size > 0) { return }
        
        let filesDir = getAppFilesDir()
        if (filesDir.isEmpty()) { return }
        
        let voiceDir = filesDir + "/voices"
        try { FileIo.mkdir(voiceDir) } catch (_e: Exception) {}
        
        var ext = ".wav"
        if (msg.documentFileName.size > 0) {
            let parts = msg.documentFileName.split(".")
            if (parts.size > 1) { ext = "." + parts[parts.size - 1] }
        }
        
        let filePath = voiceDir + "/voice_${msg.documentId}${ext}"
        
        var fileExists = false
        try { fileExists = FileIo.access(filePath) } catch (_e: Exception) {}
        if (fileExists) {
            msg.documentLocalPath = filePath
            msg.isFileDownloading = false
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Voice cache hit: ${filePath}")
            return
        }
        
        msg.isFileDownloading = true
        this._pollingPaused = true
        try {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Downloading voice: id=${msg.documentId}, size=${msg.documentSize}")
            let downloadService = getFileDownloadService()
            let docBytes = downloadService.downloadDocument(
                msg.documentId,
                msg.documentAccessHash,
                msg.documentFileReference,
                msg.documentDcId,
                fileSize: msg.documentSize
            )
            
            if (docBytes.size > 0) {
                let file = FileIo.open(filePath, mode: 0o1101)
                FileIo.write(file.fd, docBytes)
                FileIo.close(file)
                
                msg.documentLocalPath = filePath
                msg.isFileDownloading = false
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Voice saved: ${filePath} (${docBytes.size} bytes)")
            } else {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Empty voice data for id=${msg.documentId}")
                msg.isFileDownloading = false
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Voice download failed: ${e}")
            msg.isFileDownloading = false
        }
        this._pollingPaused = false
    }

    /**
     * 下载视频文件用于播放（暂停轮询，下载完整视频，返回本地 file:// 路径）
     * 
     * 与 downloadDocumentForMessage 不同的是：
     * 1. 保存到 /videos/ 目录（不是 /documents/）
     * 2. 返回文件路径（不更新 messageList）
     * 3. 始终使用 .mp4 扩展名
     * 
     * 注意：此方法应在 spawn 内调用
     */
    public func downloadVideoForPlayback(docId: Int64, accessHash: Int64, fileRef: Array<Byte>, dcId: Int32, fileSize: Int64): String {
        if (docId == 0) { return "" }
        
        let filesDir = getAppFilesDir()
        if (filesDir.isEmpty()) { return "" }
        
        let videoDir = filesDir + "/videos"
        try { FileIo.mkdir(videoDir) } catch (_e: Exception) {}
        let videoPath = videoDir + "/video_${docId}.mp4"
        
        // 检查缓存 + 验证文件大小（防止部分下载的损坏文件）
        var fileExists = false
        try { fileExists = FileIo.access(videoPath) } catch (_e: Exception) {}
        if (fileExists) {
            var cachedSize: Int64 = 0
            try { cachedSize = FileIo.stat(videoPath).size } catch (_e: Exception) {}
            if (fileSize > 0 && cachedSize < fileSize) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Video cache invalid: expected>=${fileSize}, actual=${cachedSize}, re-downloading")
                try { FileIo.unlink(videoPath) } catch (_e: Exception) {}
            } else {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Video cached: ${videoPath} (${cachedSize} bytes)")
                return "file://" + videoPath
            }
        }
        
        // 暂停轮询，下载视频
        this._pollingPaused = true
        var resultUri = ""
        try {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Downloading video: id=${docId}, size=${fileSize}")
            let downloadService = getFileDownloadService()
            let docBytes = downloadService.downloadDocument(
                docId,
                accessHash,
                fileRef,
                dcId,
                fileSize: fileSize
            )
            
            if (docBytes.size > 0 && (fileSize <= 0 || Int64(docBytes.size) >= fileSize)) {
                let file = FileIo.open(videoPath, mode: 0o1101)
                FileIo.write(file.fd, docBytes)
                FileIo.close(file)
                resultUri = "file://" + videoPath
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Video saved: ${resultUri} (${docBytes.size} bytes)")
            } else if (docBytes.size > 0) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Partial video data: got ${docBytes.size}/${fileSize} bytes, not caching")
            } else {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Empty video data for id=${docId}")
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Video download failed: ${e}")
        }
        this._pollingPaused = false
        return resultUri
    }

    private func cacheVideoFromSend(videoData: Array<Byte>, messages: ArrayList<Message>, sentMsgId: Int64) {
        if (sentMsgId == 0 || videoData.size == 0) { return }
        for (m in messages) {
            if (m.id == sentMsgId && m.documentId != 0 && m.messageType == "video") {
                let cacheDir = getAppFilesDir() + "/videos"
                try { FileIo.mkdir(cacheDir) } catch (_e: Exception) {}
                let cachePath = cacheDir + "/video_${m.documentId}.mp4"
                var exists = false
                try { exists = FileIo.access(cachePath) } catch (_e: Exception) {}
                if (!exists) {
                    try {
                        let file = FileIo.open(cachePath, mode: 0o1101)
                        FileIo.write(file.fd, videoData)
                        FileIo.close(file)
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Cached sent video: video_${m.documentId}.mp4 (${videoData.size} bytes)")
                    } catch (e: Exception) {
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Failed to cache sent video: ${e}")
                    }
                }
                break
            }
        }
    }
    
    public func loadMockMessages() {
        this.isLoading = true
        this.messageList = ArrayList<Message>()
        let m1 = Message(); m1.id = 1; m1.content = "Hello!"; m1.time = "14:30"; m1.isSent = false; m1.status = "read"; m1.senderId = 2
        this.messageList.add(m1)
        let m2 = Message(); m2.id = 2; m2.content = "Hi! How are you?"; m2.time = "14:31"; m2.isSent = true; m2.status = "read"; m2.senderId = 1
        this.messageList.add(m2)
        this.isLoading = false
    }
    
    // ==================== 发送消息 ====================

    public func sendMessage(content: String): Message {
        this.messageIdCounter += 1
        
        let newMessage = Message()
        newMessage.id = this.messageIdCounter
        newMessage.content = content
        newMessage.time = this.getCurrentTime()
        newMessage.isSent = true
        newMessage.status = "sending"
        newMessage.senderId = this.currentUserId
        
        // 如果是回复消息，设置回复信息
        if (this.replyToMsgId > 0) {
            newMessage.replyToMsgId = this.replyToMsgId
            newMessage.replyToText = this.replyToText
            newMessage.replyToSenderName = this.replyToSenderName
        }
        
        // 添加到列表
        let newList = ArrayList<Message>()
        for (msg in this.messageList) { newList.add(msg) }
        newList.add(newMessage)
        this.messageList = newList
        this.inputText = ""
        
        // 清除回复状态
        let replyId = Int32(this.replyToMsgId)
        this.cancelReply()
        
        // 通过 MTProto 发送
        // 注意：发送完成后不调用 this.loadMessages()，避免与 polling 线程并发访问 MTProto
        // polling 会在 3 秒内自动刷新消息列表
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        let contentCopy = content
        spawn {
            // 暂停 polling，等待发送完成（避免并发 MTProto 访问）
            this._pollingPaused = true
            try {
                let messageService = getRealMessageService()
                var result = SendMessageResult()
                if (replyId > 0) {
                    result = messageService.sendMessageWithReply(peerTypeCopy, chatIdCopy, contentCopy, replyId)
                } else {
                    result = messageService.sendMessage(peerTypeCopy, chatIdCopy, contentCopy)
                }
                if (result.success) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Message sent successfully")
                    
                    // Phase Q6: 立即用服务端返回的 ID/时间 更新本地消息
                    if (result.messageId != 0) {
                        newMessage.id = Int64(result.messageId)
                        newMessage.time = formatMessageTime(Int64(result.date))
                        newMessage.status = "sent"
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Updated local msg: id=${result.messageId}, date=${result.date}")
                        // 触发 UI 刷新
                        let updatedList = ArrayList<Message>()
                        for (m in this.messageList) { updatedList.add(m) }
                        launch { this.messageList = updatedList }
                    }
                    
                    // 仍然拉取完整消息列表（后台刷新，确保一致性）
                    try {
                        let historyResponse = messageService.getHistory(
                            peerTypeCopy,
                            chatIdCopy,
                            limit: 30
                        )
                        let messages = this.convertTLMessages(historyResponse)
                        launch { this.messageList = messages }
                        this.downloadPhotosForMessages(messages)
                    } catch (e2: Exception) {
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Post-send refresh failed: ${e2}")
                    }
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Send failed: ${result.errorCode} - ${result.errorMessage}")
                    newMessage.status = "failed"
                    let failList = ArrayList<Message>()
                    for (m in this.messageList) { failList.add(m) }
                    launch { this.messageList = failList }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Send exception: ${e}")
                newMessage.status = "failed"
            }
            this._pollingPaused = false
        }
        
        return newMessage
    }
    
    // ==================== Phase H1: 发送照片 ====================
    
    /**
     * 发送照片消息
     * 
     * 流程：创建本地占位消息 → 暂停 polling → 上传+发送 → 刷新消息列表
     * 
     * @param photoData 照片二进制数据
     * @param fileName 文件名
     * @param caption 照片说明文字
     */
    public func sendPhoto(photoData: Array<Byte>, fileName: String, caption: String): Unit {
        // 创建本地占位消息
        this.messageIdCounter += 1
        let newMessage = Message()
        newMessage.id = this.messageIdCounter
        newMessage.content = if (caption.size > 0) { caption } else { "[Photo]" }
        newMessage.time = this.getCurrentTime()
        newMessage.isSent = true
        newMessage.status = "sending"
        newMessage.senderId = this.currentUserId
        newMessage.messageType = "photo"
        newMessage.mediaDescription = "[Photo]"
        
        // 添加到列表（可能从后台线程调用，需用 launch 更新 @Publish）
        let newList = ArrayList<Message>()
        for (msg in this.messageList) { newList.add(msg) }
        newList.add(newMessage)
        launch { this.messageList = newList }
        
        // 异步上传+发送
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        let replyId = Int32(this.replyToMsgId)
        launch { this.cancelReply() }
        
        this._pollingPaused = true
        try {
            let messageService = getRealMessageService()
            let result = messageService.sendPhoto(
                peerTypeCopy,
                chatIdCopy,
                photoData,
                fileName,
                caption: caption,
                replyToMsgId: replyId
            )
            if (result.success) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Photo sent successfully")
                if (result.messageId != 0) {
                    newMessage.id = Int64(result.messageId)
                    newMessage.time = formatMessageTime(Int64(result.date))
                    newMessage.status = "sent"
                }
                try {
                    let historyResponse = messageService.getHistory(
                        peerTypeCopy,
                        chatIdCopy,
                        limit: 30
                    )
                    let messages = this.convertTLMessages(historyResponse)
                    launch { this.messageList = messages }
                    this.downloadPhotosForMessages(messages)
                } catch (e2: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Post-photo refresh failed: ${e2}")
                }
            } else {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Photo send failed: ${result.errorMessage}")
                newMessage.status = "failed"
                let failList = ArrayList<Message>()
                for (m in this.messageList) { failList.add(m) }
                launch { this.messageList = failList }
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendPhoto exception: ${e}")
            newMessage.status = "failed"
        }
        this._pollingPaused = false
    }

    /**
     * 发送文档/文件消息
     */
    public func sendDocument(fileData: Array<Byte>, fileName: String, mimeType: String, caption: String): Unit {
        this.messageIdCounter += 1
        let newMessage = Message()
        newMessage.id = this.messageIdCounter
        newMessage.content = if (caption.size > 0) { caption } else { "[File: ${fileName}]" }
        newMessage.time = this.getCurrentTime()
        newMessage.isSent = true
        newMessage.status = "sending"
        newMessage.senderId = this.currentUserId
        newMessage.messageType = "document"
        newMessage.mediaDescription = "[File: ${fileName}]"
        newMessage.documentFileName = fileName
        
        let newList = ArrayList<Message>()
        for (msg in this.messageList) { newList.add(msg) }
        newList.add(newMessage)
        launch { this.messageList = newList }
        
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        
        this._pollingPaused = true
        try {
            let messageService = getRealMessageService()
            let result = messageService.sendDocument(
                peerTypeCopy,
                chatIdCopy,
                fileData,
                fileName,
                mimeType: mimeType,
                caption: caption
            )
            if (result.success) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Document sent successfully")
                if (result.messageId != 0) {
                    newMessage.id = Int64(result.messageId)
                    newMessage.time = formatMessageTime(Int64(result.date))
                    newMessage.status = "sent"
                }
                try {
                    let historyResponse = messageService.getHistory(
                        peerTypeCopy,
                        chatIdCopy,
                        limit: 30
                    )
                    let messages = this.convertTLMessages(historyResponse)
                    launch { this.messageList = messages }
                    this.downloadPhotosForMessages(messages)
                } catch (e2: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Post-doc refresh failed: ${e2}")
                }
            } else {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Document send failed: ${result.errorMessage}")
                newMessage.status = "failed"
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendDocument exception: ${e}")
            newMessage.status = "failed"
        }
        this._pollingPaused = false
    }

    /**
     * 发送语音消息 — 带 documentAttributeAudio(voice=true) 使服务器正确标记为语音
     */
    public func sendVoice(fileData: Array<Byte>, fileName: String, duration: Int32, waveform: Array<Byte>): Unit {
        this.messageIdCounter += 1
        let newMessage = Message()
        newMessage.id = this.messageIdCounter
        newMessage.content = "[Voice Message]"
        newMessage.time = this.getCurrentTime()
        newMessage.isSent = true
        newMessage.status = "sending"
        newMessage.senderId = this.currentUserId
        newMessage.messageType = "voice"
        newMessage.mediaDescription = "[Voice Message]"
        newMessage.audioDuration = duration
        
        let newList = ArrayList<Message>()
        for (msg in this.messageList) { newList.add(msg) }
        newList.add(newMessage)
        launch { this.messageList = newList }
        
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        
        this._pollingPaused = true
        try {
            let messageService = getRealMessageService()
            let result = messageService.sendVoice(
                peerTypeCopy,
                chatIdCopy,
                fileData,
                fileName,
                duration: duration,
                waveform: waveform
            )
            if (result.success) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Voice sent successfully")
                if (result.messageId != 0) {
                    newMessage.id = Int64(result.messageId)
                    newMessage.time = formatMessageTime(Int64(result.date))
                    newMessage.status = "sent"
                }
                try {
                    let historyResponse = messageService.getHistory(
                        peerTypeCopy,
                        chatIdCopy,
                        limit: 30
                    )
                    let messages = this.convertTLMessages(historyResponse)
                    launch { this.messageList = messages }
                    this.downloadPhotosForMessages(messages)
                } catch (e2: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Post-voice refresh failed: ${e2}")
                }
            } else {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Voice send failed: ${result.errorMessage}")
                newMessage.status = "failed"
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendVoice exception: ${e}")
            newMessage.status = "failed"
        }
        this._pollingPaused = false
    }

    /**
     * Phase P6-1: 发送视频消息
     * 
     * 创建本地占位消息 → 上传视频 → messages.sendMedia → 刷新列表
     */
    public func sendVideo(videoData: Array<Byte>, fileName: String, mimeType: String,
                          duration: Float64, width: Int32, height: Int32, caption: String): Unit {
        this.messageIdCounter += 1
        let newMessage = Message()
        newMessage.id = this.messageIdCounter
        newMessage.content = if (caption.size > 0) { caption } else { "[Video]" }
        newMessage.time = this.getCurrentTime()
        newMessage.isSent = true
        newMessage.status = "sending"
        newMessage.senderId = this.currentUserId
        newMessage.messageType = "video"
        newMessage.mediaDescription = "[Video]"
        newMessage.documentFileName = fileName
        
        let newList = ArrayList<Message>()
        for (msg in this.messageList) { newList.add(msg) }
        newList.add(newMessage)
        launch { this.messageList = newList }
        
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        
        this._pollingPaused = true
        try {
            let messageService = getRealMessageService()
            let result = messageService.sendVideo(
                peerTypeCopy,
                chatIdCopy,
                videoData,
                fileName,
                mimeType: mimeType,
                duration: duration,
                width: width,
                height: height,
                caption: caption
            )
            if (result.success) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Video sent successfully")
                if (result.messageId != 0) {
                    newMessage.id = Int64(result.messageId)
                    newMessage.time = formatMessageTime(Int64(result.date))
                    newMessage.status = "sent"
                }
                try {
                    let historyResponse = messageService.getHistory(
                        peerTypeCopy,
                        chatIdCopy,
                        limit: 30
                    )
                    let messages = this.convertTLMessages(historyResponse)
                    launch { this.messageList = messages }
                    this.downloadPhotosForMessages(messages)
                    this.cacheVideoFromSend(videoData, messages, Int64(result.messageId))
                } catch (e2: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Post-video refresh failed: ${e2}")
                }
            } else {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Video send failed: ${result.errorMessage}")
                newMessage.status = "failed"
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendVideo exception: ${e}")
            newMessage.status = "failed"
        }
        this._pollingPaused = false
    }

    /**
     * Phase P6-11: 发送视频消息（圆形 Video Note）
     * 
     * 创建本地占位消息 → 上传视频 → messages.sendMedia(roundMessage) → 刷新列表
     */
    public func sendVideoNote(videoData: Array<Byte>, fileName: String, duration: Float64): Unit {
        this.messageIdCounter += 1
        let newMessage = Message()
        newMessage.id = this.messageIdCounter
        newMessage.content = "[Video Note]"
        newMessage.time = this.getCurrentTime()
        newMessage.isSent = true
        newMessage.status = "sending"
        newMessage.senderId = this.currentUserId
        newMessage.messageType = "video_note"
        newMessage.mediaDescription = "[Video Note]"
        newMessage.documentFileName = fileName
        
        let newList = ArrayList<Message>()
        for (msg in this.messageList) { newList.add(msg) }
        newList.add(newMessage)
        launch { this.messageList = newList }
        
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        
        this._pollingPaused = true
        try {
            let messageService = getRealMessageService()
            let result = messageService.sendVideoNote(
                peerTypeCopy,
                chatIdCopy,
                videoData,
                fileName,
                duration: duration,
                width: 240,
                height: 240
            )
            if (result.success) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Video note sent successfully")
                if (result.messageId != 0) {
                    newMessage.id = Int64(result.messageId)
                    newMessage.time = formatMessageTime(Int64(result.date))
                    newMessage.status = "sent"
                }
                try {
                    let historyResponse = messageService.getHistory(
                        peerTypeCopy,
                        chatIdCopy,
                        limit: 30
                    )
                    let messages = this.convertTLMessages(historyResponse)
                    launch { this.messageList = messages }
                    this.downloadPhotosForMessages(messages)
                } catch (e2: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Post-video-note refresh failed: ${e2}")
                }
            } else {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Video note send failed: ${result.errorMessage}")
                newMessage.status = "failed"
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendVideoNote exception: ${e}")
            newMessage.status = "failed"
        }
        this._pollingPaused = false
    }

    // ==================== Phase P7A-3: 发送投票消息 ====================

    /**
     * 发送投票消息
     * 
     * 创建本地占位消息 → 暂停 polling → messages.sendMedia(InputMediaPoll) → 刷新列表
     * 
     * @param question 投票问题
     * @param options 投票选项列表
     */
    public func sendPoll(question: String, options: ArrayList<String>): Unit {
        this.messageIdCounter += 1
        let newMessage = Message()
        newMessage.id = this.messageIdCounter
        newMessage.content = "[Poll: " + question + "]"
        newMessage.time = this.getCurrentTime()
        newMessage.isSent = true
        newMessage.status = "sending"
        newMessage.senderId = this.currentUserId
        newMessage.messageType = "poll"
        newMessage.mediaDescription = "[Poll]"
        newMessage.pollQuestion = question
        
        let newList = ArrayList<Message>()
        for (msg in this.messageList) { newList.add(msg) }
        newList.add(newMessage)
        launch { this.messageList = newList }
        
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        let replyId = Int32(this.replyToMsgId)
        launch { this.cancelReply() }
        
        spawn {
            this._pollingPaused = true
            try {
                let messageService = getRealMessageService()
                let result = messageService.sendPoll(
                    peerTypeCopy,
                    chatIdCopy,
                    question,
                    options,
                    replyToMsgId: replyId
                )
                if (result.success) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Poll sent successfully")
                    if (result.messageId != 0) {
                        newMessage.id = Int64(result.messageId)
                        newMessage.time = formatMessageTime(Int64(result.date))
                        newMessage.status = "sent"
                    }
                    try {
                        let historyResponse = messageService.getHistory(
                            peerTypeCopy,
                            chatIdCopy,
                            limit: 30
                        )
                        let messages = this.convertTLMessages(historyResponse)
                        launch { this.messageList = messages }
                        this.downloadPhotosForMessages(messages)
                    } catch (e2: Exception) {
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Post-poll refresh failed: ${e2}")
                    }
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Poll send failed: ${result.errorMessage}")
                    newMessage.status = "failed"
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendPoll exception: ${e}")
                newMessage.status = "failed"
            }
            this._pollingPaused = false
        }
    }

    // ==================== Phase P7A-2: 发送联系人卡片 ====================

    /**
     * 发送联系人卡片消息
     * 
     * 创建本地占位消息 → 暂停 polling → messages.sendMedia(InputMediaContact) → 刷新列表
     * 
     * @param phoneNumber 电话号码
     * @param firstName 名
     * @param lastName 姓
     * @param vcard vCard 字符串（可为空）
     */
    public func sendContact(phoneNumber: String, firstName: String, lastName: String, vcard: String): Unit {
        this.messageIdCounter += 1
        let displayName = if (lastName.size > 0) { firstName + " " + lastName } else { firstName }
        let newMessage = Message()
        newMessage.id = this.messageIdCounter
        newMessage.content = "[Contact: " + displayName + " " + phoneNumber + "]"
        newMessage.time = this.getCurrentTime()
        newMessage.isSent = true
        newMessage.status = "sending"
        newMessage.senderId = this.currentUserId
        newMessage.messageType = "contact"
        newMessage.mediaDescription = "[Contact]"
        
        let newList = ArrayList<Message>()
        for (msg in this.messageList) { newList.add(msg) }
        newList.add(newMessage)
        launch { this.messageList = newList }
        
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        let replyId = Int32(this.replyToMsgId)
        launch { this.cancelReply() }
        
        spawn {
            this._pollingPaused = true
            try {
                let messageService = getRealMessageService()
                let result = messageService.sendContact(
                    peerTypeCopy,
                    chatIdCopy,
                    phoneNumber,
                    firstName,
                    lastName,
                    vcard: vcard,
                    replyToMsgId: replyId
                )
                if (result.success) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Contact sent successfully")
                    if (result.messageId != 0) {
                        newMessage.id = Int64(result.messageId)
                        newMessage.time = formatMessageTime(Int64(result.date))
                        newMessage.status = "sent"
                    }
                    try {
                        let historyResponse = messageService.getHistory(
                            peerTypeCopy,
                            chatIdCopy,
                            limit: 30
                        )
                        let messages = this.convertTLMessages(historyResponse)
                        launch { this.messageList = messages }
                        this.downloadPhotosForMessages(messages)
                    } catch (e2: Exception) {
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Post-contact refresh failed: ${e2}")
                    }
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Contact send failed: ${result.errorMessage}")
                    newMessage.status = "failed"
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendContact exception: ${e}")
                newMessage.status = "failed"
            }
            this._pollingPaused = false
        }
    }

    // ==================== Phase P7A-1: 发送位置消息 ====================

    /**
     * 发送地理位置消息
     * 
     * 创建本地占位消息 → 暂停 polling → messages.sendMedia(InputMediaGeoPoint) → 刷新列表
     * 
     * @param lat 纬度
     * @param lng 经度
     */
    public func sendLocation(lat: Float64, lng: Float64): Unit {
        this.messageIdCounter += 1
        let newMessage = Message()
        newMessage.id = this.messageIdCounter
        newMessage.content = "[Location]"
        newMessage.time = this.getCurrentTime()
        newMessage.isSent = true
        newMessage.status = "sending"
        newMessage.senderId = this.currentUserId
        newMessage.messageType = "location"
        newMessage.mediaDescription = "[Location]"
        newMessage.locationLat = lat
        newMessage.locationLng = lng
        
        let newList = ArrayList<Message>()
        for (msg in this.messageList) { newList.add(msg) }
        newList.add(newMessage)
        launch { this.messageList = newList }
        
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        let replyId = Int32(this.replyToMsgId)
        launch { this.cancelReply() }
        
        spawn {
            this._pollingPaused = true
            try {
                let messageService = getRealMessageService()
                let result = messageService.sendLocation(
                    peerTypeCopy,
                    chatIdCopy,
                    lat,
                    lng,
                    replyToMsgId: replyId
                )
                if (result.success) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Location sent successfully")
                    if (result.messageId != 0) {
                        newMessage.id = Int64(result.messageId)
                        newMessage.time = formatMessageTime(Int64(result.date))
                        newMessage.status = "sent"
                    }
                    try {
                        let historyResponse = messageService.getHistory(
                            peerTypeCopy,
                            chatIdCopy,
                            limit: 30
                        )
                        let messages = this.convertTLMessages(historyResponse)
                        launch { this.messageList = messages }
                        this.downloadPhotosForMessages(messages)
                    } catch (e2: Exception) {
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Post-location refresh failed: ${e2}")
                    }
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Location send failed: ${result.errorMessage}")
                    newMessage.status = "failed"
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendLocation exception: ${e}")
                newMessage.status = "failed"
            }
            this._pollingPaused = false
        }
    }

    /**
     * 发送实时位置消息
     * 
     * 创建本地占位消息 → 暂停 polling → messages.sendMedia(InputMediaGeoLive) → 刷新列表
     * 
     * @param lat 纬度
     * @param lng 经度
     * @param period 分享持续时间（秒）
     */
    public func sendLiveLocation(lat: Float64, lng: Float64, period: Int32): Unit {
        this.messageIdCounter += 1
        let newMessage = Message()
        newMessage.id = this.messageIdCounter
        newMessage.content = "[Live Location]"
        newMessage.time = this.getCurrentTime()
        newMessage.isSent = true
        newMessage.status = "sending"
        newMessage.senderId = this.currentUserId
        newMessage.messageType = "location"
        newMessage.mediaDescription = "[Live Location]"
        newMessage.locationLat = lat
        newMessage.locationLng = lng
        newMessage.isLiveLocation = true
        newMessage.liveLocationPeriod = period
        
        let newList = ArrayList<Message>()
        for (msg in this.messageList) { newList.add(msg) }
        newList.add(newMessage)
        launch { this.messageList = newList }
        
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        let replyId = Int32(this.replyToMsgId)
        launch { this.cancelReply() }
        
        spawn {
            this._pollingPaused = true
            try {
                let messageService = getRealMessageService()
                let result = messageService.sendLiveLocation(
                    peerTypeCopy,
                    chatIdCopy,
                    lat,
                    lng,
                    period: period,
                    replyToMsgId: replyId
                )
                if (result.success) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Live location sent successfully")
                    if (result.messageId != 0) {
                        newMessage.id = Int64(result.messageId)
                        newMessage.time = formatMessageTime(Int64(result.date))
                        newMessage.status = "sent"
                    }
                    try {
                        let historyResponse = messageService.getHistory(
                            peerTypeCopy,
                            chatIdCopy,
                            limit: 30
                        )
                        let messages = this.convertTLMessages(historyResponse)
                        launch { this.messageList = messages }
                        this.downloadPhotosForMessages(messages)
                    } catch (e2: Exception) {
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Post-live-location refresh failed: ${e2}")
                    }
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Live location send failed: ${result.errorMessage}")
                    newMessage.status = "failed"
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendLiveLocation exception: ${e}")
                newMessage.status = "failed"
            }
            this._pollingPaused = false
        }
    }

    // ==================== Phase A5: 回复管理 ====================
    
    /**
     * 设置回复目标消息
     */
    public func setReplyTo(messageId: Int64, text: String, senderName: String) {
        this.replyToMsgId = messageId
        this.replyToText = if (text.size > 100) { text[0..100] + "..." } else { text }
        this.replyToSenderName = senderName
        // 清除编辑状态（回复和编辑互斥）
        this.editingMsgId = 0
        this.editingOriginalText = ""
    }
    
    /**
     * 取消回复
     */
    public func cancelReply() {
        this.replyToMsgId = 0
        this.replyToText = ""
        this.replyToSenderName = ""
    }
    
    // ==================== Phase A5: 编辑管理 ====================
    
    /**
     * 开始编辑消息
     */
    public func startEditing(messageId: Int64, originalText: String) {
        this.editingMsgId = messageId
        this.editingOriginalText = originalText
        this.inputText = originalText
        // 清除回复状态
        this.cancelReply()
    }
    
    /**
     * 确认编辑
     */
    public func confirmEdit(newText: String) {
        let msgId = Int32(this.editingMsgId)
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        
        // 本地乐观更新
        for (msg in this.messageList) {
            if (msg.id == this.editingMsgId) {
                msg.content = newText
                msg.isEdited = true
                break
            }
        }
        // 触发 UI 刷新
        let updatedList = ArrayList<Message>()
        for (m in this.messageList) { updatedList.add(m) }
        this.messageList = updatedList
        
        this.cancelEdit()
        
        // 服务端编辑（暂停 polling 避免并发 MTProto 访问）
        spawn {
            this._pollingPaused = true
            try {
                let svc = getRealMessageService()
                let success = svc.editMessage(peerTypeCopy, chatIdCopy, msgId, newText)
                if (success) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Message edited successfully")
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Edit failed on server")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Edit exception: ${e}")
            }
            this._pollingPaused = false
        }
    }
    
    /**
     * 取消编辑
     */
    public func cancelEdit() {
        this.editingMsgId = 0
        this.editingOriginalText = ""
        this.inputText = ""
    }
    
    // ==================== Phase A5: 删除消息（服务端 + 本地）====================
    
    public func deleteMessage(messageId: Int64) {
        // 本地删除
        let newList = ArrayList<Message>()
        for (msg in this.messageList) {
            if (msg.id != messageId) {
                newList.add(msg)
            }
        }
        this.messageList = newList
        
        // 服务端删除（暂停 polling 避免并发 MTProto 访问）
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        let msgIdCopy = Int32(messageId)
        spawn {
            this._pollingPaused = true
            try {
                let svc = getRealMessageService()
                let ids = ArrayList<Int32>()
                ids.add(msgIdCopy)
                let _ = svc.deleteMessages(peerTypeCopy, chatIdCopy, ids)
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Delete exception: ${e}")
            }
            this._pollingPaused = false
        }
    }
    
    // ==================== Phase P0-1: 转发消息（真实 API 调用）====================
    
    /**
     * 转发消息到目标对话
     * 
     * 数据流: UI → forwardMessage → RealMessageService.forwardMessages
     *   → messages.forwardMessages TL → MTProtoClient.sendRequest
     * 
     * 转发完成后如果目标是当前聊天，自动刷新消息列表
     */
    public func forwardMessage(messageId: Int64, toPeerType: String, toPeerId: Int64): Unit {
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        let msgIdCopy = Int32(messageId)
        
        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Forwarding msg ${messageId} to ${toPeerType}:${toPeerId}")
        
        spawn {
            this._pollingPaused = true
            try {
                let svc = getRealMessageService()
                let ids = ArrayList<Int32>()
                ids.add(msgIdCopy)
                let success = svc.forwardMessages(
                    peerTypeCopy,
                    chatIdCopy,
                    toPeerType,
                    toPeerId,
                    ids
                )
                if (success) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Message forwarded successfully")
                    // 如果目标是当前聊天，刷新消息列表以显示转发的消息
                    if (toPeerId == chatIdCopy && toPeerType == peerTypeCopy) {
                        try {
                            let messageService = getRealMessageService()
                            let historyResponse = messageService.getHistory(
                                peerTypeCopy,
                                chatIdCopy,
                                limit: 30
                            )
                            let messages = this.convertTLMessages(historyResponse)
                            launch { this.messageList = messages }
                            this.downloadPhotosForMessages(messages)
                        } catch (e2: Exception) {
                            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Post-forward refresh failed: ${e2}")
                        }
                    }
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Forward failed on server")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Forward exception: ${e}")
            }
            this._pollingPaused = false
        }
    }

    // ==================== Phase Q10: 消息置顶 ====================

    /**
     * 置顶一条消息
     * 本地记录置顶状态 + 异步发送到服务端
     */
    public func pinMessage(messageId: Int64, messageText: String) {
        this.pinnedMessageId = messageId
        this.pinnedMessageText = if (messageText.size > 100) { messageText[0..100] + "..." } else { messageText }
        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Pin message: ${messageId}")

        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        let msgIdCopy = Int32(messageId)
        spawn {
            this._pollingPaused = true
            try {
                let svc = getRealMessageService()
                let success = svc.pinMessage(peerTypeCopy, chatIdCopy, msgIdCopy)
                if (success) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Message pinned on server")
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Pin failed on server")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Pin exception: ${e}")
            }
            this._pollingPaused = false
        }
    }

    /**
     * 取消置顶消息
     */
    public func unpinMessage() {
        let msgId = Int32(this.pinnedMessageId)
        this.pinnedMessageId = 0
        this.pinnedMessageText = ""
        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Unpin message: ${msgId}")

        if (msgId <= 0) { return }
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        spawn {
            this._pollingPaused = true
            try {
                let svc = getRealMessageService()
                let success = svc.unpinMessage(peerTypeCopy, chatIdCopy, msgId)
                if (success) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Message unpinned on server")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Unpin exception: ${e}")
            }
            this._pollingPaused = false
        }
    }

    // ==================== Phase P5-1: 投票 ====================

    /**
     * Send a vote on a poll option.
     * Updates local state optimistically, then sends messages.sendVote to server.
     */
    public func sendVote(messageId: Int64, optionIndex: Int64): Unit {
        // Find the message
        var targetMsg: Option<Message> = None
        for (m in this.messageList) {
            if (m.id == messageId) {
                targetMsg = Some(m)
                break
            }
        }
        match (targetMsg) {
            case None =>
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendVote: message ${messageId} not found")
                return
            case Some(msg) =>
                if (msg.pollClosed) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendVote: poll is closed")
                    return
                }
                if (optionIndex < 0 || optionIndex >= Int64(msg.pollOptions.size)) { return }

                let opt = msg.pollOptions[optionIndex]
                let optData = opt.optionData

                // Optimistic local update
                opt.chosen = true
                opt.voters = opt.voters + 1
                msg.pollTotalVoters = msg.pollTotalVoters + 1
                // Recalculate percentages
                for (o in msg.pollOptions) {
                    o.percentage = if (msg.pollTotalVoters > 0) { o.voters * 100 / msg.pollTotalVoters } else { 0 }
                }

                let chatIdCopy = this.chatId
                let peerTypeCopy = this.peerType
                let msgIdCopy = Int32(messageId)

                spawn {
                    try {
                        let client = getMTProtoClient()
                        let svc = getRealMessageService()
                        let req = MessagesSendVote()
                        req.msgId = msgIdCopy
                        req.peer = svc.buildInputPeer(peerTypeCopy, chatIdCopy)
                        req.options.add(optData)
                        let response = client.sendRequest(req.toBytes())
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendVote success: msgId=${msgIdCopy}, optIdx=${optionIndex}, resp=${response.size} bytes")
                    } catch (e: Exception) {
                        Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendVote failed: ${e}")
                        // Revert optimistic update
                        opt.chosen = false
                        opt.voters = opt.voters - 1
                        msg.pollTotalVoters = msg.pollTotalVoters - 1
                        for (o in msg.pollOptions) {
                            o.percentage = if (msg.pollTotalVoters > 0) { o.voters * 100 / msg.pollTotalVoters } else { 0 }
                        }
                    }
                }
        }
    }

    // ==================== Phase H6: 消息 Reactions ====================
    
    /**
     * 切换消息反应（点赞/爱心等）
     * 
     * 逻辑：
     * - 如果当前用户已选中该 emoji → 移除反应
     * - 如果当前用户未选中该 emoji → 发送该反应
     * 
     * 采用乐观更新：先本地更新 UI，再异步发送到服务端
     * 使用 _pollingPaused 机制避免与 polling 的 MTProto 并发
     */
    public func toggleReaction(messageId: Int64, emoji: String): Unit {
        // 查找目标消息
        var targetMsg: Option<Message> = None
        for (msg in this.messageList) {
            if (msg.id == messageId) {
                targetMsg = Some(msg)
                break
            }
        }
        
        let msg = match (targetMsg) {
            case Some(m) => m
            case None =>
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] toggleReaction: message ${messageId} not found")
                return
        }
        
        // 检查当前用户是否已选中该 emoji
        var alreadySelected = false
        for (r in msg.reactions) {
            if (r.emoji == emoji && r.isSelected) {
                alreadySelected = true
                break
            }
        }
        
        // 乐观更新本地 UI（peerInitials 在服务端刷新后会重新计算）
        if (alreadySelected) {
            // 移除当前用户的反应
            let newReactions = ArrayList<ReactionData>()
            for (r in msg.reactions) {
                if (r.emoji == emoji) {
                    if (r.count > 1) {
                        // 还有其他人的反应，只减1并取消选中
                        let updated = ReactionData(emoji: r.emoji, count: r.count - 1, isSelected: false, peerInitials: r.peerInitials)
                        newReactions.add(updated)
                    }
                    // count == 1 且是自己的 → 不添加（完全移除）
                } else {
                    newReactions.add(r)
                }
            }
            msg.reactions = newReactions
        } else {
            // 添加反应
            var found = false
            let newReactions = ArrayList<ReactionData>()
            for (r in msg.reactions) {
                if (r.emoji == emoji) {
                    // 已存在该 emoji，增加计数并标记选中
                    let updated = ReactionData(emoji: r.emoji, count: r.count + 1, isSelected: true, peerInitials: r.peerInitials)
                    newReactions.add(updated)
                    found = true
                } else {
                    // 取消其他 emoji 的选中状态（Telegram 只允许一个 reaction）
                    if (r.isSelected) {
                        if (r.count > 1) {
                            let updated = ReactionData(emoji: r.emoji, count: r.count - 1, isSelected: false, peerInitials: r.peerInitials)
                            newReactions.add(updated)
                        }
                        // count == 1 且是自己的 → 移除
                    } else {
                        newReactions.add(r)
                    }
                }
            }
            if (!found) {
                // 全新的 emoji reaction（peerInitials 在服务端刷新后填充）
                newReactions.add(ReactionData(emoji: emoji, count: 1, isSelected: true, peerInitials: ""))
            }
            msg.reactions = newReactions
        }
        
        // 触发 UI 刷新
        let updatedList = ArrayList<Message>()
        for (m in this.messageList) { updatedList.add(m) }
        this.messageList = updatedList
        
        // 异步发送到服务端
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        let msgIdCopy = Int32(messageId)
        let emojiCopy = if (alreadySelected) { "" } else { emoji }
        spawn {
            this._pollingPaused = true
            try {
                let svc = getRealMessageService()
                if (emojiCopy.size > 0) {
                    let success = svc.sendReaction(peerTypeCopy, chatIdCopy, msgIdCopy, emojiCopy)
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] sendReaction result: ${success}")
                } else {
                    let success = svc.removeReaction(peerTypeCopy, chatIdCopy, msgIdCopy)
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] removeReaction result: ${success}")
                }
                // 操作完成后拉取最新消息以同步服务端状态
                try {
                    let messageService = getRealMessageService()
                    let historyResponse = messageService.getHistory(
                        peerTypeCopy,
                        chatIdCopy,
                        limit: 30
                    )
                    let messages = this.convertTLMessages(historyResponse)
                    launch { this.messageList = messages }
                    this.downloadPhotosForMessages(messages)
                } catch (e2: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomVM] Post-reaction refresh failed: ${e2}")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] toggleReaction exception: ${e}")
            }
            this._pollingPaused = false
        }
    }
    
    // ==================== 加载更多历史 ====================

    public func loadMoreHistory() {
        if (!this.hasMoreHistory || this.isLoading) { return }
        this.isLoading = true
        
        var oldestId: Int32 = 0
        if (!this.messageList.isEmpty()) {
            oldestId = Int32(this.messageList[0].id)
        }
        
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        let oldestIdCopy = oldestId
        
        spawn {
            try {
                let messageService = getRealMessageService()
                let historyResponse = messageService.getHistory(
                    peerTypeCopy,
                    chatIdCopy,
                    limit: 20,
                    offsetId: oldestIdCopy
                )
                
                let olderMessages = this.convertTLMessages(historyResponse)
                
                // 插入到列表头部
                let newList = ArrayList<Message>()
                for (m in olderMessages) { newList.add(m) }
                for (m in this.messageList) { newList.add(m) }
                
                let hasMore = historyResponse.messages.size >= 20
                launch {
                    this.messageList = newList
                    this.hasMoreHistory = hasMore
                    this.isLoading = false
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Load more failed: ${e}")
                launch { this.isLoading = false }
            }
        }
    }
    
    // ==================== Phase P5-11: 已读回执处理 ====================
    
    /**
     * 注册 readOutbox 实时更新回调
     * 当对方阅读我发送的消息时，UpdatesManager 推送 (peerId, maxId)
     * 更新本地消息状态为 "read"，触发 UI 蓝色双勾显示
     */
    private func registerReadOutboxHandler(): Unit {
        let chatIdCopy = this.chatId
        getUpdatesManager().setReadOutboxHandler({ peerId: Int64, maxId: Int32 =>
            if (peerId == chatIdCopy) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] ReadOutbox push: maxId=${maxId}")
                this._readOutboxMaxId = maxId
                setReadOutboxMaxId(peerId, maxId)
                this.applyReadOutboxStatus(maxId)
            }
        })
    }
    
    /**
     * 将所有已发送消息（id <= maxId）的状态更新为 "read"
     * 触发 UI 刷新使双勾变蓝
     */
    private func applyReadOutboxStatus(maxId: Int32): Unit {
        var changed = false
        for (m in this.messageList) {
            if (m.isSent && m.status != "read" && m.status != "sending" && m.status != "failed") {
                if (Int32(m.id) <= maxId) {
                    m.status = "read"
                    changed = true
                }
            }
        }
        if (changed) {
            let updatedList = ArrayList<Message>()
            for (m in this.messageList) { updatedList.add(m) }
            this.messageList = updatedList
        }
    }
    
    /**
     * 初始加载/轮询后，根据缓存的 readOutboxMaxId 设置消息已读状态
     */
    private func applyReadOutboxStatusToMessages(messages: ArrayList<Message>): Unit {
        let maxId = this._readOutboxMaxId
        if (maxId <= 0) { return }
        for (m in messages) {
            if (m.isSent && m.status == "sent") {
                if (Int32(m.id) <= maxId) {
                    m.status = "read"
                }
            }
        }
    }

    // ==================== 标记已读 ====================

    public func markAsRead() {
        if (this.messageList.isEmpty()) { return }
        let lastMsg = this.messageList[this.messageList.size - 1]
        let chatIdCopy = this.chatId
        let peerTypeCopy = this.peerType
        let maxIdCopy = Int32(lastMsg.id)
        spawn {
            let messageService = getRealMessageService()
            messageService.markAsRead(peerTypeCopy, chatIdCopy, maxIdCopy)
        }
    }
    
    public func receiveMessage(content: String, senderId: Int64, senderName: String) {
        this.messageIdCounter += 1
        let newMessage = Message()
        newMessage.id = this.messageIdCounter
        newMessage.content = content
        newMessage.time = this.getCurrentTime()
        newMessage.isSent = false
        newMessage.status = "received"
        newMessage.senderId = senderId
        newMessage.senderName = senderName
        let newList = ArrayList<Message>()
        for (m in this.messageList) { newList.add(m) }
        newList.add(newMessage)
        this.messageList = newList
    }
    
    public func getLastMessage(): Option<Message> {
        if (this.messageList.isEmpty()) { return None<Message> }
        return Some(this.messageList[this.messageList.size - 1])
    }
    
    public func clearMessages() {
        this.messageList = ArrayList<Message>()
    }
    
    private func getCurrentTime(): String {
        return "15:30"
    }
    
    // ==================== Phase R4: 实时推送消息接收 ====================
    
    /**
     * 从 UpdatesManager 推送接收新消息
     * 
     * 检查消息是否属于当前聊天，如果是则追加到 messageList 末尾。
     * 避免重复（检查 ID 是否已存在）。
     */
    public func onNewMessagePush(msg: Message): Unit {
        // 检查是否属于当前聊天
        // 消息的 chatId 可能是发送者 ID（私聊）或群 ID（群聊）
        // 不做严格匹配 — 由调用方确保
        
        // 检查重复
        for (existing in this.messageList) {
            if (existing.id == msg.id) {
                Hilog.info(0, "CjTelegram", "[ChatRoomVM] Duplicate push message ignored: id=${msg.id}")
                return
            }
        }
        
        // 追加到列表末尾
        let updatedList = ArrayList<Message>()
        for (m in this.messageList) { updatedList.add(m) }
        updatedList.add(msg)
        this.messageList = updatedList
        
        Hilog.info(0, "CjTelegram", "[ChatRoomVM] Push message added: id=${msg.id}, type=${msg.messageType}")
        
        // 如有照片，异步下载
        let newList = ArrayList<Message>()
        newList.add(msg)
        this.downloadPhotosForMessages(newList)
    }
    
    /**
     * Phase R5: 从 UpdatesManager 推送接收编辑消息
     * 
     * 查找并替换 messageList 中对应 ID 的消息。
     */
    public func onEditMessagePush(msg: Message): Unit {
        let updatedList = ArrayList<Message>()
        var found = false
        for (existing in this.messageList) {
            if (existing.id == msg.id) {
                // 替换为编辑后的版本（保留照片本地路径）
                if (existing.photoLocalPath.size > 0 && msg.photoLocalPath.size == 0) {
                    msg.photoLocalPath = existing.photoLocalPath
                }
                if (existing.documentLocalPath.size > 0 && msg.documentLocalPath.size == 0) {
                    msg.documentLocalPath = existing.documentLocalPath
                }
                // P7B-1: 保留网页预览缩略图路径
                if (existing.webPagePhotoLocalPath.size > 0 && msg.webPagePhotoLocalPath.size == 0) {
                    msg.webPagePhotoLocalPath = existing.webPagePhotoLocalPath
                }
                updatedList.add(msg)
                found = true
            } else {
                updatedList.add(existing)
            }
        }
        if (found) {
            this.messageList = updatedList
            let msgId = msg.id
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Edit push: updated message id=${msgId}")
        }
    }
    
    /**
     * Phase R5: 从 UpdatesManager 推送接收删除消息
     * 
     * 从 messageList 中移除指定 ID 的消息。
     */
    public func onDeleteMessagesPush(ids: ArrayList<Int64>): Unit {
        if (ids.isEmpty()) { return }
        
        // 构建删除 ID 集合
        let deleteSet = HashMap<Int64, Bool>()
        for (id in ids) { deleteSet[id] = true }
        
        let updatedList = ArrayList<Message>()
        var deletedCount: Int64 = 0
        for (m in this.messageList) {
            if (deleteSet.contains(m.id)) {
                deletedCount += 1
            } else {
                updatedList.add(m)
            }
        }
        
        if (deletedCount > 0) {
            this.messageList = updatedList
            Hilog.info(0, "CjTelegram", "[ChatRoomVM] Delete push: removed ${deletedCount} messages")
        }
    }
}

// formatMessageTime() 和 getNameInitials() 已移至 services/RealMessageService.cj
// viewmodels 通过 import ohos_app_cangjie_entry.services.* 自动可用
