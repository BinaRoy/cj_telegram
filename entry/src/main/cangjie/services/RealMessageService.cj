package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.*
import ohos_app_cangjie_entry.models.*
import std.collection.ArrayList
import std.collection.HashMap
import std.random.Random
/**
 * 真实消息服务（Phase Q1 统一解析 pipeline）
 * 
 * 对应 TelegramHarmony 的 RealMessageService.ets
 * 
 * 统一消息解析架构:
 * - parseMessage(): 统一消息解析入口，TLMessage → Message
 * - parseMessageMedia(): 媒体类型分发器
 *   - parsePhotoMedia(): 照片媒体
 *   - parseDocumentMedia(): 文档类媒体（视频/语音/音频/文件/GIF/贴纸）
 *     - parseVideoAttributes(): 视频属性
 *     - parseAudioAttributes(): 音频/语音属性
 *     - (Q2: voice 波形数据)
 *     - (Q3: sticker 贴纸信息)
 *     - (Q4: gif 动画信息)
 * - parseMessageReactionsData(): Reactions 数据
 * 
 * 发送功能:
 * - sendMessage, sendMessageWithReply, deleteMessages, editMessage
 * - forwardMessages, searchMessages, sendPhoto, sendDocument
 */

// ==================== Phase Q6: 发送响应结果 ====================

/**
 * 发送消息/媒体后服务端返回的解析结果
 * 
 * 对应 TelegramHarmony parseSendMessageResponse / parseSendMediaResponse
 * 核心字段：
 * - success: 请求是否成功
 * - messageId: 服务端分配的真实消息 ID（来自 updateShortSentMessage）
 * - pts: 服务端 pts 值（用于后续同步）
 * - date: 服务端时间戳
 * - errorCode / errorMessage: RPC 错误信息
 */
public class SendMessageResult {
    public var success: Bool = false
    public var messageId: Int32 = 0
    public var pts: Int32 = 0
    public var ptsCount: Int32 = 0
    public var date: Int32 = 0
    public var errorCode: Int32 = 0
    public var errorMessage: String = ""

    public init() {}

    public init(success: Bool, messageId: Int32, pts: Int32, date: Int32) {
        this.success = success
        this.messageId = messageId
        this.pts = pts
        this.date = date
    }
}

// ==================== 公共工具函数 ====================

/**
 * 格式化消息时间戳为 "HH:MM" 字符串
 */
public func formatMessageTime(timestamp: Int64): String {
    let hours = (timestamp % 86400) / 3600
    let minutes = (timestamp % 3600) / 60
    let hStr = if (hours < 10) { "0${hours}" } else { "${hours}" }
    let mStr = if (minutes < 10) { "0${minutes}" } else { "${minutes}" }
    return "${hStr}:${mStr}"
}

/**
 * 从名字中提取首字母缩写
 * 
 * 例如: "Hao Yuan" → "HY", "Alice" → "A", "John Doe" → "JD"
 * 支持 Unicode 名字（中文、俄文等）
 */
public func getNameInitials(name: String): String {
    if (name.size == 0) { return "" }
    let runes = name.toRuneArray()
    var result = ""
    var takeNext = true
    for (r in runes) {
        if (r.toString() == " ") {
            takeNext = true
        } else if (takeNext) {
            result = result + r.toString()
            takeNext = false
        }
    }
    return result
}
private var _realMessageServiceInstance: Option<RealMessageService> = None

public func getRealMessageService(): RealMessageService {
    match (_realMessageServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = RealMessageService()
            _realMessageServiceInstance = Some(inst)
            return inst
    }
}

public class RealMessageService {
    // accessHash 缓存
    private var userAccessHashes = HashMap<Int64, Int64>()
    private var channelAccessHashes = HashMap<Int64, Int64>()
    private static let _rand = Random()

    // ==================== 缓存管理 ====================

    public func cacheUserAccessHash(userId: Int64, accessHash: Int64) {
        this.userAccessHashes[userId] = accessHash
    }

    public func getAccessHashForUser(userId: Int64): Int64 {
        if (this.userAccessHashes.contains(userId)) {
            return this.userAccessHashes[userId]
        }
        return 0
    }

    public func cacheChannelAccessHash(channelId: Int64, accessHash: Int64) {
        this.channelAccessHashes[channelId] = accessHash
    }

    // ==================== Q1: 统一消息解析 pipeline ====================

    /**
     * 统一消息解析入口
     * 
     * 将 TLMessage (从 TLDialogs 反序列化) 转换为 UI Message 模型。
     * 所有媒体类型通过 parseMessageMedia() 分发到各子解析器。
     * 
     * 对应 TelegramHarmony RealMessageService.ets 的:
     *   parseMessage() → parseMessageContent() → parseMessageMedia()
     * 
     * @param tlMsg TL 层反序列化得到的消息对象
     * @param currentUserId 当前登录用户 ID（用于判断 isSent）
     * @param userNames 用户 ID → 显示名称的查找表
     * @return 完全填充的 UI Message 模型
     */
    public func parseMessage(
        tlMsg: TLMessage,
        currentUserId: Int64,
        userNames: HashMap<Int64, String>
    ): Message {
        let msg = Message()

        // ====== 基础字段 ======
        msg.id = Int64(tlMsg.id)
        msg.content = tlMsg.message
        msg.time = formatMessageTime(Int64(tlMsg.date))
        msg.rawTimestamp = Int64(tlMsg.date)

        // ====== 发送者信息 ======
        let fromUserId: Int64 = match (tlMsg.fromId) {
            case Some(peer) => peer.id
            case None => 0
        }
        msg.isSent = (fromUserId == currentUserId)
        // Phase P5-11: 发送消息默认 "sent"，收到消息不显示状态
        // readOutboxMaxId 在 parseMessages() 后由 ViewModel 应用
        msg.status = if (fromUserId == currentUserId) { "sent" } else { "read" }
        msg.senderId = fromUserId
        if (userNames.contains(fromUserId)) {
            msg.senderName = userNames[fromUserId]
        }

        // ====== 消息类型判定 ======
        msg.messageType = this.determineMessageType(tlMsg)
        msg.mediaDescription = tlMsg.mediaDescription

        // ====== Phase T3: 通话消息数据 ======
        if (tlMsg.callId != 0) {
            msg.isCallMessage = true
            msg.callDuration = tlMsg.callDuration
            msg.messageType = "phone_call"
            // Map call reason constructor to string
            if (tlMsg.callReason == 0x85e42301) {
                msg.callReason = "missed"
            } else if (tlMsg.callReason == 0xfaf7e8c9) {
                msg.callReason = "busy"
            } else if (tlMsg.callReason == 0xe095c1a0) {
                msg.callReason = "disconnect"
            } else if (tlMsg.callReason == 0x57adc690) {
                msg.callReason = "hangup"
            }
        }

        // ====== 回复 / 转发 / 编辑 / 置顶 / 频道 ======
        msg.replyToMsgId = Int64(tlMsg.replyToMsgId)
        msg.forwardFromName = tlMsg.fwdFromName
        msg.isEdited = (tlMsg.editDate > 0)
        msg.isPinned = tlMsg.isPinned
        msg.views = Int64(tlMsg.views)

        // ====== Phase Q11: 富文本实体 ======
        this.parseTextEntities(tlMsg, msg)

        // ====== 媒体解析分发 ======
        this.parseMessageMedia(tlMsg, msg)

        // ====== Reactions ======
        this.parseMessageReactionsData(tlMsg, msg, userNames)

        return msg
    }

    /**
     * 批量解析消息列表
     * 
     * 将 MessagesHistoryResponse 中的 TLMessage 列表转换为 UI Message 列表。
     * 包含：解析 → 反转排序（旧→新）→ 填充回复预览。
     * 
     * @param historyResponse getHistory/searchMessages 的响应
     * @param currentUserId 当前登录用户 ID
     * @param photoPathCache 已下载照片的路径缓存（photoId/docId → localPath）
     * @return 按时间正序排列的 Message 列表
     */
    public func parseMessages(
        historyResponse: MessagesHistoryResponse,
        currentUserId: Int64,
        photoPathCache: HashMap<Int64, String>
    ): ArrayList<Message> {
        // 构建用户名查找表
        let userNames = HashMap<Int64, String>()
        for (user in historyResponse.users) {
            var name = user.firstName
            if (user.lastName.size > 0) { name = name + " " + user.lastName }
            userNames[user.id] = name
        }

        // 逐条解析（Telegram 返回按时间倒序）
        let rawMessages = ArrayList<Message>()
        for (tlMsg in historyResponse.messages) {
            if (tlMsg.isEmpty) { continue }
            let msg = this.parseMessage(tlMsg, currentUserId, userNames)

            // 从缓存恢复已下载路径
            if (msg.photoId != 0 && photoPathCache.contains(msg.photoId)) {
                msg.photoLocalPath = photoPathCache[msg.photoId]
            }
            if (msg.documentId != 0 && photoPathCache.contains(msg.documentId)) {
                msg.documentLocalPath = photoPathCache[msg.documentId]
            }
            // P7B-1: 恢复网页预览缩略图路径
            if (msg.webPagePhotoId != 0 && photoPathCache.contains(msg.webPagePhotoId)) {
                msg.webPagePhotoLocalPath = photoPathCache[msg.webPagePhotoId]
            }

            rawMessages.add(msg)
        }

        // 反转：旧 → 新
        let messages = ArrayList<Message>()
        var i = rawMessages.size - 1
        while (i >= 0) {
            messages.add(rawMessages[i])
            i -= 1
        }

        // 填充回复预览文本
        let msgMap = HashMap<Int64, Message>()
        for (m in messages) { msgMap[m.id] = m }
        for (m in messages) {
            if (m.replyToMsgId > 0 && msgMap.contains(m.replyToMsgId)) {
                let replyMsg = msgMap[m.replyToMsgId]
                m.replyToText = if (replyMsg.content.size > 50) { replyMsg.content[0..50] + "..." } else { replyMsg.content }
                m.replyToSenderName = replyMsg.senderName
            }
        }

        return messages
    }

    // ==================== 消息类型判定 ====================

    /**
     * 确定消息类型
     * 
     * 优先级: service > mediaType > "text"
     */
    private func determineMessageType(tlMsg: TLMessage): String {
        if (tlMsg.isService) { return "service" }
        if (tlMsg.mediaType.size > 0) { return tlMsg.mediaType }
        return "text"
    }

    // ==================== 媒体解析分发器 ====================

    /**
     * 统一媒体解析分发器
     * 
     * 根据 TLMessage 中已解析的 mediaType 和元数据，将属性写入 Message 模型。
     * 各子解析器负责处理特定媒体类型的属性。
     * 
     * 当前支持:
     * - photo: 照片（photoId/accessHash/fileReference/dcId）
     * - video: 视频（文档元数据 + 时长/宽高）
     * - voice/audio: 音频/语音（文档元数据 + 时长/标题/演奏者）
     * - document: 通用文件（文档元数据 + 文件名/MIME）
     * 
     * 后续扩展 (由 Q2-Q11 添加):
     * - Q2: voice 波形数据提取 + VoicePlayer 集成
     * - Q3: sticker 贴纸集信息 + 渲染
     * - Q4: gif 动画 + 自动播放
     * - Q5: webpage 网页预览
     * - Q7: photo 增强（尺寸/质量选择）
     * - Q8: poll 增强（实时投票结果）
     */
    private func parseMessageMedia(tlMsg: TLMessage, msg: Message): Unit {
        // 照片媒体
        if (tlMsg.photoId != 0) {
            this.parsePhotoMedia(tlMsg, msg)
        }

        // 文档类媒体（视频/语音/音频/文件/GIF/贴纸）
        if (tlMsg.documentId != 0) {
            this.parseDocumentMedia(tlMsg, msg)
        }

        // Phase Q5: 网页预览
        if (tlMsg.webPageUrl.size > 0) {
            this.parseWebPageData(tlMsg, msg)
        }

        // Phase Q8: 投票数据
        if (tlMsg.pollId != 0) {
            this.parsePollData(tlMsg, msg)
        }

        // Phase P5-13: 位置消息
        if (tlMsg.locationLat != 0.0 || tlMsg.locationLng != 0.0) {
            msg.locationLat = tlMsg.locationLat
            msg.locationLng = tlMsg.locationLng
        }
        // Phase LOC-5: 实时位置标记 + 持续时间
        if (tlMsg.isLiveLocation) {
            msg.isLiveLocation = true
            msg.liveLocationPeriod = tlMsg.liveLocationPeriod
        }
    }

    /**
     * Phase Q7: 解析照片媒体元数据（增强版）
     * 
     * 将 TLMessage 中的照片下载信息 + 尺寸 + stripped thumb 映射到 Message 模型。
     * - photoWidth/photoHeight: 最大 PhotoSize 的分辨率，用于 UI 布局比例计算
     * - photoFileSize: 最大 PhotoSize 的文件大小
     * - strippedThumb: photoStrippedSize 的 JPEG 模糊预览，先显示再加载高清图
     */
    private func parsePhotoMedia(tlMsg: TLMessage, msg: Message): Unit {
        msg.photoId = tlMsg.photoId
        msg.photoAccessHash = tlMsg.photoAccessHash
        msg.photoFileReference = tlMsg.photoFileReference
        msg.photoDcId = tlMsg.photoDcId
        msg.photoWidth = tlMsg.photoWidth
        msg.photoHeight = tlMsg.photoHeight
        msg.photoFileSize = tlMsg.photoFileSize
        msg.strippedThumb = tlMsg.strippedThumb
    }

    /**
     * 解析文档类媒体元数据（统一入口）
     * 
     * 所有以 Document 为载体的媒体类型都经过此方法：
     * video, voice, audio, document, sticker, gif
     * 
     * 基础文档元数据（所有子类型共享）写入后，
     * 根据 mediaType 分发到特定属性解析器。
     */
    private func parseDocumentMedia(tlMsg: TLMessage, msg: Message): Unit {
        // 基础文档元数据（所有文档类型共享）
        msg.documentId = tlMsg.documentId
        msg.documentAccessHash = tlMsg.documentAccessHash
        msg.documentFileReference = tlMsg.documentFileReference
        msg.documentDcId = tlMsg.documentDcId
        msg.documentSize = tlMsg.documentSize
        msg.documentMimeType = tlMsg.documentMimeType
        msg.documentFileName = tlMsg.documentFileName

        // 根据媒体类型分发到子解析器
        let mediaType = tlMsg.mediaType
        if (mediaType == "video" || mediaType == "video_note") {
            this.parseVideoAttributes(tlMsg, msg)
        } else if (mediaType == "voice" || mediaType == "audio") {
            this.parseAudioAttributes(tlMsg, msg)
        } else if (mediaType == "sticker") {
            this.parseStickerAttributes(tlMsg, msg)
        } else if (mediaType == "gif") {
            this.parseGifAttributes(tlMsg, msg)
        }
    }

    /**
     * 解析视频属性
     */
    private func parseVideoAttributes(tlMsg: TLMessage, msg: Message): Unit {
        msg.videoDuration = tlMsg.videoDuration
        msg.videoWidth = tlMsg.videoWidth
        msg.videoHeight = tlMsg.videoHeight
    }

    /**
     * 解析音频/语音属性
     * 
     * Phase Q2: 完整解析
     * - 时长 (audioDuration)
     * - 标题/演奏者 (audioTitle/audioPerformer，仅 audio 类型)
     * - 波形数据 (audioWaveform，仅 voice 类型)
     * 
     * Telegram 的 waveform 是 5-bit 编码的压缩字节数组：
     * 每个采样点占 5 bits (0-31)，打包存储。
     * 例如 63 字节 → 100 个采样点。
     */
    private func parseAudioAttributes(tlMsg: TLMessage, msg: Message): Unit {
        msg.audioDuration = tlMsg.audioDuration
        msg.audioTitle = tlMsg.audioTitle
        msg.audioPerformer = tlMsg.audioPerformer
        msg.audioWaveform = tlMsg.audioWaveform
    }

    /**
     * Phase Q3: 解析贴纸属性
     * 
     * 捕获 alt emoji（来自 documentAttributeSticker.alt），
     * 用于在 MessageBubble 中作为 fallback 显示。
     * 贴纸文件本身（webp/tgs/webm）通过 documentId 下载。
     */
    private func parseStickerAttributes(tlMsg: TLMessage, msg: Message): Unit {
        msg.stickerAlt = tlMsg.stickerAlt
    }

    /**
     * Phase Q4: 解析 GIF 属性
     * 
     * Telegram GIF 实际是 mp4 视频 (documentAttributeAnimated + documentAttributeVideo)。
     * 复用视频的宽高属性以便 UI 进行正确的布局。
     */
    private func parseGifAttributes(tlMsg: TLMessage, msg: Message): Unit {
        msg.videoWidth = tlMsg.videoWidth
        msg.videoHeight = tlMsg.videoHeight
        msg.videoDuration = tlMsg.videoDuration
    }

    /**
     * Phase Q5: 解析网页预览数据
     * 
     * 将 TLMessage 中已解析的网页预览字段传递到 Message 模型，
     * 供 MessageBubble 的 webPreviewContent builder 渲染。
     */
    private func parseWebPageData(tlMsg: TLMessage, msg: Message): Unit {
        msg.webPageUrl = tlMsg.webPageUrl
        msg.webPageSiteName = tlMsg.webPageSiteName
        msg.webPageTitle = tlMsg.webPageTitle
        msg.webPageDescription = tlMsg.webPageDescription
        // P7B-1: 传递网页预览缩略图元数据
        msg.webPagePhotoId = tlMsg.webPagePhotoId
        msg.webPagePhotoAccessHash = tlMsg.webPagePhotoAccessHash
        msg.webPagePhotoFileReference = tlMsg.webPagePhotoFileReference
        msg.webPagePhotoDcId = tlMsg.webPagePhotoDcId
    }

    /**
     * Phase Q8: 解析投票数据
     * 
     * 将 TLMessage 中的投票选项、结果、总票数传递到 Message 模型。
     * 计算每个选项的百分比。
     */
    private func parsePollData(tlMsg: TLMessage, msg: Message): Unit {
        msg.pollId = tlMsg.pollId
        msg.pollQuestion = tlMsg.pollQuestion
        msg.pollClosed = tlMsg.pollClosed
        msg.pollQuiz = tlMsg.pollQuiz
        msg.pollMultipleChoice = tlMsg.pollMultipleChoice
        msg.pollTotalVoters = tlMsg.pollTotalVoters
        msg.pollSolution = tlMsg.pollSolution

        // 转换选项并计算百分比
        let totalVoters = tlMsg.pollTotalVoters
        for (tlOpt in tlMsg.pollOptions) {
            let opt = PollOptionData()
            opt.text = tlOpt.text
            opt.voters = tlOpt.voters
            opt.chosen = tlOpt.chosen
            opt.correct = tlOpt.correct
            opt.percentage = if (totalVoters > 0) { tlOpt.voters * 100 / totalVoters } else { 0 }
            opt.optionData = tlOpt.optionBytes
            msg.pollOptions.add(opt)
        }
    }

    // ==================== Phase Q11: 富文本实体解析 ====================

    /**
     * 将 TLTextEntity 列表转换为 TextEntityData 列表
     * 仅保留 UI 可渲染的类型：bold, italic, code, pre, textUrl, strike, underline,
     * mention, hashtag, url, email, spoiler, blockquote
     */
    private func parseTextEntities(tlMsg: TLMessage, msg: Message): Unit {
        if (tlMsg.textEntities.isEmpty()) { return }
        
        for (tlEntity in tlMsg.textEntities) {
            let entity = TextEntityData()
            entity.entityType = tlEntity.entityType
            entity.offset = tlEntity.offset
            entity.length = tlEntity.length
            entity.url = tlEntity.url
            msg.textEntityList.add(entity)
        }
    }

    // ==================== Reactions 解析 ====================

    /**
     * 解析消息 Reactions 数据
     * 
     * 将 TLReactionCount 列表映射为 ReactionData 列表，
     * 并生成回复者首字母缩写（如 "HY" 代表 "Hao Yuan"）。
     */
    private func parseMessageReactionsData(
        tlMsg: TLMessage,
        msg: Message,
        userNames: HashMap<Int64, String>
    ): Unit {
        if (tlMsg.reactions.isEmpty()) { return }

        let reactionList = ArrayList<ReactionData>()
        for (tlReaction in tlMsg.reactions) {
            if (tlReaction.emoji.size > 0) {
                // 生成回复者首字母缩写
                var initials = ""
                for (peerId in tlReaction.recentPeerIds) {
                    if (userNames.contains(peerId)) {
                        let name = userNames[peerId]
                        let nameInitials = getNameInitials(name)
                        if (nameInitials.size > 0) {
                            if (initials.size > 0) { initials = initials + "," }
                            initials = initials + nameInitials
                        }
                    }
                }
                let rd = ReactionData(
                    emoji: tlReaction.emoji,
                    count: Int64(tlReaction.count),
                    isSelected: tlReaction.isChosen,
                    peerInitials: initials
                )
                reactionList.add(rd)
            }
        }
        msg.reactions = reactionList
    }

    // ==================== 获取消息历史 ====================

    public func getHistory(
        peerType: String,
        peerId: Int64,
        limit!: Int32 = 20,
        offsetId!: Int32 = 0
    ): MessagesHistoryResponse {
        Hilog.info(0, "CjTelegram", "[RealMessageService] getHistory: peerType=${peerType}, peerId=${peerId}, limit=${limit}, offsetId=${offsetId}")
        let client = getMTProtoClient()

        let getHistory = MessagesGetHistory()
        getHistory.peer = buildInputPeer(peerType, peerId)
        getHistory.limit = limit
        getHistory.offsetId = offsetId

        let responseData = client.sendRequest(getHistory.toBytes())

        if (responseData.size == 0) {
            Hilog.info(0, "CjTelegram", "[RealMessageService] getHistory: empty response")
            return MessagesHistoryResponse()
        }

        // 检查 RPC 错误
        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                let errorCode = checkD.readInt32()
                let errorMessage = checkD.readString()
                Hilog.info(0, "CjTelegram", "[RealMessageService] getHistory RPC Error: ${errorCode} - ${errorMessage}")
                return MessagesHistoryResponse()
            }
        }

        let response = MessagesHistoryResponse.deserialize(responseData)
        Hilog.info(0, "CjTelegram", "[RealMessageService] getHistory parsed: ${response.messages.size} msgs, ${response.users.size} users")

        // 缓存 accessHash
        cacheFromResponse(response.users, response.chats)

        return response
    }

    // ==================== 发送消息 ====================

    /**
     * Phase Q6: 发送文本消息，返回解析后的服务端响应
     * 
     * 返回 SendMessageResult 包含：
     * - success: 是否成功
     * - messageId: 服务端分配的真实消息 ID
     * - date: 服务端时间戳
     * - pts: 用于后续同步
     */
    public func sendMessage(
        peerType: String,
        peerId: Int64,
        message: String
    ): SendMessageResult {
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendMessage: peerType=${peerType}, peerId=${peerId}")
        let client = getMTProtoClient()

        let sendMsg = MessagesSendMessage()
        sendMsg.peer = buildInputPeer(peerType, peerId)
        sendMsg.message = message
        sendMsg.randomId = generateRandomId()

        let responseData = client.sendRequest(sendMsg.toBytes())
        return parseSendMessageResponse(responseData, "sendMessage")
    }

    /**
     * Phase Q6: 发送带回复的消息，返回解析后的服务端响应
     */
    public func sendMessageWithReply(
        peerType: String,
        peerId: Int64,
        message: String,
        replyToMsgId: Int32
    ): SendMessageResult {
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendMessageWithReply: peerId=${peerId}, replyTo=${replyToMsgId}")
        let client = getMTProtoClient()

        let sendMsg = MessagesSendMessageWithReply()
        sendMsg.peer = buildInputPeer(peerType, peerId)
        sendMsg.message = message
        sendMsg.randomId = generateRandomId()
        sendMsg.replyToMsgId = replyToMsgId

        let responseData = client.sendRequest(sendMsg.toBytes())
        return parseSendMessageResponse(responseData, "sendMessageWithReply")
    }

    // ==================== Phase A3: 删除消息 ====================

    public func deleteMessages(
        peerType: String,
        peerId: Int64,
        messageIds: ArrayList<Int32>,
        revoke!: Bool = true
    ): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] deleteMessages: ${messageIds.size} msgs, revoke=${revoke}")
        let client = getMTProtoClient()

        if (peerType == "channel") {
            // 频道使用 channels.deleteMessages
            let req = ChannelsDeleteMessages()
            req.channel = buildInputPeer(peerType, peerId)
            req.idList = messageIds
            let responseData = client.sendRequest(req.toBytes())
            return checkSendResponse(responseData, "channelsDeleteMessages")
        } else {
            // 普通聊天使用 messages.deleteMessages
            let req = MessagesDeleteMessages()
            req.revoke = revoke
            req.idList = messageIds
            let responseData = client.sendRequest(req.toBytes())
            return checkSendResponse(responseData, "deleteMessages")
        }
    }

    // ==================== Phase A3: 编辑消息 ====================

    public func editMessage(
        peerType: String,
        peerId: Int64,
        messageId: Int32,
        newText: String
    ): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] editMessage: msgId=${messageId}")
        let client = getMTProtoClient()

        let req = MessagesEditMessage()
        req.peer = buildInputPeer(peerType, peerId)
        req.id = messageId
        req.message = newText

        let responseData = client.sendRequest(req.toBytes())
        return checkSendResponse(responseData, "editMessage")
    }

    // ==================== Phase Q10: 消息置顶 ====================

    /**
     * 置顶一条消息
     * 
     * @param peerType 对话类型
     * @param peerId 对话 ID
     * @param messageId 要置顶的消息 ID
     * @param silent 是否静默（不通知群成员），默认 true
     * @return 是否成功
     */
    public func pinMessage(
        peerType: String,
        peerId: Int64,
        messageId: Int32,
        silent!: Bool = true
    ): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] pinMessage: msgId=${messageId}")
        let client = getMTProtoClient()
        
        let req = MessagesUpdatePinnedMessage()
        req.peer = buildInputPeer(peerType, peerId)
        req.id = messageId
        req.unpin = false
        req.silent = silent
        
        let responseData = client.sendRequest(req.toBytes())
        return checkSendResponse(responseData, "pinMessage")
    }

    /**
     * 取消置顶一条消息
     */
    public func unpinMessage(
        peerType: String,
        peerId: Int64,
        messageId: Int32
    ): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] unpinMessage: msgId=${messageId}")
        let client = getMTProtoClient()
        
        let req = MessagesUpdatePinnedMessage()
        req.peer = buildInputPeer(peerType, peerId)
        req.id = messageId
        req.unpin = true
        
        let responseData = client.sendRequest(req.toBytes())
        return checkSendResponse(responseData, "unpinMessage")
    }

    // ==================== Phase A3: 转发消息 ====================

    public func forwardMessages(
        fromPeerType: String,
        fromPeerId: Int64,
        toPeerType: String,
        toPeerId: Int64,
        messageIds: ArrayList<Int32>
    ): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] forwardMessages: ${messageIds.size} msgs from ${fromPeerId} to ${toPeerId}")
        let client = getMTProtoClient()

        let req = MessagesForwardMessages()
        req.fromPeer = buildInputPeer(fromPeerType, fromPeerId)
        req.toPeer = buildInputPeer(toPeerType, toPeerId)
        req.idList = messageIds
        // 为每条转发消息生成随机 ID
        let rids = ArrayList<Int64>()
        for (_id in messageIds) {
            rids.add(generateRandomId())
        }
        req.randomIds = rids

        let responseData = client.sendRequest(req.toBytes())
        return checkSendResponse(responseData, "forwardMessages")
    }

    // ==================== Phase A3: 搜索消息 ====================

    public func searchMessages(
        peerType: String,
        peerId: Int64,
        query: String,
        limit!: Int32 = 20,
        offsetId!: Int32 = 0
    ): MessagesHistoryResponse {
        Hilog.info(0, "CjTelegram", "[RealMessageService] searchMessages: q='${query}', peerId=${peerId}")
        let client = getMTProtoClient()

        let req = MessagesSearch()
        req.peer = buildInputPeer(peerType, peerId)
        req.q = query
        req.limit = limit
        req.offsetId = offsetId

        let responseData = client.sendRequest(req.toBytes())

        if (responseData.size == 0) {
            return MessagesHistoryResponse()
        }

        // 检查 RPC 错误
        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                let errorCode = checkD.readInt32()
                let errorMessage = checkD.readString()
                Hilog.info(0, "CjTelegram", "[RealMessageService] searchMessages RPC Error: ${errorCode} - ${errorMessage}")
                return MessagesHistoryResponse()
            }
        }

        // 搜索结果格式与 getHistory 相同
        let response = MessagesHistoryResponse.deserialize(responseData)
        cacheFromResponse(response.users, response.chats)
        return response
    }

    /**
     * Phase S9: 搜索消息（带媒体类型过滤器）
     */
    public func searchMessages(
        peerType: String,
        peerId: Int64,
        query: String,
        filterObject: TLObject,
        limit: Int32
    ): MessagesHistoryResponse {
        Hilog.info(0, "CjTelegram", "[RealMessageService] searchMessages(filtered): limit=${limit}")
        let client = getMTProtoClient()

        let req = MessagesSearch()
        req.peer = buildInputPeer(peerType, peerId)
        req.q = query
        req.filter = filterObject
        req.limit = limit

        let responseData = client.sendRequest(req.toBytes())

        if (responseData.size == 0) {
            return MessagesHistoryResponse()
        }

        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                let errorCode = checkD.readInt32()
                let errorMessage = checkD.readString()
                Hilog.info(0, "CjTelegram", "[RealMessageService] searchMessages(filtered) RPC Error: ${errorCode} - ${errorMessage}")
                return MessagesHistoryResponse()
            }
        }

        let response = MessagesHistoryResponse.deserialize(responseData)
        cacheFromResponse(response.users, response.chats)
        return response
    }

    // ==================== 标记已读 ====================

    public func markAsRead(peerType: String, peerId: Int64, maxId: Int32) {
        let client = getMTProtoClient()

        let readHistory = MessagesReadHistory()
        readHistory.peer = buildInputPeer(peerType, peerId)
        readHistory.maxId = maxId

        try {
            let _ = client.sendRequest(readHistory.toBytes())
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[RealMessageService] markAsRead failed: ${e}")
        }
    }

    // ==================== Phase H6: Reactions ====================

    /**
     * 发送消息反应（点赞/爱心等）
     * 
     * 使用 messages.sendReaction TL 方法，emoji 非空时添加反应，为空时移除。
     * 返回 Updates，不需要特殊解析。
     */
    public func sendReaction(peerType: String, peerId: Int64, msgId: Int32, emoji: String): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendReaction: peer=${peerType}/${peerId}, msgId=${msgId}, emoji=${emoji}")
        let client = getMTProtoClient()

        let req = MessagesSendReaction()
        req.peer = buildInputPeer(peerType, peerId)
        req.msgId = msgId
        req.emoji = emoji

        try {
            let responseData = client.sendRequest(req.toBytes())
            return checkSendResponse(responseData, "sendReaction")
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[RealMessageService] sendReaction exception: ${e}")
            return false
        }
    }

    /**
     * 移除消息反应
     * 
     * 发送空 emoji = 移除所有当前用户的反应
     */
    public func removeReaction(peerType: String, peerId: Int64, msgId: Int32): Bool {
        return sendReaction(peerType, peerId, msgId, "")
    }

    // ==================== Phase H1: 发送媒体消息 ====================

    /**
     * 发送照片消息
     * 
     * 流程：上传文件 → 构建 InputMediaUploadedPhoto → messages.sendMedia
     * 参照 TelegramHarmony RealMessageService.ets: sendMediaWithUpload()
     * 
     * @param peerType 对话类型 (user/chat/channel)
     * @param peerId 对话 ID
     * @param photoData 照片二进制数据
     * @param fileName 文件名
     * @param caption 照片说明文字（可选）
     * @param replyToMsgId 回复消息 ID（可选）
     * @return 是否发送成功
     */
    /**
     * Phase Q6: 发送照片消息，返回 SendMessageResult
     */
    public func sendPhoto(
        peerType: String,
        peerId: Int64,
        photoData: Array<Byte>,
        fileName: String,
        caption!: String = "",
        replyToMsgId!: Int32 = 0
    ): SendMessageResult {
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendPhoto: peer=${peerType}/${peerId}, file=${fileName}, size=${photoData.size}")
        
        // Step 1: 上传文件
        let uploadService = getFileUploadService()
        let inputFileOpt = uploadService.uploadFile(photoData, fileName)
        
        let inputFile = match (inputFileOpt) {
            case Some(f) => f
            case None =>
                Hilog.info(0, "CjTelegram", "[RealMessageService] sendPhoto: upload failed")
                let failResult = SendMessageResult()
                failResult.errorMessage = "Upload failed"
                return failResult
        }
        
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendPhoto: upload complete, sending media...")
        
        // Step 2: 构建 InputMediaUploadedPhoto
        let media = InputMediaUploadedPhoto()
        media.file = inputFile
        
        // Step 3: 发送 messages.sendMedia
        let client = getMTProtoClient()
        let req = MessagesSendMedia()
        req.peer = buildInputPeer(peerType, peerId)
        req.media = media
        req.message = caption
        req.randomId = generateRandomId()
        req.replyToMsgId = replyToMsgId
        
        let responseData = client.sendRequest(req.toBytes())
        return parseSendMediaResponse(responseData, "sendPhoto")
    }

    /**
     * 发送文档/文件消息
     * 
     * @param peerType 对话类型
     * @param peerId 对话 ID
     * @param fileData 文件二进制数据
     * @param fileName 文件名
     * @param mimeType MIME 类型
     * @param caption 说明文字（可选）
     * @param replyToMsgId 回复消息 ID（可选）
     */
    /**
     * Phase Q6: 发送文档/文件消息，返回 SendMessageResult
     */
    public func sendDocument(
        peerType: String,
        peerId: Int64,
        fileData: Array<Byte>,
        fileName: String,
        mimeType!: String = "application/octet-stream",
        caption!: String = "",
        replyToMsgId!: Int32 = 0
    ): SendMessageResult {
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendDocument: peer=${peerType}/${peerId}, file=${fileName}, mime=${mimeType}")
        
        // Step 1: 上传文件
        let uploadService = getFileUploadService()
        let inputFileOpt = uploadService.uploadFile(fileData, fileName)
        
        let inputFile = match (inputFileOpt) {
            case Some(f) => f
            case None =>
                Hilog.info(0, "CjTelegram", "[RealMessageService] sendDocument: upload failed")
                let failResult = SendMessageResult()
                failResult.errorMessage = "Upload failed"
                return failResult
        }
        
        // Step 2: 构建 InputMediaUploadedDocument
        let media = InputMediaUploadedDocument()
        media.file = inputFile
        media.mimeType = mimeType
        // 添加文件名属性
        let fileNameAttr = DocumentAttributeFilenameTL()
        fileNameAttr.fileName = fileName
        media.attributes.add(fileNameAttr)
        
        // Step 3: 发送
        let client = getMTProtoClient()
        let req = MessagesSendMedia()
        req.peer = buildInputPeer(peerType, peerId)
        req.media = media
        req.message = caption
        req.randomId = generateRandomId()
        req.replyToMsgId = replyToMsgId
        
        let responseData = client.sendRequest(req.toBytes())
        return parseSendMediaResponse(responseData, "sendDocument")
    }

    /**
     * 发送语音消息
     * 
     * 流程: 上传文件 → InputMediaUploadedDocument (audio/ogg)
     *       + DocumentAttributeAudioTL(voice=true, duration) + DocumentAttributeFilename
     *       → messages.sendMedia
     * 
     * 与 sendDocument 的区别: 带 documentAttributeAudio 且 voice=true，
     * 服务器会将其标记为语音消息，所有客户端都能正确识别和播放。
     */
    public func sendVoice(
        peerType: String,
        peerId: Int64,
        fileData: Array<Byte>,
        fileName: String,
        mimeType!: String = "audio/wav",
        duration!: Int32 = 0,
        waveform!: Array<Byte> = Array<Byte>(0, repeat: 0),
        replyToMsgId!: Int32 = 0
    ): SendMessageResult {
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendVoice: peer=${peerType}/${peerId}, file=${fileName}, duration=${duration}s")
        
        let uploadService = getFileUploadService()
        let inputFileOpt = uploadService.uploadFile(fileData, fileName)
        
        let inputFile = match (inputFileOpt) {
            case Some(f) => f
            case None =>
                Hilog.info(0, "CjTelegram", "[RealMessageService] sendVoice: upload failed")
                let failResult = SendMessageResult()
                failResult.errorMessage = "Upload failed"
                return failResult
        }
        
        let media = InputMediaUploadedDocument()
        media.file = inputFile
        media.mimeType = mimeType
        
        let audioAttr = DocumentAttributeAudioTL()
        audioAttr.voice = true
        audioAttr.duration = duration
        audioAttr.waveform = waveform
        media.attributes.add(audioAttr)
        
        let fileNameAttr = DocumentAttributeFilenameTL()
        fileNameAttr.fileName = fileName
        media.attributes.add(fileNameAttr)
        
        let client = getMTProtoClient()
        let req = MessagesSendMedia()
        req.peer = buildInputPeer(peerType, peerId)
        req.media = media
        req.message = ""
        req.randomId = generateRandomId()
        req.replyToMsgId = replyToMsgId
        
        let responseData = client.sendRequest(req.toBytes())
        return parseSendMediaResponse(responseData, "sendVoice")
    }

    /**
     * Phase P6-1: 发送视频消息，返回 SendMessageResult
     * 
     * 流程: 上传文件 → InputMediaUploadedDocument (video/mp4) 
     *       + DocumentAttributeVideo + DocumentAttributeFilename
     *       → messages.sendMedia
     */
    public func sendVideo(
        peerType: String,
        peerId: Int64,
        videoData: Array<Byte>,
        fileName: String,
        mimeType!: String = "video/mp4",
        duration!: Float64 = 0.0,
        width!: Int32 = 0,
        height!: Int32 = 0,
        caption!: String = "",
        replyToMsgId!: Int32 = 0
    ): SendMessageResult {
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendVideo: peer=${peerType}/${peerId}, file=${fileName}, ${duration}s ${width}x${height}")
        
        // Step 1: 上传文件
        let uploadService = getFileUploadService()
        let inputFileOpt = uploadService.uploadFile(videoData, fileName)
        
        let inputFile = match (inputFileOpt) {
            case Some(f) => f
            case None =>
                Hilog.info(0, "CjTelegram", "[RealMessageService] sendVideo: upload failed")
                let failResult = SendMessageResult()
                failResult.errorMessage = "Upload failed"
                return failResult
        }
        
        // Step 2: 构建 InputMediaUploadedDocument with video attributes
        let media = InputMediaUploadedDocument()
        media.file = inputFile
        media.mimeType = mimeType
        
        // DocumentAttributeVideo
        let videoAttr = DocumentAttributeVideo()
        videoAttr.duration = duration
        videoAttr.w = width
        videoAttr.h = height
        videoAttr.supportsStreaming = true
        media.attributes.add(videoAttr)
        
        // DocumentAttributeFilename
        let fileNameAttr = DocumentAttributeFilenameTL()
        fileNameAttr.fileName = fileName
        media.attributes.add(fileNameAttr)
        
        // Step 3: 发送
        let client = getMTProtoClient()
        let req = MessagesSendMedia()
        req.peer = buildInputPeer(peerType, peerId)
        req.media = media
        req.message = caption
        req.randomId = generateRandomId()
        req.replyToMsgId = replyToMsgId
        
        let responseData = client.sendRequest(req.toBytes())
        return parseSendMediaResponse(responseData, "sendVideo")
    }

    /**
     * Phase P6-11: 发送视频消息（圆形 Video Note）
     * 
     * 与 sendVideo 类似，但设置 roundMessage=true
     * 视频消息在 Telegram 中显示为圆形
     */
    public func sendVideoNote(
        peerType: String,
        peerId: Int64,
        videoData: Array<Byte>,
        fileName: String,
        duration!: Float64 = 0.0,
        width!: Int32 = 240,
        height!: Int32 = 240,
        caption!: String = "",
        replyToMsgId!: Int32 = 0
    ): SendMessageResult {
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendVideoNote: peer=${peerType}/${peerId}, file=${fileName}, ${duration}s")
        
        let uploadService = getFileUploadService()
        let inputFileOpt = uploadService.uploadFile(videoData, fileName)
        
        let inputFile = match (inputFileOpt) {
            case Some(f) => f
            case None =>
                Hilog.info(0, "CjTelegram", "[RealMessageService] sendVideoNote: upload failed")
                let failResult = SendMessageResult()
                failResult.errorMessage = "Upload failed"
                return failResult
        }
        
        let media = InputMediaUploadedDocument()
        media.file = inputFile
        media.mimeType = "video/mp4"
        
        // DocumentAttributeVideo with roundMessage=true
        let videoAttr = DocumentAttributeVideo()
        videoAttr.roundMessage = true
        videoAttr.duration = duration
        videoAttr.w = width
        videoAttr.h = height
        videoAttr.supportsStreaming = true
        media.attributes.add(videoAttr)
        
        let fileNameAttr = DocumentAttributeFilenameTL()
        fileNameAttr.fileName = fileName
        media.attributes.add(fileNameAttr)
        
        let client = getMTProtoClient()
        let req = MessagesSendMedia()
        req.peer = buildInputPeer(peerType, peerId)
        req.media = media
        req.message = caption
        req.randomId = generateRandomId()
        req.replyToMsgId = replyToMsgId
        
        let responseData = client.sendRequest(req.toBytes())
        return parseSendMediaResponse(responseData, "sendVideoNote")
    }

    // ==================== Phase P7A-3: 发送投票消息 ====================

    /**
     * 发送投票消息
     * 
     * 流程: 构建 InputMediaPoll(question, answers) → messages.sendMedia
     * 
     * @param peerType 对话类型 (user/chat/channel)
     * @param peerId 对话 ID
     * @param question 投票问题
     * @param options 投票选项列表
     * @param multipleChoice 是否允许多选
     * @return SendMessageResult
     */
    public func sendPoll(
        peerType: String,
        peerId: Int64,
        question: String,
        options: ArrayList<String>,
        multipleChoice!: Bool = false,
        replyToMsgId!: Int32 = 0
    ): SendMessageResult {
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendPoll: peer=${peerType}/${peerId}, question=${question}, options=${options.size}")
        let client = getMTProtoClient()

        // 构建 InputMediaPoll
        let media = InputMediaPoll()
        media.question = question
        media.answers = options
        media.multipleChoice = multipleChoice

        // messages.sendMedia
        let req = MessagesSendMedia()
        req.peer = buildInputPeer(peerType, peerId)
        req.media = media
        req.message = ""
        req.randomId = generateRandomId()
        req.replyToMsgId = replyToMsgId

        let responseData = client.sendRequest(req.toBytes())
        return parseSendMediaResponse(responseData, "sendPoll")
    }

    // ==================== Phase P7A-2: 发送联系人卡片 ====================

    /**
     * 发送联系人卡片消息
     * 
     * 流程: 构建 InputMediaContact(phone, firstName, lastName, vcard) → messages.sendMedia
     * 
     * @param peerType 对话类型 (user/chat/channel)
     * @param peerId 对话 ID
     * @param phoneNumber 电话号码
     * @param firstName 名
     * @param lastName 姓
     * @param vcard vCard 字符串（可为空）
     * @return SendMessageResult
     */
    public func sendContact(
        peerType: String,
        peerId: Int64,
        phoneNumber: String,
        firstName: String,
        lastName: String,
        vcard!: String = "",
        replyToMsgId!: Int32 = 0
    ): SendMessageResult {
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendContact: peer=${peerType}/${peerId}, phone=${phoneNumber}, name=${firstName} ${lastName}")
        let client = getMTProtoClient()

        // 构建 InputMediaContact
        let media = InputMediaContact()
        media.phoneNumber = phoneNumber
        media.firstName = firstName
        media.lastName = lastName
        media.vcard = vcard

        // messages.sendMedia
        let req = MessagesSendMedia()
        req.peer = buildInputPeer(peerType, peerId)
        req.media = media
        req.message = ""
        req.randomId = generateRandomId()
        req.replyToMsgId = replyToMsgId

        let responseData = client.sendRequest(req.toBytes())
        return parseSendMediaResponse(responseData, "sendContact")
    }

    // ==================== Phase P7A-1: 发送位置消息 ====================

    /**
     * 发送地理位置消息
     * 
     * 流程: 构建 InputMediaGeoPoint(InputGeoPoint(lat, lng)) → messages.sendMedia
     * 
     * @param peerType 对话类型 (user/chat/channel)
     * @param peerId 对话 ID
     * @param lat 纬度
     * @param lng 经度
     * @return SendMessageResult
     */
    public func sendLocation(
        peerType: String,
        peerId: Int64,
        lat: Float64,
        lng: Float64,
        replyToMsgId!: Int32 = 0
    ): SendMessageResult {
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendLocation: peer=${peerType}/${peerId}, lat=${lat}, lng=${lng}")
        let client = getMTProtoClient()

        // 构建 InputMediaGeoPoint
        let geoPoint = InputGeoPoint()
        geoPoint.lat = lat
        geoPoint.long = lng

        let media = InputMediaGeoPoint()
        media.geoPoint = geoPoint

        // messages.sendMedia
        let req = MessagesSendMedia()
        req.peer = buildInputPeer(peerType, peerId)
        req.media = media
        req.message = ""
        req.randomId = generateRandomId()
        req.replyToMsgId = replyToMsgId

        let responseData = client.sendRequest(req.toBytes())
        return parseSendMediaResponse(responseData, "sendLocation")
    }

    /**
     * 发送实时位置消息
     * 
     * 流程: 构建 InputMediaGeoLive(InputGeoPoint(lat, lng), period) → messages.sendMedia
     * 
     * @param peerType 对话类型
     * @param peerId 对话 ID
     * @param lat 纬度
     * @param lng 经度
     * @param period 分享持续时间（秒），默认 900 (15 分钟)
     * @return SendMessageResult
     */
    public func sendLiveLocation(
        peerType: String,
        peerId: Int64,
        lat: Float64,
        lng: Float64,
        period!: Int32 = 900,
        replyToMsgId!: Int32 = 0
    ): SendMessageResult {
        Hilog.info(0, "CjTelegram", "[RealMessageService] sendLiveLocation: peer=${peerType}/${peerId}, lat=${lat}, lng=${lng}, period=${period}s")
        let client = getMTProtoClient()

        // 构建 InputMediaGeoLive
        let geoPoint = InputGeoPoint()
        geoPoint.lat = lat
        geoPoint.long = lng

        let media = InputMediaGeoLive()
        media.geoPoint = geoPoint
        media.period = period

        // messages.sendMedia
        let req = MessagesSendMedia()
        req.peer = buildInputPeer(peerType, peerId)
        req.media = media
        req.message = ""
        req.randomId = generateRandomId()
        req.replyToMsgId = replyToMsgId

        let responseData = client.sendRequest(req.toBytes())
        return parseSendMediaResponse(responseData, "sendLiveLocation")
    }

    // ==================== 辅助方法 ====================

    /**
     * 构建 InputPeer（公开方法，供 ViewModel 复用）
     */
    public func buildInputPeer(peerType: String, peerId: Int64): TLObject {
        if (peerType == "user") {
            let peer = InputPeerUser()
            peer.userId = peerId
            if (this.userAccessHashes.contains(peerId)) {
                peer.accessHash = this.userAccessHashes[peerId]
            }
            return peer
        } else if (peerType == "chat") {
            let peer = InputPeerChat()
            peer.chatId = peerId
            return peer
        } else if (peerType == "channel") {
            let peer = InputPeerChannel()
            peer.channelId = peerId
            if (this.channelAccessHashes.contains(peerId)) {
                peer.accessHash = this.channelAccessHashes[peerId]
            }
            return peer
        }
        return InputPeerEmpty()
    }

    /**
     * 生成安全的 randomId（避免 UInt64 > Int64.Max 的 OverflowException）
     */
    private func generateRandomId(): Int64 {
        let high = Int64(_rand.nextUInt32() & 0x7FFFFFFF)
        let low = Int64(_rand.nextUInt32())
        return (high << 32) | (low & 0xFFFFFFFF)
    }

    /**
     * 从响应中缓存 accessHash
     */
    private func cacheFromResponse(users: ArrayList<UserResponse>, chats: ArrayList<ChatResponse>) {
        for (user in users) {
            if (user.accessHash != 0) {
                cacheUserAccessHash(user.id, user.accessHash)
            }
        }
        for (chat in chats) {
            if (chat.isChannel && chat.accessHash != 0) {
                cacheChannelAccessHash(chat.id, chat.accessHash)
            }
        }
    }

    /**
     * Phase Q6: 解析发送消息的响应
     * 
     * 支持的构造器:
     * - updateShortSentMessage (0x9db9e03c): 最常见，包含 id/pts/date
     * - updates (0x74ae4240) / updatesCombined (0x725b04c3) / updateShort (0x78d4dec1): 
     *   复杂 Updates 容器，返回 success=true 但无具体 messageId
     * - rpc_error (0x2144ca19): 返回错误信息
     */
    private func parseSendMessageResponse(responseData: Array<Byte>, methodName: String): SendMessageResult {
        let result = SendMessageResult()

        if (responseData.size == 0) {
            Hilog.info(0, "CjTelegram", "[RealMessageService] ${methodName}: empty response")
            return result
        }

        if (responseData.size < 4) {
            Hilog.info(0, "CjTelegram", "[RealMessageService] ${methodName}: response too short (${responseData.size} bytes)")
            return result
        }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()
        Hilog.info(0, "CjTelegram", "[RealMessageService] ${methodName} response constructor: 0x${constructor}")

        // updateShortSentMessage (0x9db9e03c) - 最常见的发送成功响应
        if (constructor == 0x9db9e03c) {
            let flags = d.readInt32()
            let msgId = d.readInt32()
            let pts = d.readInt32()
            let ptsCount = d.readInt32()
            let date = d.readInt32()
            
            result.success = true
            result.messageId = msgId
            result.pts = pts
            result.ptsCount = ptsCount
            result.date = date
            
            Hilog.info(0, "CjTelegram", "[RealMessageService] ${methodName}: updateShortSentMessage - id=${msgId}, pts=${pts}, date=${date}")
            return result
        }

        // updates (0x74ae4240) / updatesCombined (0x725b04c3) / updateShort (0x78d4dec1)
        if (constructor == 0x74ae4240 || constructor == 0x725b04c3 || constructor == 0x78d4dec1) {
            result.success = true
            Hilog.info(0, "CjTelegram", "[RealMessageService] ${methodName}: Updates response (constructor=0x${constructor}), success without message ID")
            return result
        }

        // RPC error (0x2144ca19)
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            result.errorCode = errorCode
            result.errorMessage = errorMessage
            Hilog.info(0, "CjTelegram", "[RealMessageService] ${methodName} RPC Error: ${errorCode} - ${errorMessage}")
            return result
        }

        // 未知构造器 - 假定成功（可能是新版本的响应格式）
        result.success = true
        Hilog.info(0, "CjTelegram", "[RealMessageService] ${methodName}: unknown constructor 0x${constructor}, assuming success")
        return result
    }

    /**
     * Phase Q6: 解析发送媒体的响应
     * 
     * 媒体响应与消息响应格式相同（都可能返回 updateShortSentMessage 或 Updates）
     */
    private func parseSendMediaResponse(responseData: Array<Byte>, methodName: String): SendMessageResult {
        return parseSendMessageResponse(responseData, methodName)
    }

    /**
     * Phase Q6: 向后兼容 - 简单布尔检查（用于 delete/edit/forward/reaction 等不需要消息 ID 的操作）
     */
    private func checkSendResponse(responseData: Array<Byte>, methodName: String): Bool {
        let result = parseSendMessageResponse(responseData, methodName)
        return result.success
    }

    // ==================== Phase S1: 邀请链接管理 ====================

    // ==================== Phase S2: 群组/频道完整信息 ====================

    /**
     * 获取群组/频道的完整信息（描述、成员数、在线数等）
     */
    public func getFullChatInfo(peerType: String, peerId: Int64): ChatFullResponse {
        Hilog.info(0, "CjTelegram", "[RealMessageService] getFullChatInfo: peerType=${peerType}, peerId=${peerId}")
        let client = getMTProtoClient()

        var responseData: Array<Byte> = Array<Byte>()
        if (peerType == "channel") {
            let req = ChannelsGetFullChannel()
            let ch = InputPeerChannel()
            ch.channelId = peerId
            if (this.channelAccessHashes.contains(peerId)) {
                ch.accessHash = this.channelAccessHashes[peerId]
            }
            req.channel = ch
            responseData = client.sendRequest(req.toBytes())
        } else {
            // chat (basic group)
            let req = MessagesGetFullChat()
            req.chatId = peerId
            responseData = client.sendRequest(req.toBytes())
        }

        if (responseData.size < 8) {
            Hilog.info(0, "CjTelegram", "[RealMessageService] getFullChatInfo: empty response")
            return ChatFullResponse()
        }

        let result = ChatFullResponse.deserialize(responseData)
        Hilog.info(0, "CjTelegram", "[RealMessageService] getFullChatInfo: about=${result.about.size} chars, members=${result.membersCount}, online=${result.onlineCount}")
        return result
    }

    // ==================== Phase S8: 频道管理增强 ====================

    /**
     * 删除频道/超级群
     */
    public func deleteChannel(peerId: Int64): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] deleteChannel: peerId=${peerId}")
        let client = getMTProtoClient()

        let req = ChannelsDeleteChannel()
        let ch = InputPeerChannel()
        ch.channelId = peerId
        if (this.channelAccessHashes.contains(peerId)) {
            ch.accessHash = this.channelAccessHashes[peerId]
        }
        req.channel = ch

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) { return false }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[RealMessageService] deleteChannel error: ${errorCode} - ${errorMessage}")
            return false
        }
        return true
    }

    /**
     * 离开频道/超级群
     */
    public func leaveChannel(peerId: Int64): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] leaveChannel: peerId=${peerId}")
        let client = getMTProtoClient()

        let req = ChannelsLeaveChannel()
        let ch = InputPeerChannel()
        ch.channelId = peerId
        if (this.channelAccessHashes.contains(peerId)) {
            ch.accessHash = this.channelAccessHashes[peerId]
        }
        req.channel = ch

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) { return false }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[RealMessageService] leaveChannel error: ${errorCode} - ${errorMessage}")
            return false
        }
        return true
    }

    // ==================== Phase S6: 编辑群组信息 ====================

    // ==================== Phase P6-6: 群组头像上传 ====================

    /**
     * 上传并设置群组/频道头像
     * 
     * 流程：upload.saveFilePart → channels.editPhoto (InputChatUploadedPhoto)
     */
    public func editChannelPhoto(peerId: Int64, photoData: Array<Byte>): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] P6-6: editChannelPhoto: peerId=${peerId}, dataSize=${photoData.size}")
        
        // Step 1: 上传文件
        let uploadService = getFileUploadService()
        let inputFileOpt = uploadService.uploadFile(photoData, "group_photo.jpg")
        match (inputFileOpt) {
            case None =>
                Hilog.info(0, "CjTelegram", "[RealMessageService] P6-6: Upload failed")
                return false
            case Some(inputFile) =>
                // Step 2: 构造 InputChatUploadedPhoto
                let chatPhoto = InputChatUploadedPhoto()
                chatPhoto.file = inputFile
                
                // Step 3: 调用 channels.editPhoto
                let client = getMTProtoClient()
                let req = ChannelsEditPhoto()
                let ch = InputPeerChannel()
                ch.channelId = peerId
                if (this.channelAccessHashes.contains(peerId)) {
                    ch.accessHash = this.channelAccessHashes[peerId]
                }
                req.channel = ch
                req.photo = chatPhoto
                
                let responseData = client.sendRequest(req.toBytes())
                if (responseData.size < 4) { return false }
                
                let d = TLDeserializer(responseData)
                let constructor = d.readUInt32()
                if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
                    let errorCode = d.readInt32()
                    let errorMessage = d.readString()
                    Hilog.info(0, "CjTelegram", "[RealMessageService] P6-6: editPhoto error: ${errorCode} - ${errorMessage}")
                    return false
                }
                
                Hilog.info(0, "CjTelegram", "[RealMessageService] P6-6: editChannelPhoto success")
                return true
        }
    }

    /**
     * 修改群组/频道标题
     */
    public func editGroupTitle(peerType: String, peerId: Int64, newTitle: String): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] editGroupTitle: newTitle=${newTitle}")
        let client = getMTProtoClient()

        let req = ChannelsEditTitle()
        let ch = InputPeerChannel()
        ch.channelId = peerId
        if (this.channelAccessHashes.contains(peerId)) {
            ch.accessHash = this.channelAccessHashes[peerId]
        }
        req.channel = ch
        req.title = newTitle

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) { return false }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[RealMessageService] editGroupTitle error: ${errorCode} - ${errorMessage}")
            return false
        }
        return true
    }

    /**
     * 修改群组/频道描述
     */
    public func editGroupAbout(peerType: String, peerId: Int64, newAbout: String): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] editGroupAbout")
        let client = getMTProtoClient()

        let req = MessagesEditChatAbout()
        req.peer = buildInputPeer(peerType, peerId)
        req.about = newAbout

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) { return false }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[RealMessageService] editGroupAbout error: ${errorCode} - ${errorMessage}")
            return false
        }
        return true
    }

    /**
     * P7B-3: 更新频道用户名（公开/私有切换）
     * username 为空字符串时变为私有频道
     */
    public func updateChannelUsername(peerId: Int64, username: String): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] updateChannelUsername: username=${username}")
        let client = getMTProtoClient()

        let req = ChannelsUpdateUsername()
        let ch = InputPeerChannel()
        ch.channelId = peerId
        if (this.channelAccessHashes.contains(peerId)) {
            ch.accessHash = this.channelAccessHashes[peerId]
        }
        req.channel = ch
        req.username = username

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) { return false }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[RealMessageService] updateChannelUsername error: ${errorCode} - ${errorMessage}")
            return false
        }
        return true
    }

    // ==================== Phase S3: 管理员管理 ====================

    /**
     * 设置/更新管理员权限
     * @param adminFlags ChatAdminRights 的 flags 位图
     * @param rank 管理员头衔（可为空）
     */
    public func editAdmin(peerId: Int64, userId: Int64, userAccessHash: Int64, adminFlags: Int32, rank: String): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] editAdmin: userId=${userId}, flags=${adminFlags}")
        let client = getMTProtoClient()

        let req = ChannelsEditAdmin()
        let ch = InputPeerChannel()
        ch.channelId = peerId
        if (this.channelAccessHashes.contains(peerId)) {
            ch.accessHash = this.channelAccessHashes[peerId]
        }
        req.channel = ch

        let user = InputUser()
        user.userId = userId
        user.accessHash = userAccessHash
        req.userId = user

        let rights = ChatAdminRights()
        rights.flags = adminFlags
        req.adminRights = rights
        req.rank = rank

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) { return false }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[RealMessageService] editAdmin error: ${errorCode} - ${errorMessage}")
            return false
        }

        Hilog.info(0, "CjTelegram", "[RealMessageService] editAdmin success")
        return true
    }

    /**
     * 获取频道管理员列表
     * 使用 channelParticipantsAdmins#b4608969 过滤器
     */
    public func getChannelAdmins(peerId: Int64): ArrayList<AdminMemberData> {
        Hilog.info(0, "CjTelegram", "[RealMessageService] getChannelAdmins: peerId=${peerId}")
        let client = getMTProtoClient()

        let req = ChannelsGetParticipants()
        let ch = InputPeerChannel()
        ch.channelId = peerId
        if (this.channelAccessHashes.contains(peerId)) {
            ch.accessHash = this.channelAccessHashes[peerId]
        }
        req.channel = ch
        req.filter = 0xb4608969  // channelParticipantsAdmins
        req.limit = 200

        let responseData = client.sendRequest(req.toBytes())
        let result = ArrayList<AdminMemberData>()
        if (responseData.size < 8) { return result }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[RealMessageService] getChannelAdmins error: ${errorCode} - ${errorMessage}")
            return result
        }

        // channels.channelParticipants#9ab0feaf count:int participants:Vector<ChannelParticipant> chats:Vector<Chat> users:Vector<User>
        if (constructor == 0x9ab0feaf) {
            let count = d.readInt32()
            // participants vector
            let vecCtor = d.readUInt32()
            let partCount = d.readInt32()
            var i: Int32 = 0
            while (i < partCount) {
                let admin = parseChannelParticipantAdmin(d)
                if (admin.userId > 0) {
                    result.add(admin)
                }
                i += 1
            }
            // 尝试解析 users 以获取用户名 (best-effort)
            try {
                // skip chats vector
                let chatsVecCtor = d.readUInt32()
                let chatsCount = d.readInt32()
                // skip all chats (complex — just skip)
                // users vector
                let usersVecCtor = d.readUInt32()
                let usersCount = d.readInt32()
                var ui: Int32 = 0
                while (ui < usersCount) {
                    let userResp = UserResponse.deserializeBoxed(d)
                    for (admin in result) {
                        if (admin.userId == userResp.id) {
                            admin.firstName = userResp.firstName
                            admin.lastName = userResp.lastName
                            admin.userAccessHash = userResp.accessHash
                        }
                    }
                    ui += 1
                }
            } catch (_: Exception) {
                // user name resolution is best-effort
            }
            Hilog.info(0, "CjTelegram", "[RealMessageService] getChannelAdmins: got ${result.size} admins")
        }

        return result
    }

    /**
     * Phase P5-6: 获取频道/超级群真实成员列表
     * 根据 filterType 调用不同过滤器:
     *   "recent" → channelParticipantsRecent#de3f3c79
     *   "admins" → channelParticipantsAdmins#b4608969
     *   "bots"   → channelParticipantsBots#b0d1865b
     *   "kicked" → channelParticipantsKicked#a3b54985
     */
    public func getChannelMembers(peerId: Int64, filterType: String): ArrayList<ContactDisplayData> {
        Hilog.info(0, "CjTelegram", "[RealMessageService] getChannelMembers: peerId=${peerId}, filter=${filterType}")
        let client = getMTProtoClient()
        let req = ChannelsGetParticipants()
        let ch = InputPeerChannel()
        ch.channelId = peerId
        if (this.channelAccessHashes.contains(peerId)) {
            ch.accessHash = this.channelAccessHashes[peerId]
        }
        req.channel = ch
        req.limit = 200
        req.offset = 0

        if (filterType == "admins") {
            req.filter = 0xb4608969
        } else if (filterType == "bots") {
            req.filter = 0xb0d1865b
        } else if (filterType == "kicked") {
            req.filter = 0xa3b54985
        } else {
            req.filter = 0xde3f3c79
        }

        let result = ArrayList<ContactDisplayData>()
        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 8) { return result }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[RealMessageService] getChannelMembers error: ${errorCode} - ${errorMessage}")
            return result
        }

        // channels.channelParticipants#9ab0feaf count:int participants:Vector<ChannelParticipant> chats:Vector<Chat> users:Vector<User>
        if (constructor != 0x9ab0feaf) {
            Hilog.info(0, "CjTelegram", "[RealMessageService] getChannelMembers unexpected ctor: 0x${UInt32ToHex(constructor)}")
            return result
        }

        let count = d.readInt32()
        Hilog.info(0, "CjTelegram", "[RealMessageService] getChannelMembers: count=${count}")

        // Parse participants → build userId → role map
        let roleMap = HashMap<Int64, String>()
        try {
            let vecCtor = d.readUInt32()
            let partCount = d.readInt32()
            var pi: Int32 = 0
            while (pi < partCount) {
                let partCtor = d.readUInt32()
                if (partCtor == 0xc00c07c0) {
                    // channelParticipant#c00c07c0 user_id:long date:int
                    let uid = d.readInt64()
                    let _ = d.readInt32()
                    roleMap[uid] = ""
                } else if (partCtor == 0x34c3bb53) {
                    // channelParticipantAdmin#34c3bb53
                    let flags = d.readInt32()
                    let uid = d.readInt64()
                    if ((flags & 2) != 0) { let _ = d.readInt64() }
                    let _ = d.readInt64()
                    let _ = d.readInt32()
                    let _ = d.readUInt32()
                    let _ = d.readInt32()
                    if ((flags & 4) != 0) { let _ = d.readString() }
                    roleMap[uid] = "admin"
                } else if (partCtor == 0x2fe601d3) {
                    // channelParticipantCreator#2fe601d3
                    let flags = d.readInt32()
                    let uid = d.readInt64()
                    let _ = d.readUInt32()
                    let _ = d.readInt32()
                    if ((flags & 1) != 0) { let _ = d.readString() }
                    roleMap[uid] = "creator"
                } else if (partCtor == 0x6df8014e) {
                    // channelParticipantBanned#6df8014e
                    let flags = d.readInt32()
                    let uid = d.readInt64()
                    let _ = d.readInt64()
                    let _ = d.readInt32()
                    let _ = d.readUInt32()
                    let _ = d.readInt32()
                    roleMap[uid] = "kicked"
                } else if (partCtor == 0x1b03f006) {
                    // channelParticipantSelf#1b03f006 flags:# via_request:flags.0?true user_id:long inviter_id:long date:int
                    let flags = d.readInt32()
                    let uid = d.readInt64()
                    let _ = d.readInt64()
                    let _ = d.readInt32()
                    roleMap[uid] = ""
                } else {
                    Hilog.info(0, "CjTelegram", "[RealMessageService] Unknown participant ctor: 0x${UInt32ToHex(partCtor)}, stopping parse")
                    break
                }
                pi += 1
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[RealMessageService] Error parsing participants: ${e}")
        }

        // Skip chats vector, then parse users vector
        try {
            let chatsVecCtor = d.readUInt32()
            let chatsCount = d.readInt32()
            // chats are complex, skip by reading all Chat objects
            // We'll use a try-catch to gracefully handle skipping
            var ci: Int32 = 0
            while (ci < chatsCount) {
                let _ = ChatResponse.deserializeWithConstructor(d.readUInt32(), d)
                ci += 1
            }

            // Parse users vector
            let usersVecCtor = d.readUInt32()
            let usersCount = d.readInt32()
            var ui: Int32 = 0
            while (ui < usersCount) {
                try {
                    let user = UserResponse.deserializeBoxed(d)
                    let member = ContactDisplayData()
                    member.userId = user.id
                    member.accessHash = user.accessHash
                    member.firstName = user.firstName
                    member.lastName = user.lastName
                    member.username = user.username
                    member.phone = user.phone
                    member.isBot = user.isBot
                    member.isSelf = user.isSelf
                    member.isOnline = user.isOnline
                    member.statusType = user.statusType
                    if (roleMap.contains(user.id)) {
                        member.role = roleMap[user.id]
                    }
                    if (user.isBot) { member.role = "bot" }
                    result.add(member)
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[RealMessageService] Error parsing member user: ${e}")
                    break
                }
                ui += 1
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[RealMessageService] Error parsing chats/users: ${e}")
        }

        Hilog.info(0, "CjTelegram", "[RealMessageService] getChannelMembers: got ${result.size} members")
        return result
    }

    /**
     * 解析 channelParticipantAdmin / channelParticipantCreator
     */
    private func parseChannelParticipantAdmin(d: TLDeserializer): AdminMemberData {
        let admin = AdminMemberData()
        let ctor = d.readUInt32()
        
        // channelParticipantAdmin#34c3bb53
        if (ctor == 0x34c3bb53) {
            let flags = d.readInt32()
            admin.canEdit = (flags & 1) != 0
            admin.userId = d.readInt64()
            if ((flags & 2) != 0) { let _ = d.readInt64() } // inviter_id
            admin.promotedBy = d.readInt64()
            admin.date = d.readInt32()
            let rightsCtor = d.readUInt32() // ChatAdminRights boxed
            admin.adminFlags = d.readInt32()
            if ((flags & 4) != 0) { admin.rank = d.readString() }
            return admin
        }
        
        // channelParticipantCreator#2fe601d3
        if (ctor == 0x2fe601d3) {
            let flags = d.readInt32()
            admin.userId = d.readInt64()
            let rightsCtor = d.readUInt32() // ChatAdminRights boxed
            admin.adminFlags = d.readInt32()
            if ((flags & 1) != 0) { admin.rank = d.readString() }
            admin.isCreator = true
            admin.canEdit = false
            return admin
        }

        // Unknown participant type — skip is unsafe, return empty
        return admin
    }

    // ==================== Phase S4: 封禁管理 ====================

    /**
     * 封禁成员（设置 ChatBannedRights）
     * @param bannedFlags 禁止权限位图（设置为 true 表示禁止）
     * @param untilDate 封禁到期时间（0 = 永久）
     */
    public func banMember(peerId: Int64, targetUserId: Int64, targetAccessHash: Int64, bannedFlags: Int32, untilDate: Int32): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] banMember: target=${targetUserId}, flags=${bannedFlags}")
        let client = getMTProtoClient()

        let req = ChannelsEditBanned()
        let ch = InputPeerChannel()
        ch.channelId = peerId
        if (this.channelAccessHashes.contains(peerId)) {
            ch.accessHash = this.channelAccessHashes[peerId]
        }
        req.channel = ch

        let target = InputPeerUser()
        target.userId = targetUserId
        target.accessHash = targetAccessHash
        req.participant = target

        let rights = ChatBannedRights()
        rights.flags = bannedFlags
        rights.untilDate = untilDate
        req.bannedRights = rights

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) { return false }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[RealMessageService] banMember error: ${errorCode} - ${errorMessage}")
            return false
        }
        Hilog.info(0, "CjTelegram", "[RealMessageService] banMember success")
        return true
    }

    /**
     * 解封成员（设置空的 ChatBannedRights）
     */
    public func unbanMember(peerId: Int64, targetUserId: Int64, targetAccessHash: Int64): Bool {
        return banMember(peerId, targetUserId, targetAccessHash, 0, 0)
    }

    /**
     * 踢出成员（设置 view_messages 禁止）
     */
    public func kickMember(peerId: Int64, targetUserId: Int64, targetAccessHash: Int64): Bool {
        return banMember(peerId, targetUserId, targetAccessHash, 1, 0)  // bit 0 = view_messages
    }

    // ==================== Phase S1: 邀请链接管理 ====================

    /**
     * 创建新的邀请链接（messages.exportChatInvite）
     * 返回链接 URL，失败返回空字符串
     */
    public func exportChatInvite(peerType: String, peerId: Int64): String {
        Hilog.info(0, "CjTelegram", "[RealMessageService] exportChatInvite: peerType=${peerType}, peerId=${peerId}")
        let client = getMTProtoClient()

        let req = MessagesExportChatInvite()
        req.peer = buildInputPeer(peerType, peerId)

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) {
            Hilog.info(0, "CjTelegram", "[RealMessageService] exportChatInvite: empty/short response")
            return ""
        }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()

        // RPC error check
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[RealMessageService] exportChatInvite error: ${errorCode} - ${errorMessage}")
            return ""
        }

        // chatInviteExported#0ab4a819
        if (constructor == 0x0ab4a819) {
            return parseExportedChatInvite(d)
        }

        Hilog.info(0, "CjTelegram", "[RealMessageService] exportChatInvite: unknown constructor 0x${constructor}")
        return ""
    }

    /**
     * 获取邀请链接列表（messages.getExportedChatInvites）
     */
    public func getExportedChatInvites(peerType: String, peerId: Int64, revoked!: Bool = false): ArrayList<InviteLinkData> {
        Hilog.info(0, "CjTelegram", "[RealMessageService] getExportedChatInvites: peerType=${peerType}, peerId=${peerId}, revoked=${revoked}")
        let client = getMTProtoClient()

        let req = MessagesGetExportedChatInvites()
        req.peer = buildInputPeer(peerType, peerId)
        req.adminId = InputPeerSelf()
        req.revoked = revoked

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) {
            return ArrayList<InviteLinkData>()
        }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()

        // RPC error check
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[RealMessageService] getExportedChatInvites error: ${errorCode} - ${errorMessage}")
            return ArrayList<InviteLinkData>()
        }

        // messages.exportedChatInvites#bdc62dcc
        if (constructor == 0xbdc62dcc) {
            let count = d.readInt32()  // count
            let vecId = d.readUInt32() // vector
            let inviteCount = d.readInt32()
            let links = ArrayList<InviteLinkData>()
            var i: Int32 = 0
            while (i < inviteCount) {
                let invCtor = d.readUInt32()
                if (invCtor == 0x0ab4a819) {
                    let linkData = parseExportedChatInviteAsData(d)
                    links.add(linkData)
                } else {
                    // skip unknown invite type
                    break
                }
                i += 1
            }
            Hilog.info(0, "CjTelegram", "[RealMessageService] getExportedChatInvites: got ${links.size} links")
            return links
        }

        Hilog.info(0, "CjTelegram", "[RealMessageService] getExportedChatInvites: unknown constructor 0x${constructor}")
        return ArrayList<InviteLinkData>()
    }

    /**
     * 撤销邀请链接（messages.editExportedChatInvite with revoked=true）
     */
    public func revokeExportedChatInvite(peerType: String, peerId: Int64, link: String): Bool {
        Hilog.info(0, "CjTelegram", "[RealMessageService] revokeExportedChatInvite: link=${link}")
        let client = getMTProtoClient()

        let req = MessagesEditExportedChatInvite()
        req.peer = buildInputPeer(peerType, peerId)
        req.link = link
        req.revoked = true

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) { return false }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()

        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[RealMessageService] revokeExportedChatInvite error: ${errorCode} - ${errorMessage}")
            return false
        }

        // messages.exportedChatInvite#1871be50 or messages.exportedChatInviteReplaced#222600ef
        Hilog.info(0, "CjTelegram", "[RealMessageService] revokeExportedChatInvite: success, constructor=0x${constructor}")
        return true
    }

    /**
     * 解析单个 chatInviteExported 对象，返回链接 URL
     * chatInviteExported#0ab4a819 flags:# revoked:flags.0?true permanent:flags.5?true
     *   request_needed:flags.3?true link:string admin_id:long date:int 
     *   start_date:flags.4?int expire_date:flags.1?int usage_limit:flags.2?int
     *   usage:flags.3?int requested:flags.3?int title:flags.8?string
     */
    private func parseExportedChatInvite(d: TLDeserializer): String {
        let flags = d.readInt32()
        let link = d.readString()
        let _ = d.readInt64() // admin_id
        let _ = d.readInt32() // date
        if ((flags & 16) != 0) { let _ = d.readInt32() } // start_date
        if ((flags & 2) != 0) { let _ = d.readInt32() }  // expire_date
        if ((flags & 4) != 0) { let _ = d.readInt32() }  // usage_limit
        if ((flags & 8) != 0) { let _ = d.readInt32() }  // usage
        if ((flags & 8) != 0) { let _ = d.readInt32() }  // requested
        if ((flags & 256) != 0) { let _ = d.readString() } // title
        return link
    }

    /**
     * 解析单个 chatInviteExported 对象，返回完整数据
     */
    private func parseExportedChatInviteAsData(d: TLDeserializer): InviteLinkData {
        let data = InviteLinkData()
        let flags = d.readInt32()
        data.isRevoked = (flags & 1) != 0
        data.isPermanent = (flags & 32) != 0
        data.link = d.readString()
        data.adminId = d.readInt64()
        data.date = d.readInt32()
        if ((flags & 16) != 0) { let _ = d.readInt32() } // start_date
        if ((flags & 2) != 0) { data.expireDate = d.readInt32() }
        if ((flags & 4) != 0) { data.usageLimit = d.readInt32() }
        if ((flags & 8) != 0) { data.usageCount = d.readInt32() }
        if ((flags & 8) != 0) { let _ = d.readInt32() } // requested
        if ((flags & 256) != 0) { data.title = d.readString() }
        return data
    }
}
