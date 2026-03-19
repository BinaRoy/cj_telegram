package ohos_app_cangjie_entry.core.mtproto

import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
/**
 * TL Dialog 和 Message 类型定义
 * 
 * 对应 TelegramHarmony 的 TLDialogs.ets
 * 用于解析 messages.getDialogs 和消息历史响应
 */

// ==================== Dialog 类型 ====================

public class TLDialog {
    public var peer: PeerResponse = PeerResponse()
    public var topMessage: Int32 = 0
    public var readInboxMaxId: Int32 = 0
    public var readOutboxMaxId: Int32 = 0
    public var unreadCount: Int32 = 0
    public var unreadMentionsCount: Int32 = 0
    public var unreadReactionsCount: Int32 = 0
    public var isPinned: Bool = false
    public var isMarkedUnread: Bool = false
    public var folderId: Int32 = 0
    public var pts: Int32 = 0
    // Phase Q9: 草稿消息文本
    public var draft: String = ""

    public static func deserializeBoxed(d: TLDeserializer): TLDialog {
        let r = TLDialog()
        let constructor = d.readUInt32()

        if (constructor == 0xd58a08c6) {
            // dialog
            let flags = d.readInt32()
            r.isPinned = (flags & 4) != 0
            r.isMarkedUnread = (flags & 8) != 0

            r.peer = PeerResponse.deserializeBoxed(d)
            r.topMessage = d.readInt32()
            r.readInboxMaxId = d.readInt32()
            r.readOutboxMaxId = d.readInt32()
            r.unreadCount = d.readInt32()
            r.unreadMentionsCount = d.readInt32()
            r.unreadReactionsCount = d.readInt32()

            // PeerNotifySettings（跳过）
            skipPeerNotifySettings(d)

            if ((flags & 1) != 0) { r.pts = d.readInt32() }
            // Phase Q9: 解析草稿消息（不再丢弃）
            if ((flags & 2) != 0) { r.draft = parseDraftMessageCapture(d) }
            if ((flags & 16) != 0) { r.folderId = d.readInt32() }
            if ((flags & 32) != 0) { let _ = d.readInt32() } // ttl_period
        } else if (constructor == 0x71bd134c) {
            // dialogFolder - 匹配 TelegramHarmony 结构
            skipDialogFolder(d)
        }

        return r
    }
}

func skipPeerNotifySettings(d: TLDeserializer): Unit {
    // 严格匹配 TelegramHarmony：不检查 constructor，直接读取 flags 和字段
    // 所有版本的 PeerNotifySettings 都使用相同的字段布局
    let _ = d.readUInt32()  // constructor（不检查值）
    let flags = d.readInt32()
    // showPreviews - bit 0, Api.Bool (boxed = UInt32)
    if ((flags & 1) != 0) { let _ = d.readUInt32() }
    // silent - bit 1, Api.Bool (boxed)
    if ((flags & 2) != 0) { let _ = d.readUInt32() }
    // muteUntil - bit 2, Int32
    if ((flags & 4) != 0) { let _ = d.readInt32() }
    // iosSound - bit 3
    if ((flags & 8) != 0) { skipNotificationSound(d) }
    // androidSound - bit 4
    if ((flags & 16) != 0) { skipNotificationSound(d) }
    // otherSound - bit 5
    if ((flags & 32) != 0) { skipNotificationSound(d) }
    // storiesMuted - bit 6, Api.Bool (boxed)
    if ((flags & 64) != 0) { let _ = d.readUInt32() }
    // storiesHideSender - bit 7, Api.Bool (boxed)
    if ((flags & 128) != 0) { let _ = d.readUInt32() }
    // storiesIosSound - bit 8
    if ((flags & 256) != 0) { skipNotificationSound(d) }
    // storiesAndroidSound - bit 9
    if ((flags & 512) != 0) { skipNotificationSound(d) }
    // storiesOtherSound - bit 10
    if ((flags & 1024) != 0) { skipNotificationSound(d) }
}

func skipNotificationSound(d: TLDeserializer): Unit {
    // 严格匹配 TelegramHarmony
    let constructor = d.readUInt32()
    if (constructor == 0x97e8bebe) {
        // notificationSoundDefault - 无字段
    } else if (constructor == 0x6f0c34df) {
        // notificationSoundNone - 无字段
    } else if (constructor == 0x830b9ae4) {
        // notificationSoundLocal - title:string data:string
        let _ = d.readString()
        let _ = d.readString()
    } else if (constructor == 0xff6c8049) {
        // notificationSoundRingtone - id:long
        let _ = d.readInt64()
    }
}

/**
 * Phase Q9: 解析 DraftMessage 并返回草稿文本
 * 
 * draftMessageEmpty#1b0c841a — 无草稿
 * draftMessage#96eaa5eb (Layer 214) — 包含草稿文本
 * draftMessage#96c0e2a8 (旧版) — 同上
 */
func parseDraftMessageCapture(d: TLDeserializer): String {
    let constructor = d.readUInt32()
    if (constructor == 0x1b0c841a) {
        // draftMessageEmpty
        let flags = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readInt32() } // date
        return ""
    }
    // draftMessage#96eaa5eb / #96c0e2a8 / #3fccf7ef
    let flags = d.readInt32()
    if ((flags & 16) != 0) { skipInputReplyTo(d) }  // reply_to - bit 4
    let message = d.readString()  // 草稿文本
    if ((flags & 8) != 0) { skipMessageEntitiesVector(d) }  // entities - bit 3
    if ((flags & 32) != 0) { skipInputMedia(d) }  // media - bit 5
    let _ = d.readInt32()  // date
    if ((flags & 128) != 0) { let _ = d.readInt64() }  // effect - bit 7
    if ((flags & 256) != 0) { skipSuggestedPost(d) }  // suggestedPost - bit 8
    return message
}

func skipDraftMessage(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x1b0c841a) {
        // draftMessageEmpty
        let flags = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readInt32() } // date
        return
    }
    // draftMessage#96eaa5eb (Layer 214) / #96c0e2a8 (old) / #3fccf7ef (older)
    // 严格匹配 TelegramHarmony - 所有版本的字段布局相同
    let flags = d.readInt32()
    if ((flags & 16) != 0) { skipInputReplyTo(d) }  // reply_to - bit 4
    let _ = d.readString()  // message
    if ((flags & 8) != 0) { skipMessageEntitiesVector(d) }  // entities - bit 3
    if ((flags & 32) != 0) { skipInputMedia(d) }  // media - bit 5
    let _ = d.readInt32()  // date
    if ((flags & 128) != 0) { let _ = d.readInt64() }  // effect - bit 7
    if ((flags & 256) != 0) { skipSuggestedPost(d) }  // suggestedPost - bit 8
}

func skipInputReplyTo(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x22c0f6d5) {
        // inputReplyToMessage
        let flags = d.readInt32()
        let _ = d.readInt32()  // reply_to_msg_id
        if ((flags & 1) != 0) { let _ = d.readInt32() }  // top_msg_id
        if ((flags & 2) != 0) { let _ = PeerResponse.deserializeBoxed(d) }  // reply_to_peer_id (InputPeer)
        if ((flags & 4) != 0) { let _ = d.readInt32() }  // quote_text
        if ((flags & 4) != 0) { skipMessageEntitiesVector(d) }  // quote_entities
        if ((flags & 8) != 0) { let _ = d.readInt32() }  // quote_offset
        return
    }
    if (constructor == 0xc1e4c0ac) {
        // inputReplyToStory
        let _ = PeerResponse.deserializeBoxed(d)  // peer (InputPeer - but reading as Peer for constructor)
        let _ = d.readInt32()  // story_id
        return
    }
}

func skipInputMedia(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    // inputMediaEmpty#9664f57f
    if (constructor == 0x9664f57f) { return }
    // 其他 InputMedia 类型 - 复杂，简化处理
    Hilog.info(0, "CjTelegram", "[skipInputMedia] Skipping unknown InputMedia: ${constructor}")
}

func skipDialogFolder(d: TLDeserializer): Unit {
    // 严格匹配 TelegramHarmony 的 skipDialogFolder
    let flags = d.readInt32()
    // skipFolder (boxed)
    let _ = d.readUInt32() // folder constructor
    let folderFlags = d.readInt32()
    let _ = d.readInt32() // id
    let _ = d.readString() // title
    if ((folderFlags & 8) != 0) { skipChatPhoto(d) } // photo
    // 继续 DialogFolder 的其余字段
    let _ = PeerResponse.deserializeBoxed(d)  // peer
    let _ = d.readInt32()  // topMessage
    let _ = d.readInt32()  // unreadMutedPeersCount
    let _ = d.readInt32()  // unreadUnmutedPeersCount
    let _ = d.readInt32()  // unreadMutedMessagesCount
    let _ = d.readInt32()  // unreadUnmutedMessagesCount
}

// ==================== Message 类型 ====================

public class TLMessage {
    public var id: Int32 = 0
    public var fromId: Option<PeerResponse> = None
    public var peerId: PeerResponse = PeerResponse()
    public var date: Int32 = 0
    public var message: String = ""
    public var isOutgoing: Bool = false
    public var isEmpty: Bool = false
    public var isService: Bool = false

    // Phase A2 新增: 媒体/转发/回复/编辑信息
    public var mediaType: String = ""         // photo/video/voice/audio/document/sticker/gif/location/contact/poll
    public var mediaDescription: String = ""  // "[Photo]", "[Video]", "[Voice Message]", etc.
    public var fwdFromName: String = ""       // 转发来源名称
    public var replyToMsgId: Int32 = 0        // 回复的消息 ID
    public var editDate: Int32 = 0            // 编辑时间（0 = 未编辑）
    public var views: Int32 = 0               // 查看次数（频道）
    public var forwards: Int32 = 0            // 转发次数（频道）
    public var isPinned: Bool = false         // 是否置顶

    // 照片元数据（用于下载和显示）
    public var photoId: Int64 = 0
    public var photoAccessHash: Int64 = 0
    public var photoFileReference: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var photoDcId: Int32 = 0
    // Phase Q7: 照片尺寸（来自最大 PhotoSize 的 w/h）
    public var photoWidth: Int32 = 0
    public var photoHeight: Int32 = 0
    public var photoFileSize: Int32 = 0
    // Phase Q7: Stripped thumb（来自 photoStrippedSize 的 bytes，用于即时模糊预览）
    public var strippedThumb: Array<Byte> = Array<Byte>(0, repeat: 0)

    // Phase H: 文档元数据（视频/语音/文件/GIF/贴纸）
    public var documentId: Int64 = 0
    public var documentAccessHash: Int64 = 0
    public var documentFileReference: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var documentDcId: Int32 = 0
    public var documentSize: Int64 = 0
    public var documentMimeType: String = ""
    public var documentFileName: String = ""
    // 视频属性
    public var videoDuration: Int32 = 0
    public var videoWidth: Int32 = 0
    public var videoHeight: Int32 = 0
    // 音频/语音属性
    public var audioDuration: Int32 = 0
    public var audioTitle: String = ""
    public var audioPerformer: String = ""
    // Phase Q2: 语音波形数据（来自 documentAttributeAudio.waveform）
    public var audioWaveform: Array<Byte> = Array<Byte>(0, repeat: 0)
    // Phase Q3: 贴纸 alt emoji（来自 documentAttributeSticker.alt）
    public var stickerAlt: String = ""
    // Phase Q5: 网页预览数据（来自 messageMediaWebPage.webPage）
    public var webPageUrl: String = ""
    public var webPageSiteName: String = ""
    public var webPageTitle: String = ""
    public var webPageDescription: String = ""
    // Phase P7B-1: 网页预览缩略图（来自 webPage.photo）
    public var webPagePhotoId: Int64 = 0
    public var webPagePhotoAccessHash: Int64 = 0
    public var webPagePhotoFileReference: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var webPagePhotoDcId: Int32 = 0

    // Phase Q8: 投票数据（来自 messageMediaPoll）
    public var pollId: Int64 = 0
    public var pollQuestion: String = ""
    public var pollClosed: Bool = false
    public var pollQuiz: Bool = false
    public var pollMultipleChoice: Bool = false
    public var pollTotalVoters: Int32 = 0
    public var pollSolution: String = ""
    public var pollOptions: ArrayList<TLPollOption> = ArrayList<TLPollOption>()

    // Phase Q11: 富文本实体
    public var textEntities: ArrayList<TLTextEntity> = ArrayList<TLTextEntity>()

    // Phase T2: 通话消息数据 (messageActionPhoneCall)
    public var callId: Int64 = 0
    public var callReason: UInt32 = 0       // PhoneCallDiscardReason constructor (0=none)
    public var callDuration: Int32 = 0      // duration in seconds

    // Phase P5-13: 位置消息数据（来自 messageMediaGeo/messageMediaGeoLive）
    public var locationLat: Float64 = 0.0
    public var locationLng: Float64 = 0.0
    public var isLiveLocation: Bool = false
    public var liveLocationPeriod: Int32 = 0

    // Reactions 数据（Phase H6: 消息反应）
    public var reactions: ArrayList<TLReactionCount> = ArrayList<TLReactionCount>()

    public static func deserializeBoxed(d: TLDeserializer): TLMessage {
        let constructor = d.readUInt32()
        return deserializeWithConstructor(constructor, d)
    }

    public static func deserializeWithConstructor(constructor: UInt32, d: TLDeserializer): TLMessage {
        let r = TLMessage()

        if (constructor == 0x90a6ca84) {
            // messageEmpty
            r.isEmpty = true
            let flags = d.readInt32()
            r.id = d.readInt32()
            if ((flags & 1) != 0) { r.peerId = PeerResponse.deserializeBoxed(d) }
            return r
        }

        if (constructor == 0x7a800e0a) {
            // messageService#7a800e0a - 严格匹配 TelegramHarmony
            r.isService = true
            let flags = d.readInt32()
            r.isOutgoing = (flags & 2) != 0
            r.id = d.readInt32()
            if ((flags & 256) != 0) { r.fromId = Some(PeerResponse.deserializeBoxed(d)) }  // from_id - bit 8
            r.peerId = PeerResponse.deserializeBoxed(d)
            if ((flags & 268435456) != 0) { let _ = PeerResponse.deserializeBoxed(d) }  // saved_peer_id - bit 28
            if ((flags & 8) != 0) { skipMessageReplyHeader(d) }  // reply_to - bit 3
            r.date = d.readInt32()
            // Phase T2: Capture messageActionPhoneCall data before skipping
            parseMessageActionCapture(d, r)
            // reactions - bit 20 (1048576) — Phase H6: 解析而非跳过
            if ((flags & 1048576) != 0) { r.reactions = parseMessageReactions(d) }
            // ttl_period - bit 25 (33554432)
            if ((flags & 33554432) != 0) { let _ = d.readInt32() }
            // Set default message for non-call service messages
            if (r.callId == 0) {
                r.message = "[服务消息]"
            }
            return r
        }

        // 验证是否为 message 构造器（匹配 TelegramHarmony 对 MESSAGE/MESSAGE_V2 的检查）
        if (constructor != 0x9cb490e9 && constructor != 0x9815cec8) {
            Hilog.info(0, "CjTelegram", "[TLMessage] Unknown message constructor: ${constructor}")
            throw IllegalArgumentException("[TLMessage] Unknown message constructor: ${constructor}")
        }

        // message#9cb490e9 (Layer 221) or message#9815cec8 (Layer 196+)
        // 严格匹配 TelegramHarmony：BOTH constructors have flags2！
        let flags = d.readInt32()
        let flags2 = d.readInt32()  // 两个 constructor 都必须读 flags2

        r.isOutgoing = (flags & 2) != 0
        r.isPinned = (flags & (1 << 24)) != 0  // pinned flag = bit 24
        r.id = d.readInt32()

        if ((flags & (1 << 8)) != 0) { r.fromId = Some(PeerResponse.deserializeBoxed(d)) }
        if ((flags & (1 << 29)) != 0) { let _ = d.readInt32() } // from_boosts_applied

        r.peerId = PeerResponse.deserializeBoxed(d)

        if ((flags & (1 << 28)) != 0) { let _ = PeerResponse.deserializeBoxed(d) } // savedPeerId
        // Phase A2: 解析转发信息（捕获 fromName）
        if ((flags & 4) != 0) { r.fwdFromName = parseMessageFwdHeaderName(d) }
        if ((flags & (1 << 11)) != 0) { let _ = d.readInt64() } // via_bot_id
        if ((flags2 & 1) != 0) { let _ = d.readInt64() } // via_business_bot_id (flags2 bit 0)
        // Phase A2: 解析回复信息（捕获 replyToMsgId）
        if ((flags & 8) != 0) { r.replyToMsgId = parseMessageReplyHeaderId(d) }

        r.date = d.readInt32()
        r.message = d.readString()

        // ============ 严格匹配 TelegramHarmony 的字段顺序 ============
        // Phase A2: 解析媒体类型（捕获 mediaType + mediaDescription + 照片元数据）
        if ((flags & 512) != 0) {
            let mediaInfo = parseMessageMediaTypeWithPhoto(d, Some(r))
            r.mediaType = mediaInfo[0]
            r.mediaDescription = mediaInfo[1]
            // 如果消息文本为空且不是 photo（photo 会显示图片），用媒体描述作为显示文本
            if (r.message.isEmpty() && !r.mediaDescription.isEmpty() && r.mediaType != "photo") {
                r.message = r.mediaDescription
            }
        }
        // replyMarkup - flags bit 6 (64)
        if ((flags & 64) != 0) { skipReplyMarkup(d) }
        // entities - flags bit 7 (128) - Phase Q11: 捕获实体
        if ((flags & 128) != 0) { r.textEntities = parseMessageEntitiesCapture(d) }
        // Phase A2: 捕获 views + forwards（频道消息）
        if ((flags & 1024) != 0) {
            r.views = d.readInt32()
            r.forwards = d.readInt32()
        }
        // replies - flags bit 23 (8388608)
        if ((flags & 8388608) != 0) { skipMessageReplies(d) }
        // Phase A2: 捕获 editDate
        if ((flags & 32768) != 0) { r.editDate = d.readInt32() }
        // postAuthor - flags bit 16 (65536)
        if ((flags & 65536) != 0) { let _ = d.readString() }
        // groupedId - flags bit 17 (131072)
        if ((flags & 131072) != 0) { let _ = d.readInt64() }
        // reactions - flags bit 20 (1048576) — Phase H6: 解析而非跳过
        if ((flags & 1048576) != 0) { r.reactions = parseMessageReactions(d) }
        // restrictionReason - flags bit 22 (4194304)
        if ((flags & 4194304) != 0) { skipVector(d) }
        // ttlPeriod - flags bit 25 (33554432)
        if ((flags & 33554432) != 0) { let _ = d.readInt32() }
        // quickReplyShortcutId - flags bit 30 (1073741824)
        if ((flags & 1073741824) != 0) { let _ = d.readInt32() }
        // flags2 字段（两个 constructor 都适用 — 匹配 TelegramHarmony）
        // effect - flags2 bit 2 (4)
        if ((flags2 & 4) != 0) { let _ = d.readInt64() }
        // factcheck - flags2 bit 3 (8)
        if ((flags2 & 8) != 0) { skipFactCheck(d) }
        // reportDeliveryUntilDate - flags2 bit 5 (32)
        if ((flags2 & 32) != 0) { let _ = d.readInt32() }
        // paidMessageStars - flags2 bit 6 (64)
        if ((flags2 & 64) != 0) { let _ = d.readInt64() }
        // suggestedPost - flags2 bit 7 (128)
        if ((flags2 & 128) != 0) { skipSuggestedPost(d) }
        // scheduleRepeatPeriod - flags2 bit 10 (1024)
        if ((flags2 & 1024) != 0) { let _ = d.readInt32() }
        // summaryFromLanguage - flags2 bit 11 (2048)
        if ((flags2 & 2048) != 0) { let _ = d.readString() }

        return r
    }
}

// ==================== Phase A2: 解析函数（捕获数据）====================

/**
 * 解析 MessageMedia 类型 — 仅提取类型和描述文本，通过 peek + reset 复用 skipMessageMedia
 * 
 * 返回: (mediaType, mediaDescription)
 * mediaType: "photo", "video", "voice", "audio", "document", "sticker", "gif", "location", "contact", "poll", etc.
 * mediaDescription: "[Photo]", "[Video]", "[Voice Message]", "[File: name.pdf]", etc.
 */
func parseMessageMediaType(d: TLDeserializer): Array<String> {
    return parseMessageMediaTypeWithPhoto(d, None)
}

/**
 * 解析媒体类型，如果是 photo 类型则将元数据写入 TLMessage
 */
func parseMessageMediaTypeWithPhoto(d: TLDeserializer, msg: Option<TLMessage>): Array<String> {
    let savedOffset = d.getOffset()
    let constructor = d.readUInt32()

    var mediaType = ""
    var mediaDesc = ""

    if (constructor == 0x3ded6320) {
        // messageMediaEmpty — 无媒体
        return ["", ""]
    } else if (constructor == 0x695150d7) {
        // messageMediaPhoto#695150d7 flags:# photo:flags.0?Photo ttl_seconds:flags.2?int
        mediaType = "photo"
        mediaDesc = "[Photo]"
        // 捕获照片元数据
        let flags = d.readInt32()
        if ((flags & 1) != 0) {
            let photoConstructor = d.readUInt32()
            if (photoConstructor == 0x2331b22d) {
                // photoEmpty#2331b22d id:long = Photo
                let _ = d.readInt64()  // 必须消费 id 字段，否则反序列化器位置错乱
            } else {
                // photo#fb197a65 或其他版本的 Photo — 完整照片
                let photoFlags = d.readInt32()
                let photoId = d.readInt64()
                let accessHash = d.readInt64()
                let fileReference = d.readBytes()
                let _ = d.readInt32() // date
                // Phase Q7: 解析 sizes vector，捕获最大分辨率 + stripped thumb
                var maxW: Int32 = 0
                var maxH: Int32 = 0
                var maxFileSize: Int32 = 0
                var strippedBytes = Array<Byte>(0, repeat: 0)
                let vecConst = d.readUInt32()
                if (vecConst == TLConstructors.VECTOR) {
                    let count = d.readInt32()
                    for (_i in 0..Int64(count)) {
                        let (w, h, sz, isStripped, thumbData) = parsePhotoSizeCapture(d)
                        if (isStripped && thumbData.size > 0) {
                            strippedBytes = thumbData
                        } else if (w > maxW) {
                            maxW = w
                            maxH = h
                            maxFileSize = sz
                        }
                    }
                }
                // 跳过 video_sizes
                if ((photoFlags & 2) != 0) {
                    let vecConst2 = d.readUInt32()
                    if (vecConst2 == TLConstructors.VECTOR) {
                        let count2 = d.readInt32()
                        for (_i in 0..Int64(count2)) { skipVideoSize(d) }
                    }
                }
                let dcId = d.readInt32()
                // 存储到 TLMessage
                match (msg) {
                    case Some(m) =>
                        m.photoId = photoId
                        m.photoAccessHash = accessHash
                        m.photoFileReference = fileReference
                        m.photoDcId = dcId
                        m.photoWidth = maxW
                        m.photoHeight = maxH
                        m.photoFileSize = maxFileSize
                        m.strippedThumb = strippedBytes
                        Hilog.info(0, "CjTelegram", "[parseMedia] Photo: id=${photoId}, dcId=${dcId}, size=${maxW}x${maxH}, fileSize=${maxFileSize}, hasThumb=${strippedBytes.size > 0}")
                    case None => ()
                }
            }
        }
        if ((flags & 4) != 0) { let _ = d.readInt32() } // ttl_seconds
        return [mediaType, mediaDesc]
    } else if (constructor == 0x56e0d474) {
        // messageMediaGeo#56e0d474 geo:GeoPoint
        // Phase P5-13: 解析 GeoPoint 提取经纬度
        mediaType = "location"
        let geoConstructor = d.readUInt32()
        if (geoConstructor != 0x1117dd5f) {
            // geoPoint#b2a2f663 flags:# long:double lat:double access_hash:long accuracy_radius:flags.0?int
            let geoFlags = d.readInt32()
            let lng = d.readDouble()
            let lat = d.readDouble()
            let _ = d.readInt64()  // access_hash
            if ((geoFlags & 1) != 0) { let _ = d.readInt32() }  // accuracy_radius
            match (msg) {
                case Some(m) =>
                    m.locationLat = lat
                    m.locationLng = lng
                case None => ()
            }
            let latStr = "${lat}"
            let lngStr = "${lng}"
            // 截取前 8 个字符作为坐标显示
            let shortLat = if (latStr.size > 8) { latStr[0..8] } else { latStr }
            let shortLng = if (lngStr.size > 8) { lngStr[0..8] } else { lngStr }
            mediaDesc = "${shortLat}, ${shortLng}"
        } else {
            mediaDesc = "[Location]"
        }
        return [mediaType, mediaDesc]
    } else if (constructor == 0xb940c666) {
        // messageMediaGeoLive#b940c666 flags:# geo:GeoPoint heading:flags.0?int period:int proximity_notification_radius:flags.1?int
        // Phase P5-13: 解析实时位置的 GeoPoint
        mediaType = "location"
        let liveFlags = d.readInt32()
        let geoConstructor2 = d.readUInt32()
        if (geoConstructor2 != 0x1117dd5f) {
            let geoFlags2 = d.readInt32()
            let lng2 = d.readDouble()
            let lat2 = d.readDouble()
            let _ = d.readInt64()  // access_hash
            if ((geoFlags2 & 1) != 0) { let _ = d.readInt32() }  // accuracy_radius
            match (msg) {
                case Some(m) =>
                    m.locationLat = lat2
                    m.locationLng = lng2
                    m.isLiveLocation = true
                case None => ()
            }
            let latStr2 = "${lat2}"
            let lngStr2 = "${lng2}"
            let shortLat2 = if (latStr2.size > 8) { latStr2[0..8] } else { latStr2 }
            let shortLng2 = if (lngStr2.size > 8) { lngStr2[0..8] } else { lngStr2 }
            mediaDesc = "${shortLat2}, ${shortLng2}"
        } else {
            mediaDesc = "[Live Location]"
            match (msg) {
                case Some(m) => m.isLiveLocation = true
                case None => ()
            }
        }
        if ((liveFlags & 1) != 0) { let _ = d.readInt32() }  // heading
        let livePeriod = d.readInt32()  // period
        match (msg) {
            case Some(m) => m.liveLocationPeriod = livePeriod
            case None => ()
        }
        if ((liveFlags & 2) != 0) { let _ = d.readInt32() }  // proximity_notification_radius
        return [mediaType, mediaDesc]
    } else if (constructor == 0x70322949) {
        // messageMediaContact — 读取联系人名称
        let _ = d.readString()    // phone
        let firstName = d.readString()
        let lastName = d.readString()
        mediaType = "contact"
        mediaDesc = "[Contact: ${firstName} ${lastName}]"
        // 不 reset — 但我们需要 reset 后用 skipMessageMedia 来完整跳过
        // 所以先记录名称，然后 reset
    } else if (constructor == 0x9f84f49e) {
        mediaType = "unsupported"
        mediaDesc = "[Unsupported Media]"
    } else if (constructor == 0x52d8ccd9 || constructor == 0x4cf4d72d || constructor == 0xdd570ee5) {
        // messageMediaDocument — 需要检测子类型 + 捕获文档元数据
        let docInfo = peekDocumentSubtypeWithMeta(d, constructor, msg)
        mediaType = docInfo[0]
        mediaDesc = docInfo[1]
        // 已经完整解析，直接返回
        return [mediaType, mediaDesc]
    } else if (constructor == 0xddf10c3b || constructor == 0xa32dd600) {
        // messageMediaWebPage — Phase Q5: 解析 WebPage 提取预览数据
        mediaType = "webpage"
        // 新版 0xddf10c3b 有 flags
        if (constructor == 0xddf10c3b) {
            let _ = d.readInt32()  // flags
        }
        // 解析 WebPage 并捕获到 TLMessage
        match (msg) {
            case Some(m) => parseWebPageCapture(d, m)
            case None => skipWebPage(d)
        }
        mediaDesc = ""  // 网页预览不单独作为 mediaDescription
        // 已完整解析，直接返回
        return [mediaType, mediaDesc]
    } else if (constructor == 0x2ec0533f) {
        mediaType = "venue"
        mediaDesc = "[Venue]"
    } else if (constructor == 0xfdb19008) {
        mediaType = "game"
        mediaDesc = "[Game]"
    } else if (constructor == 0x4bd6e798) {
        // messageMediaPoll#4bd6e798 poll:Poll results:PollResults
        mediaType = "poll"
        // Phase Q8: 解析完整投票数据（不再只是 skip）
        match (msg) {
            case Some(m) =>
                parsePollCapture(d, m)
                parsePollResultsCapture(d, m)
                // 将投票选项与结果合并
                mergePollResults(m)
                mediaDesc = if (m.pollQuestion.size > 0) { m.pollQuestion } else { "[Poll]" }
                return [mediaType, mediaDesc]
            case None => ()
        }
        mediaDesc = "[Poll]"
    } else if (constructor == 0x08cbec07 || constructor == 0x3f7ee58b) {
        mediaType = "dice"
        mediaDesc = "[Dice]"
    } else if (constructor == 0x68cb6283 || constructor == 0xc6b68300) {
        mediaType = "story"
        mediaDesc = "[Story]"
    } else if (constructor == 0xaa073beb || constructor == 0xdaad85b0) {
        mediaType = "giveaway"
        mediaDesc = "[Giveaway]"
    } else if (constructor == 0xa8852491) {
        mediaType = "paidMedia"
        mediaDesc = "[Paid Media]"
    } else if (constructor == 0xf6a548d3) {
        mediaType = "invoice"
        mediaDesc = "[Invoice]"
    } else {
        mediaType = "other"
        mediaDesc = ""
    }

    // Reset 到 media 开始位置，用原始 skipMessageMedia 完整跳过
    d.setOffset(savedOffset)
    skipMessageMedia(d)

    return [mediaType, mediaDesc]
}

/**
 * 窥探 Document 子类型（video/voice/audio/sticker/gif/document）
 * 解析 document 的 attributes 来确定具体类型
 * 
 * 注意：此函数完整解析 messageMediaDocument，不需要 reset
 */
func peekDocumentSubtype(d: TLDeserializer, constructor: UInt32): Array<String> {
    return peekDocumentSubtypeWithMeta(d, constructor, None)
}

/**
 * 窥探 Document 子类型并捕获元数据到 TLMessage（如果提供）
 */
func peekDocumentSubtypeWithMeta(d: TLDeserializer, constructor: UInt32, msg: Option<TLMessage>): Array<String> {
    var docType = "document"
    var docDesc = "[File]"
    var fileName = ""

    if (constructor == 0x52d8ccd9) {
        // messageMediaDocument#52d8ccd9 (Layer 221)
        let flags = d.readInt32()
        if ((flags & 1) != 0) {
            // 解析 document 以提取类型 + 捕获元数据
            let docInfo = parseDocumentForTypeWithMeta(d, msg)
            docType = docInfo[0]
            docDesc = docInfo[1]
            fileName = docInfo[2]
        }
        if ((flags & 32) != 0) { skipDocumentVector(d) }  // altDocuments
        if ((flags & 512) != 0) { skipPhoto(d) }          // videoCover
        if ((flags & 1024) != 0) { let _ = d.readInt32() } // videoTimestamp
        if ((flags & 4) != 0) { let _ = d.readInt32() }   // ttlSeconds
    } else if (constructor == 0x4cf4d72d || constructor == 0xdd570ee5) {
        // 旧版 messageMediaDocument
        let flags = d.readInt32()
        if ((flags & 4) != 0) {
            let docInfo = parseDocumentForTypeWithMeta(d, msg)
            docType = docInfo[0]
            docDesc = docInfo[1]
            fileName = docInfo[2]
        }
        if ((flags & 32) != 0) { skipDocument(d) }        // altDocument
        if ((flags & 1) != 0) { let _ = d.readInt32() }   // ttlSeconds
    }

    return [docType, docDesc]
}

func parseDocumentForType(d: TLDeserializer): Array<String> {
    return parseDocumentForTypeWithMeta(d, None)
}

/**
 * 解析 Document 结构以提取类型信息 + 捕获元数据
 * 基于 TelegramHarmony 的 parseMessageMediaDocumentNew 逻辑
 * 
 * 返回: [type, description, fileName]
 * 如果 msg 不为 None，将文档元数据写入 TLMessage
 */
func parseDocumentForTypeWithMeta(d: TLDeserializer, msg: Option<TLMessage>): Array<String> {
    let constructor = d.readUInt32()
    if (constructor == 0x36f8c871) {
        // documentEmpty
        let _ = d.readInt64()
        return ["document", "[File]", ""]
    }

    // document#8fd4c4d8
    let flags = d.readInt32()
    let docId = d.readInt64()  // id
    let docAccessHash = d.readInt64()  // access_hash
    let docFileReference = d.readBytes()  // file_reference
    let _ = d.readInt32()  // date
    let mimeType = d.readString()  // mime_type — 用于类型检测
    let docSize = d.readInt64()  // size

    // thumbs
    if ((flags & 1) != 0) {
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) { skipPhotoSize(d) }
        }
    }
    // video_thumbs
    if ((flags & 2) != 0) {
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) { skipVideoSize(d) }
        }
    }
    let docDcId = d.readInt32()  // dc_id

    // 解析 attributes 来确定子类型
    var isVideo = false
    var isRoundVideo = false
    var isVoice = false
    var isAudio = false
    var isSticker = false
    var isAnimated = false
    var fileName = ""
    var videoDuration: Int32 = 0
    var videoWidth: Int32 = 0
    var videoHeight: Int32 = 0
    var audioDuration: Int32 = 0
    var audioTitle = ""
    var audioPerformer = ""
    var audioWaveform = Array<Byte>(0, repeat: 0)
    var stickerAlt = ""

    let attrVecConst = d.readUInt32()
    if (attrVecConst == TLConstructors.VECTOR) {
        let attrCount = d.readInt32()
        for (_i in 0..Int64(attrCount)) {
            let attrConstructor = d.readUInt32()

            if (attrConstructor == 0x43C57C48 || attrConstructor == 0xd38ff1c2) {
                // documentAttributeVideo (0x43C57C48 = Layer 190+, 0xd38ff1c2 = 中间版本)
                // 严格匹配 TelegramHarmony skipDocumentAttribute 的字段顺序:
                // flags:# duration:double w:int h:int preload_prefix_size:flags.2?int video_start_ts:flags.4?double video_codec:flags.5?string
                isVideo = true
                let attrFlags = d.readInt32()
                // flags.0 = roundMessage (圆形视频消息)
                if ((attrFlags & 1) != 0) { isRoundVideo = true }
                let dur = d.readDouble()  // duration (double)
                videoDuration = Int32(dur)
                videoWidth = d.readInt32()   // w
                videoHeight = d.readInt32()   // h
                if ((attrFlags & 4) != 0) { let _ = d.readInt32() }    // preload_prefix_size - bit 2
                if ((attrFlags & 16) != 0) { let _ = d.readDouble() }  // video_start_ts - bit 4
                if ((attrFlags & 32) != 0) { let _ = d.readString() }  // video_codec - bit 5 (仅 0x43C57C48)
            } else if (attrConstructor == 0xef02ce6) {
                // documentAttributeVideo (旧版) — duration 是 int 而不是 double
                isVideo = true
                let attrFlags = d.readInt32()
                if ((attrFlags & 1) != 0) { isRoundVideo = true }
                let dur = d.readInt32()  // duration (int)
                videoDuration = dur
                videoWidth = d.readInt32()   // w
                videoHeight = d.readInt32()   // h
            } else if (attrConstructor == 0x9852f9c6) {
                // documentAttributeAudio#9852f9c6
                // flags:# voice:flags.10 duration:int title:flags.0?string
                //   performer:flags.1?string waveform:flags.2?bytes
                let attrFlags = d.readInt32()
                isVoice = (attrFlags & 1024) != 0  // voice flag = bit 10
                if (!isVoice) { isAudio = true }
                audioDuration = d.readInt32()  // duration
                if ((attrFlags & 1) != 0) { audioTitle = d.readString() }   // title
                if ((attrFlags & 2) != 0) { audioPerformer = d.readString() }   // performer
                // Phase Q2: 捕获 waveform 字节数据（而非丢弃）
                if ((attrFlags & 4) != 0) { audioWaveform = d.readBytes() }    // waveform
            } else if (attrConstructor == 0x6319d612) {
                // documentAttributeSticker#6319d612
                // flags:# mask:flags.1 alt:string stickerset:InputStickerSet
                //   mask_coords:flags.0?MaskCoords
                isSticker = true
                let attrFlags = d.readInt32()
                stickerAlt = d.readString()  // Phase Q3: 捕获 alt emoji
                skipInputStickerSet(d)
                if ((attrFlags & 1) != 0) {
                    let _ = d.readInt32()
                    let _ = d.readDouble()
                    let _ = d.readDouble()
                    let _ = d.readDouble()
                }
            } else if (attrConstructor == 0x11b58939) {
                // documentAttributeAnimated
                isAnimated = true
            } else if (attrConstructor == 0x15590068) {
                // documentAttributeFilename
                fileName = d.readString()
            } else if (attrConstructor == 0x6c37c15c) {
                // documentAttributeImageSize
                let _ = d.readInt32()
                let _ = d.readInt32()
            } else if (attrConstructor == 0x9801d2f7) {
                // documentAttributeHasStickers — 无字段
            } else if (attrConstructor == 0xfd149899) {
                // documentAttributeCustomEmoji
                let _ = d.readInt32()
                let _ = d.readString()
                skipInputStickerSet(d)
            } else {
                // 未知属性 — 无法安全跳过(不知道字段长度)，抛出异常触发恢复
                Hilog.info(0, "CjTelegram", "[parseDocumentForType] Unknown attr constructor: ${attrConstructor}")
                throw IllegalArgumentException("[parseDocumentForType] Unknown attr constructor: ${attrConstructor}")
            }
        }
    }

    // Phase H: 将文档元数据写入 TLMessage
    match (msg) {
        case Some(m) =>
            m.documentId = docId
            m.documentAccessHash = docAccessHash
            m.documentFileReference = docFileReference
            m.documentDcId = docDcId
            m.documentSize = docSize
            m.documentMimeType = mimeType
            m.documentFileName = fileName
            m.videoDuration = videoDuration
            m.videoWidth = videoWidth
            m.videoHeight = videoHeight
            m.audioDuration = audioDuration
            m.audioTitle = audioTitle
            m.audioPerformer = audioPerformer
            m.audioWaveform = audioWaveform
            m.stickerAlt = stickerAlt
            Hilog.info(0, "CjTelegram", "[parseDocument] Captured: id=${docId}, mime=${mimeType}, size=${docSize}, file=${fileName}, video=${isVideo}(${videoDuration}s ${videoWidth}x${videoHeight}), waveform=${audioWaveform.size}B, stickerAlt=${stickerAlt}")
        case None => ()
    }

    // 基于属性确定子类型（匹配 TelegramHarmony 的逻辑）
    if (isSticker) {
        // Phase Q3: 使用 alt emoji 作为 mediaDescription（如 "😂"）
        let stickerDesc = if (stickerAlt.size > 0) { stickerAlt } else { "[Sticker]" }
        return ["sticker", stickerDesc, fileName]
    }
    if (isAnimated && !isVideo) {
        return ["gif", "[GIF]", fileName]
    }
    if (isVoice) {
        return ["voice", "[Voice Message]", fileName]
    }
    if (isAudio) {
        return ["audio", "[Audio]", fileName]
    }
    if (isVideo) {
        // Phase P6-11: 圆形视频消息 (Video Note)
        if (isRoundVideo) {
            let durationStr = formatDuration(videoDuration)
            return ["video_note", "[Video Note ${durationStr}]", fileName]
        }
        // 区分视频和 GIF（round message / animated）
        if (mimeType == "video/mp4" && isAnimated) {
            return ["gif", "[GIF]", fileName]
        }
        let durationStr = formatDuration(videoDuration)
        return ["video", "[Video ${durationStr}]", fileName]
    }

    // 普通文件
    if (fileName.size > 0) {
        return ["document", "[File: ${fileName}]", fileName]
    }
    return ["document", "[File]", fileName]
}

/**
 * 格式化时长（秒 → MM:SS）
 */
func formatDuration(seconds: Int32): String {
    let mins = seconds / 60
    let secs = seconds % 60
    let mStr = if (mins < 10) { "0${mins}" } else { "${mins}" }
    let sStr = if (secs < 10) { "0${secs}" } else { "${secs}" }
    return "${mStr}:${sStr}"
}

/**
 * 解析 FwdHeader 并提取转发来源名称
 * 其他字段正常跳过
 */
func parseMessageFwdHeaderName(d: TLDeserializer): String {
    let _ = d.readUInt32() // constructor
    let flags = d.readInt32()
    var fromName = ""
    if ((flags & 1) != 0) { let _ = PeerResponse.deserializeBoxed(d) }  // fromId
    if ((flags & 32) != 0) { fromName = d.readString() }  // fromName
    let _ = d.readInt32()  // date
    if ((flags & 4) != 0) { let _ = d.readInt32() }
    if ((flags & 8) != 0) { let _ = d.readString() }
    if ((flags & 16) != 0) { let _ = PeerResponse.deserializeBoxed(d) }
    if ((flags & 16) != 0) { let _ = d.readInt32() }
    if ((flags & 256) != 0) { let _ = PeerResponse.deserializeBoxed(d) }
    if ((flags & 512) != 0) { let _ = d.readString() }
    if ((flags & 1024) != 0) { let _ = d.readInt32() }
    if ((flags & 64) != 0) { let _ = d.readString() }
    return fromName
}

/**
 * 解析 ReplyHeader 并提取 replyToMsgId
 * 其他字段正常跳过
 */
func parseMessageReplyHeaderId(d: TLDeserializer): Int32 {
    let constructor = d.readUInt32()
    let flags = d.readInt32()
    var replyToMsgId: Int32 = 0
    if ((flags & 16) != 0) { replyToMsgId = d.readInt32() }  // replyToMsgId - bit 4
    if ((flags & 1) != 0) { let _ = PeerResponse.deserializeBoxed(d) }
    if ((flags & 32) != 0) { skipMessageFwdHeader(d) }
    if ((flags & 256) != 0) { skipMessageMedia(d) }
    if ((flags & 2) != 0) { let _ = d.readInt32() }
    if ((flags & 64) != 0) { let _ = d.readString() }
    if ((flags & 128) != 0) { skipMessageEntitiesVector(d) }
    if ((flags & 1024) != 0) { let _ = d.readInt32() }
    if ((flags & 2048) != 0) { let _ = d.readInt32() }
    return replyToMsgId
}

// ==================== 原始跳过函数（保持不变）====================

func skipMessageReplyHeader(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    // 支持 Layer 214 (0x6917560b) 和旧版 (0x9ce2bb64, 0xa6d57763) - 匹配 TelegramHarmony
    let flags = d.readInt32()
    if ((flags & 16) != 0) { let _ = d.readInt32() }  // replyToMsgId - bit 4
    if ((flags & 1) != 0) { let _ = PeerResponse.deserializeBoxed(d) }  // replyToPeerId - bit 0
    if ((flags & 32) != 0) { skipMessageFwdHeader(d) }  // replyFrom - bit 5
    if ((flags & 256) != 0) { skipMessageMedia(d) }  // replyMedia - bit 8
    if ((flags & 2) != 0) { let _ = d.readInt32() }  // replyToTopId - bit 1
    if ((flags & 64) != 0) { let _ = d.readString() }  // quoteText - bit 6
    if ((flags & 128) != 0) { skipMessageEntitiesVector(d) }  // quoteEntities - bit 7
    if ((flags & 1024) != 0) { let _ = d.readInt32() }  // quoteOffset - bit 10
    if ((flags & 2048) != 0) { let _ = d.readInt32() }  // todoItemId - bit 11
}

func skipMessageFwdHeader(d: TLDeserializer): Unit {
    let _ = d.readUInt32() // constructor
    let flags = d.readInt32()
    if ((flags & 1) != 0) { let _ = PeerResponse.deserializeBoxed(d) }  // fromId - bit 0
    if ((flags & 32) != 0) { let _ = d.readString() }  // fromName - bit 5
    let _ = d.readInt32()  // date - always present
    if ((flags & 4) != 0) { let _ = d.readInt32() }  // channelPost - bit 2
    if ((flags & 8) != 0) { let _ = d.readString() }  // postAuthor - bit 3
    if ((flags & 16) != 0) { let _ = PeerResponse.deserializeBoxed(d) }  // savedFromPeer - bit 4
    if ((flags & 16) != 0) { let _ = d.readInt32() }  // savedFromMsgId - bit 4
    if ((flags & 256) != 0) { let _ = PeerResponse.deserializeBoxed(d) }  // savedFromId - bit 8
    if ((flags & 512) != 0) { let _ = d.readString() }  // savedFromName - bit 9
    if ((flags & 1024) != 0) { let _ = d.readInt32() }  // savedDate - bit 10
    if ((flags & 64) != 0) { let _ = d.readString() }  // psaType - bit 6
}

// ==================== Phase T2: MessageAction Capture ====================

/**
 * Parse messageAction — if it's messageActionPhoneCall, capture call data into TLMessage.
 * For all other action types, fall back to skipMessageAction.
 */
func parseMessageActionCapture(d: TLDeserializer, msg: TLMessage): Unit {
    let constructor = d.readUInt32()
    
    // messageActionPhoneCall#80e11a7f flags:# call_id:long reason:flags.0?PhoneCallDiscardReason duration:flags.1?int
    if (constructor == 0x80e11a7f) {
        let flags = d.readInt32()
        msg.callId = d.readInt64()  // call_id
        if ((flags & 1) != 0) {
            msg.callReason = d.readUInt32()  // PhoneCallDiscardReason constructor
        }
        if ((flags & 2) != 0) {
            msg.callDuration = d.readInt32()  // duration in seconds
        }
        // Build human-readable message
        var callText = ""
        if (msg.isOutgoing) {
            callText = "Outgoing Call"
        } else {
            if (msg.callReason == 0x85e42301) {
                callText = "Missed Call"
            } else {
                callText = "Incoming Call"
            }
        }
        if (msg.callDuration > 0) {
            let mins = msg.callDuration / 60
            let secs = msg.callDuration % 60
            let secStr = if (secs < 10) { "0${secs}" } else { "${secs}" }
            callText = "${callText} (${mins}:${secStr})"
        }
        msg.message = callText
        msg.mediaType = "phone_call"
        return
    }
    
    // For all other action types, use the skip function (re-read constructor already consumed)
    skipMessageActionWithConstructor(constructor, d)
}

// ==================== MessageAction 跳过函数 ====================

func skipMessageAction(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    skipMessageActionWithConstructor(constructor, d)
}

func skipMessageActionWithConstructor(constructor: UInt32, d: TLDeserializer): Unit {
    // messageActionEmpty#b6aef7b0
    if (constructor == 0xb6aef7b0) { return }
    
    // messageActionChatCreate#bd47cbad title:string users:Vector<long>
    if (constructor == 0xbd47cbad) {
        let _ = d.readString()
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) { let _ = d.readInt64() }
        }
        return
    }
    
    // messageActionChatEditTitle#b5a1ce5a title:string
    if (constructor == 0xb5a1ce5a) { let _ = d.readString(); return }
    
    // messageActionChatEditPhoto#7fcb13a8 photo:Photo
    if (constructor == 0x7fcb13a8) { skipPhoto(d); return }
    
    // messageActionChatDeletePhoto#95e3fbef
    if (constructor == 0x95e3fbef) { return }
    
    // messageActionChatAddUser#15cefd00 users:Vector<long>
    if (constructor == 0x15cefd00) {
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) { let _ = d.readInt64() }
        }
        return
    }
    
    // messageActionChatDeleteUser#a43f30cc user_id:long
    if (constructor == 0xa43f30cc) { let _ = d.readInt64(); return }
    
    // messageActionChatJoinedByLink#031224c3 inviter_id:long
    if (constructor == 0x031224c3) { let _ = d.readInt64(); return }
    
    // messageActionChannelCreate#95d2ac92 title:string
    if (constructor == 0x95d2ac92) { let _ = d.readString(); return }
    
    // messageActionChatMigrateTo#e1037f92 channel_id:long
    if (constructor == 0xe1037f92) { let _ = d.readInt64(); return }
    
    // messageActionChannelMigrateFrom#ea3948e9 title:string chat_id:long
    if (constructor == 0xea3948e9) { let _ = d.readString(); let _ = d.readInt64(); return }
    
    // messageActionPinMessage#94bd38ed
    if (constructor == 0x94bd38ed) { return }
    
    // messageActionHistoryClear#98e0d697 (匹配 TelegramHarmony) / #9fbab604
    if (constructor == 0x98e0d697 || constructor == 0x9fbab604) { return }
    
    // messageActionGameScore#92a72876 game_id:long score:int
    if (constructor == 0x92a72876) { let _ = d.readInt64(); let _ = d.readInt32(); return }
    
    // messageActionPaymentSent#96163f56 flags:# currency:string total_amount:long invoice_slug:flags.0?string
    if (constructor == 0x96163f56 || constructor == 0x8f31b327) {
        let flags = d.readInt32()
        let _ = d.readString()   // currency
        let _ = d.readInt64()    // totalAmount
        if ((flags & 1) != 0) { let _ = d.readString() }  // invoiceSlug
        return
    }
    
    // messageActionPhoneCall#80e11a7f
    if (constructor == 0x80e11a7f) {
        let flags = d.readInt32()
        let _ = d.readInt64()  // call_id
        if ((flags & 1) != 0) { let _ = d.readUInt32() }  // reason (PhoneCallDiscardReason constructor)
        if ((flags & 2) != 0) { let _ = d.readInt32() }  // duration
        return
    }
    
    // messageActionScreenshotTaken#4792929b
    if (constructor == 0x4792929b) { return }
    
    // messageActionCustomAction#fae69f56 message:string
    if (constructor == 0xfae69f56) { let _ = d.readString(); return }
    
    // messageActionBotAllowed#c516d679 flags:# domain:flags.0?string app:flags.1?BotApp
    if (constructor == 0xc516d679) {
        let flags = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readString() }   // domain
        if ((flags & 2) != 0) { skipBotApp(d) }             // app
        return
    }
    
    // messageActionSecureValuesSent#d95c6154 / messageActionSecureValuesSentMe#1b287353
    if (constructor == 0xd95c6154 || constructor == 0x1b287353) {
        skipGenericVector(d)  // types:Vector<SecureValueType>
        return
    }
    
    // messageActionContactSignUp#f3f25f76
    if (constructor == 0xf3f25f76) { return }
    
    // messageActionGeoProximityReached#98e0e8c1
    if (constructor == 0x98e0e8c1) {
        let _ = PeerResponse.deserializeBoxed(d)  // fromId
        let _ = PeerResponse.deserializeBoxed(d)  // toId
        let _ = d.readInt32()  // distance
        return
    }
    
    // messageActionGroupCall#7a0d7f42 flags:# call:InputGroupCall duration:flags.0?int
    if (constructor == 0x7a0d7f42) {
        let flags = d.readInt32()
        let _ = d.readInt64()  // call id
        let _ = d.readInt64()  // call access_hash
        if ((flags & 1) != 0) { let _ = d.readInt32() }  // duration
        return
    }
    
    // messageActionInviteToGroupCall#502f92f7 call:InputGroupCall users:Vector<long>
    if (constructor == 0x502f92f7) {
        let _ = d.readInt64()  // call id
        let _ = d.readInt64()  // call access_hash
        skipInt64Vector(d)     // users
        return
    }
    
    // messageActionSetMessagesTTL#aa786345 — 匹配 TelegramHarmony (flags + period + optional autoSettingFrom)
    if (constructor == 0xaa786345) {
        let flags = d.readInt32()
        let _ = d.readInt32()  // period
        if ((flags & 1) != 0) { let _ = d.readInt64() }  // autoSettingFrom
        return
    }
    
    // messageActionGroupCallScheduled#b3a07661
    if (constructor == 0xb3a07661) {
        let _ = d.readInt64()  // call id
        let _ = d.readInt64()  // call access_hash
        let _ = d.readInt32()  // scheduleDate
        return
    }
    
    // messageActionSetChatTheme#47dd8079 emoticon:string
    if (constructor == 0x47dd8079) { let _ = d.readString(); return }
    
    // messageActionChatJoinedByRequest#ebbca3cb
    if (constructor == 0xebbca3cb) { return }
    
    // messageActionWebViewDataSentMe#3c134d7b / messageActionWebViewDataSent#b4c38cb5
    if (constructor == 0x3c134d7b || constructor == 0xb4c38cb5) {
        let _ = d.readString()  // text
        return
    }
    
    // messageActionGiftPremium#c83d6aec
    if (constructor == 0xc83d6aec) {
        let flags = d.readInt32()
        let _ = d.readString()  // currency
        let _ = d.readInt64()   // amount
        let _ = d.readInt32()   // months
        if ((flags & 1) != 0) { let _ = d.readString() }   // cryptoCurrency
        if ((flags & 1) != 0) { let _ = d.readInt64() }    // cryptoAmount
        return
    }
    
    // messageActionTopicCreate#0c0787d6 / #0d999256
    if (constructor == 0x0c0787d6 || constructor == 0x0d999256) {
        let flags = d.readInt32()
        let _ = d.readString()
        let _ = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readInt64() }
        return
    }
    
    // messageActionTopicEdit#c0944820
    if (constructor == 0xc0944820) {
        let flags = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readString() }
        if ((flags & 2) != 0) { let _ = d.readInt64() }
        if ((flags & 4) != 0) { let _ = d.readBool() }
        if ((flags & 8) != 0) { let _ = d.readBool() }
        return
    }
    
    // messageActionSuggestProfilePhoto#57de635e photo:Photo
    if (constructor == 0x57de635e) { skipPhoto(d); return }
    
    // messageActionRequestedPeer#31518e9b buttonId:int peers:Vector<Peer>
    if (constructor == 0x31518e9b) {
        let _ = d.readInt32()  // buttonId
        skipGenericVector(d)   // peers
        return
    }
    
    // messageActionSetChatWallPaper#e7e75f97 flags:# wallpaper:WallPaper
    if (constructor == 0xe7e75f97) {
        let _ = d.readInt32()  // flags
        skipWallPaper(d)
        return
    }
    
    // messageActionGiftCode#fe77345d
    if (constructor == 0xfe77345d) {
        let flags = d.readInt32()
        if ((flags & 2) != 0) { let _ = PeerResponse.deserializeBoxed(d) }  // boostPeer
        let _ = d.readInt32()  // months
        let _ = d.readString() // slug
        if ((flags & 4) != 0) { let _ = d.readString() }   // currency
        if ((flags & 4) != 0) { let _ = d.readInt64() }    // amount
        if ((flags & 8) != 0) { let _ = d.readString() }   // cryptoCurrency
        if ((flags & 8) != 0) { let _ = d.readInt64() }    // cryptoAmount
        return
    }
    
    // messageActionGiveawayLaunch#332ba9ed
    if (constructor == 0x332ba9ed) { return }
    
    // messageActionGiveawayResults#2a9fadc5 winners_count:int unclaimed_count:int
    if (constructor == 0x2a9fadc5) {
        let _ = d.readInt32()
        let _ = d.readInt32()
        return
    }
    
    // messageActionBoostApply#ccbbce30 boosts:int
    if (constructor == 0xccbbce30) { let _ = d.readInt32(); return }
    
    // messageActionRequestedPeerSentMe#93b31848 buttonId:int peers:Vector<RequestedPeer>
    if (constructor == 0x93b31848) {
        let _ = d.readInt32()  // buttonId
        skipGenericVector(d)   // peers
        return
    }
    
    // messageActionPaymentRefunded#45d5b021
    if (constructor == 0x45d5b021) {
        let flags = d.readInt32()
        let _ = PeerResponse.deserializeBoxed(d)  // peer
        let _ = d.readString()   // currency
        let _ = d.readInt64()    // totalAmount
        if ((flags & 1) != 0) { let _ = d.readBytes() }    // payload
        if ((flags & 2) != 0) { let _ = d.readString() }   // charge
        return
    }
    
    // messageActionGiftStars#d58a08c8
    if (constructor == 0xd58a08c8) {
        let flags = d.readInt32()
        let _ = d.readString()   // currency
        let _ = d.readInt64()    // amount
        let _ = d.readInt64()    // stars
        if ((flags & 1) != 0) { let _ = d.readString() }   // cryptoCurrency
        if ((flags & 1) != 0) { let _ = d.readInt64() }    // cryptoAmount
        if ((flags & 2) != 0) { let _ = d.readInt64() }    // transactionId
        return
    }
    
    // messageActionPrizeStars#1eebcf74
    if (constructor == 0x1eebcf74) {
        let _ = d.readInt32()     // flags
        let _ = d.readInt64()     // stars
        let _ = d.readString()    // transactionId
        let _ = PeerResponse.deserializeBoxed(d)  // boostPeer
        let _ = d.readInt32()     // giveawayMsgId
        return
    }
    
    // 其他未知的 action 类型 — 抛出异常以触发消息解析恢复
    Hilog.info(0, "CjTelegram", "[skipMessageAction] Unknown action constructor: ${constructor}")
    throw IllegalArgumentException("[skipMessageAction] Unknown action constructor: ${constructor}")
}

// ==================== Message 字段跳过函数 ====================

/**
 * 跳过 MessageMedia（所有常见类型）
 */
func skipMessageMedia(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    
    // messageMediaEmpty#3ded6320
    if (constructor == 0x3ded6320) { return }
    
    // messageMediaPhoto#695150d7
    if (constructor == 0x695150d7) {
        let flags = d.readInt32()
        if ((flags & 1) != 0) { skipPhoto(d) }
        if ((flags & 4) != 0) { let _ = d.readInt32() }
        return
    }
    
    // messageMediaGeo#56e0d474
    if (constructor == 0x56e0d474) {
        skipGeoPoint(d)
        return
    }
    
    // messageMediaContact#70322949
    if (constructor == 0x70322949) {
        let _ = d.readString()
        let _ = d.readString()
        let _ = d.readString()
        let _ = d.readString()
        let _ = d.readInt64()
        return
    }
    
    // messageMediaUnsupported#9f84f49e
    if (constructor == 0x9f84f49e) { return }
    
    // messageMediaDocument#52d8ccd9 (Layer 221 - 新构造器，严格匹配 TelegramHarmony)
    if (constructor == 0x52d8ccd9) {
        let flags = d.readInt32()
        if ((flags & 1) != 0) { skipDocument(d) }         // document - bit 0
        if ((flags & 32) != 0) { skipDocumentVector(d) }  // altDocuments - bit 5 (Vector<Document>)
        if ((flags & 512) != 0) { skipPhoto(d) }          // videoCover - bit 9
        if ((flags & 1024) != 0) { let _ = d.readInt32() } // videoTimestamp - bit 10
        if ((flags & 4) != 0) { let _ = d.readInt32() }   // ttlSeconds - bit 2
        return
    }
    
    // messageMediaDocument#4cf4d72d (old) / #dd570ee5 (old)
    if (constructor == 0x4cf4d72d || constructor == 0xdd570ee5) {
        let flags = d.readInt32()
        if ((flags & 4) != 0) { skipDocument(d) }   // document - bit 2
        if ((flags & 32) != 0) { skipDocument(d) }  // altDocument - bit 5
        if ((flags & 1) != 0) { let _ = d.readInt32() }  // ttlSeconds - bit 0
        return
    }
    
    // messageMediaWebPage#ddf10c3b / #a32dd600
    if (constructor == 0xddf10c3b || constructor == 0xa32dd600) {
        let _ = d.readInt32()
        skipWebPage(d)
        return
    }
    
    // messageMediaVenue#2ec0533f
    if (constructor == 0x2ec0533f) {
        skipGeoPoint(d)
        let _ = d.readString()
        let _ = d.readString()
        let _ = d.readString()
        let _ = d.readString()
        let _ = d.readString()
        return
    }
    
    // messageMediaGame#fdb19008
    if (constructor == 0xfdb19008) {
        skipGame(d)
        return
    }
    
    // messageMediaInvoice#f6a548d3
    if (constructor == 0xf6a548d3) {
        let flags = d.readInt32()
        let _ = d.readString()
        let _ = d.readString()
        if ((flags & 1) != 0) { skipWebDocument(d) }
        if ((flags & 4) != 0) { let _ = d.readInt32() }
        let _ = d.readString()
        let _ = d.readInt64()
        let _ = d.readString()
        if ((flags & 16) != 0) { skipExtendedMedia(d) }
        return
    }
    
    // messageMediaGeoLive#b940c666
    if (constructor == 0xb940c666) {
        let flags = d.readInt32()
        skipGeoPoint(d)
        if ((flags & 1) != 0) { let _ = d.readInt32() }
        let _ = d.readInt32()
        if ((flags & 2) != 0) { let _ = d.readInt32() }
        return
    }
    
    // messageMediaPoll#4bd6e798
    if (constructor == 0x4bd6e798) {
        skipPoll(d)
        skipPollResults(d)
        return
    }
    
    // messageMediaDice#08cbec07 (Layer 221 新构造器)
    if (constructor == 0x08cbec07) {
        let flags = d.readInt32()
        let _ = d.readInt32()   // value
        let _ = d.readString()  // emoticon
        if ((flags & 1) != 0) { skipEmojiGameOutcome(d) }  // gameOutcome - bit 0
        return
    }
    
    // messageMediaDice#3f7ee58b (old)
    if (constructor == 0x3f7ee58b) {
        let _ = d.readInt32()
        let _ = d.readString()
        return
    }
    
    // messageMediaStory#68cb6283 / #c6b68300
    if (constructor == 0x68cb6283 || constructor == 0xc6b68300) {
        let flags = d.readInt32()
        let _ = PeerResponse.deserializeBoxed(d)
        let _ = d.readInt32()
        if ((flags & 1) != 0) { skipStoryItem(d) }
        return
    }
    
    // messageMediaGiveaway#aa073beb (Layer 221) / #daad85b0 (old)
    if (constructor == 0xaa073beb || constructor == 0xdaad85b0) {
        let flags = d.readInt32()
        skipInt64Vector(d)  // channels
        if ((flags & 2) != 0) { skipStringVector(d) }  // countriesIso2 - bit 1
        if ((flags & 8) != 0) { let _ = d.readString() }  // prizeDescription - bit 3
        let _ = d.readInt32()  // quantity
        if ((flags & 16) != 0) { let _ = d.readInt32() }  // months - bit 4
        if ((flags & 32) != 0) { let _ = d.readInt64() }  // stars - bit 5
        let _ = d.readInt32()  // untilDate
        return
    }
    
    // messageMediaPaidMedia#a8852491
    if (constructor == 0xa8852491) {
        let _ = d.readInt64()  // starsAmount
        skipExtendedMediaVector(d)  // extendedMedia
        return
    }
    
    // 其他未知的 media 类型 — 抛出异常以触发消息解析恢复
    Hilog.info(0, "CjTelegram", "[skipMessageMedia] Unknown media constructor: ${constructor}")
    throw IllegalArgumentException("[skipMessageMedia] Unknown media constructor: ${constructor}")
}

// Helper: skip Vector<Document>
func skipDocumentVector(d: TLDeserializer): Unit {
    let vecConst = d.readUInt32()
    if (vecConst == TLConstructors.VECTOR) {
        let count = d.readInt32()
        for (_i in 0..Int64(count)) {
            skipDocument(d)
        }
    }
}

// Helper: skip Vector<Int64>
func skipInt64Vector(d: TLDeserializer): Unit {
    let vecConst = d.readUInt32()
    if (vecConst == TLConstructors.VECTOR) {
        let count = d.readInt32()
        for (_i in 0..Int64(count)) {
            let _ = d.readInt64()
        }
    }
}

// Helper: skip Vector<String>
func skipStringVector(d: TLDeserializer): Unit {
    let vecConst = d.readUInt32()
    if (vecConst == TLConstructors.VECTOR) {
        let count = d.readInt32()
        for (_i in 0..Int64(count)) {
            let _ = d.readString()
        }
    }
}

// Helper: skip Vector<MessageExtendedMedia>
func skipExtendedMediaVector(d: TLDeserializer): Unit {
    let vecConst = d.readUInt32()
    if (vecConst == TLConstructors.VECTOR) {
        let count = d.readInt32()
        for (_i in 0..Int64(count)) {
            skipExtendedMedia(d)
        }
    }
}

// skipEmojiGameOutcome (Layer 221)
func skipEmojiGameOutcome(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    // emojiGameOutcome has simple fields
    let _ = d.readInt32()   // flags/data
}

// skipForumTopic - 匹配 TelegramHarmony
func skipForumTopic(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    // forumTopicDeleted (0x023f109b)
    if (constructor == 0x023f109b) {
        let _ = d.readInt32() // id
        return
    }
    // forumTopic (0x71701da9)
    if (constructor == 0x71701da9) {
        let flags = d.readInt32()
        let _ = d.readInt32() // id
        let _ = d.readInt32() // date
        let _ = d.readString() // title
        let _ = d.readInt32() // icon_color
        if ((flags & 1) != 0) { let _ = d.readInt64() } // icon_emoji_id
        let _ = d.readInt32() // top_message
        let _ = d.readInt32() // read_inbox_max_id
        let _ = d.readInt32() // read_outbox_max_id
        let _ = d.readInt32() // unread_count
        let _ = d.readInt32() // unread_mentions_count
        let _ = d.readInt32() // unread_reactions_count
        let _ = PeerResponse.deserializeBoxed(d) // from_id
        skipPeerNotifySettings(d) // notify_settings
        if ((flags & 16) != 0) { skipDraftMessage(d) } // draft
    }
}

// skipSuggestedPost (Layer 221, matches TelegramHarmony)
func skipSuggestedPost(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    if ((flags & 1) != 0) { let _ = d.readInt32() }  // scheduledDate
    if ((flags & 2) != 0) { let _ = PeerResponse.deserializeBoxed(d) }  // sendAsPeerId
}

// skipBotApp - 匹配 TelegramHarmony
func skipBotApp(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x5da674b7) { return }  // botAppNotModified
    // botApp
    let flags = d.readInt32()
    let _ = d.readInt64()   // id
    let _ = d.readInt64()   // accessHash
    let _ = d.readString()  // shortName
    let _ = d.readString()  // title
    let _ = d.readString()  // description
    skipPhoto(d)            // photo
    if ((flags & 1) != 0) { skipDocument(d) }  // document
    let _ = d.readInt64()   // hash
}

// skipSearchPostsFlood - 匹配 TelegramHarmony
func skipSearchPostsFlood(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x6e0b4774) {
        // searchPostsFlood#6e0b4774 flood_wait_seconds:int
        let _ = d.readInt32()
    }
    // 其他构造器无字段
}

/**
 * 跳过 Photo
 */
func skipPhoto(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x2331b22d) {
        // photoEmpty
        let _ = d.readInt64()  // id
        return
    }
    // photo#fb197a65
    let flags = d.readInt32()
    let _ = d.readInt64()  // id
    let _ = d.readInt64()  // access_hash
    let _ = d.readBytes()  // file_reference
    let _ = d.readInt32()  // date
    // sizes: Vector<PhotoSize>
    let vecConst = d.readUInt32()
    if (vecConst == TLConstructors.VECTOR) {
        let count = d.readInt32()
        for (_i in 0..Int64(count)) {
            skipPhotoSize(d)
        }
    }
    // video_sizes: flags.1?Vector<VideoSize>
    if ((flags & 2) != 0) {
        let vecConst2 = d.readUInt32()
        if (vecConst2 == TLConstructors.VECTOR) {
            let count2 = d.readInt32()
            for (_i in 0..Int64(count2)) {
                skipVideoSize(d)
            }
        }
    }
    let _ = d.readInt32()  // dc_id
}

/**
 * 跳过 PhotoSize — 严格匹配 TelegramHarmony TLDialogs.ets skipPhotoSize
 * 
 * 支持的构造器（Layer 214）：
 *   photoSizeEmpty#0e17e23c type:string
 *   photoSize#75c78e60 type:string w:int h:int size:int
 *   photoCachedSize#021e1ad6 type:string w:int h:int bytes:bytes
 *   photoStrippedSize#e0b0bc2e type:string bytes:bytes
 *   photoSizeProgressive#fa3efb95 type:string w:int h:int sizes:Vector<int>
 *   photoPathSize#d8214d41 type:string bytes:bytes
 *   photoPathSize#6f8bf5a0 (旧版) type:string bytes:bytes
 */
func skipPhotoSize(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x0e17e23c) {
        // photoSizeEmpty#0e17e23c type:string
        let _ = d.readString()  // type
        return
    }
    if (constructor == 0x75c78e60) {
        // photoSize#75c78e60 type:string w:int h:int size:int
        let _ = d.readString()  // type
        let _ = d.readInt32()  // w
        let _ = d.readInt32()  // h
        let _ = d.readInt32()  // size
        return
    }
    if (constructor == 0x021e1ad6) {
        // photoCachedSize#021e1ad6 type:string w:int h:int bytes:bytes
        let _ = d.readString()  // type
        let _ = d.readInt32()  // w
        let _ = d.readInt32()  // h
        let _ = d.readBytes()  // bytes
        return
    }
    if (constructor == 0xe0b0bc2e) {
        // photoStrippedSize#e0b0bc2e type:string bytes:bytes
        let _ = d.readString()  // type
        let _ = d.readBytes()  // bytes
        return
    }
    if (constructor == 0xfa3efb95) {
        // photoSizeProgressive#fa3efb95 type:string w:int h:int sizes:Vector<int>
        let _ = d.readString()  // type
        let _ = d.readInt32()  // w
        let _ = d.readInt32()  // h
        // sizes: Vector<int>
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                let _ = d.readInt32()
            }
        }
        return
    }
    if (constructor == 0xd8214d41 || constructor == 0x6f8bf5a0) {
        // photoPathSize#d8214d41 type:string bytes:bytes (Layer 214)
        // photoPathSize#6f8bf5a0 type:string bytes:bytes (旧版)
        let _ = d.readString()  // type
        let _ = d.readBytes()  // bytes
        return
    }
    Hilog.info(0, "CjTelegram", "[skipPhotoSize] Unknown constructor: ${constructor}")
}

/**
 * Phase Q7: 解析 PhotoSize 并捕获尺寸/大小信息
 * 
 * 返回 (width, height, fileSize, isStripped, strippedBytes)
 * 用于选择最大分辨率的 PhotoSize 以及提取 stripped thumb 数据
 * 
 * 与 skipPhotoSize 结构相同，但不丢弃数据。
 */
func parsePhotoSizeCapture(d: TLDeserializer): (Int32, Int32, Int32, Bool, Array<Byte>) {
    let constructor = d.readUInt32()
    if (constructor == 0x0e17e23c) {
        // photoSizeEmpty#0e17e23c type:string
        let _ = d.readString()
        return (0, 0, 0, false, Array<Byte>(0, repeat: 0))
    }
    if (constructor == 0x75c78e60) {
        // photoSize#75c78e60 type:string w:int h:int size:int
        let _ = d.readString()
        let w = d.readInt32()
        let h = d.readInt32()
        let sz = d.readInt32()
        return (w, h, sz, false, Array<Byte>(0, repeat: 0))
    }
    if (constructor == 0x021e1ad6) {
        // photoCachedSize#021e1ad6 type:string w:int h:int bytes:bytes
        let _ = d.readString()
        let w = d.readInt32()
        let h = d.readInt32()
        let _ = d.readBytes()
        return (w, h, 0, false, Array<Byte>(0, repeat: 0))
    }
    if (constructor == 0xe0b0bc2e) {
        // photoStrippedSize#e0b0bc2e type:string bytes:bytes
        // 这是即时模糊预览数据（JPEG 头 + 极低分辨率像素）
        let _ = d.readString()
        let thumbBytes = d.readBytes()
        return (0, 0, 0, true, thumbBytes)
    }
    if (constructor == 0xfa3efb95) {
        // photoSizeProgressive#fa3efb95 type:string w:int h:int sizes:Vector<int>
        let _ = d.readString()
        let w = d.readInt32()
        let h = d.readInt32()
        let vecConst = d.readUInt32()
        var maxSize: Int32 = 0
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                let s = d.readInt32()
                if (s > maxSize) { maxSize = s }
            }
        }
        return (w, h, maxSize, false, Array<Byte>(0, repeat: 0))
    }
    if (constructor == 0xd8214d41 || constructor == 0x6f8bf5a0) {
        // photoPathSize type:string bytes:bytes
        let _ = d.readString()
        let _ = d.readBytes()
        return (0, 0, 0, false, Array<Byte>(0, repeat: 0))
    }
    Hilog.info(0, "CjTelegram", "[parsePhotoSizeCapture] Unknown constructor: ${constructor}")
    return (0, 0, 0, false, Array<Byte>(0, repeat: 0))
}

/**
 * 跳过 VideoSize — 严格匹配 TelegramHarmony TLDialogs.ets skipVideoSize
 * 
 * 支持的构造器（Layer 214）：
 *   videoSize#de33b094 flags:# type:string w:int h:int size:int video_start_ts:flags.0?double
 *   videoSize#7be31cfd (旧版) 同上
 *   videoSizeStickerMarkup#0da082fe stickerset:InputStickerSet sticker_id:long background_colors:Vector<int>
 *   videoSizeEmojiMarkup#f85c413c emoji_id:long background_colors:Vector<int>
 */
func skipVideoSize(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0xde33b094 || constructor == 0x7be31cfd) {
        // videoSize#de33b094 (Layer 214) / videoSize#7be31cfd (旧版)
        // flags:# type:string w:int h:int size:int video_start_ts:flags.0?double
        let flags = d.readInt32()
        let _ = d.readString()  // type
        let _ = d.readInt32()  // w
        let _ = d.readInt32()  // h
        let _ = d.readInt32()  // size
        if ((flags & 1) != 0) { let _ = d.readDouble() }  // video_start_ts
        return
    }
    if (constructor == 0xf85c413c) {
        // videoSizeEmojiMarkup#f85c413c emoji_id:long background_colors:Vector<int>
        let _ = d.readInt64()  // emoji_id
        // background_colors: Vector<int>
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                let _ = d.readInt32()
            }
        }
        return
    }
    if (constructor == 0x0da082fe) {
        // videoSizeStickerMarkup#0da082fe stickerset:InputStickerSet sticker_id:long background_colors:Vector<int>
        skipInputStickerSet(d)  // stickerset (boxed InputStickerSet)
        let _ = d.readInt64()  // sticker_id
        // background_colors: Vector<int>
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                let _ = d.readInt32()
            }
        }
        return
    }
    // 未知构造器 — 按旧格式 videoSize 尝试解析（匹配 TelegramHarmony 的 default 分支）
    Hilog.info(0, "CjTelegram", "[skipVideoSize] Unknown constructor: ${constructor}, attempting fallback parse")
    let flags = d.readInt32()
    let _ = d.readString()  // type
    let _ = d.readInt32()  // w
    let _ = d.readInt32()  // h
    let _ = d.readInt32()  // size
    if ((flags & 1) != 0) { let _ = d.readDouble() }  // video_start_ts
}

func skipInputStickerSet(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0xffb62b95) { return }  // inputStickerSetEmpty
    if (constructor == 0x9de7a269) {
        let _ = d.readInt64()  // id
        let _ = d.readInt64()  // access_hash
        return
    }
    if (constructor == 0x861cc8a0) {
        let _ = d.readString()  // short_name
        return
    }
}

/**
 * 跳过 GeoPoint
 */
func skipGeoPoint(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x1117dd5f) { return }  // geoPointEmpty
    // geoPoint - 严格匹配 TelegramHarmony
    let flags = d.readInt32()
    let _ = d.readDouble()  // long
    let _ = d.readDouble()  // lat
    let _ = d.readInt64()   // accessHash (CRITICAL - 之前缺失!)
    if ((flags & 1) != 0) { let _ = d.readInt32() }  // accuracy_radius
}

/**
 * 跳过 Document
 */
func skipDocument(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x36f8c871) {
        // documentEmpty
        let _ = d.readInt64()  // id
        return
    }
    // document#8fd4c4d8
    let flags = d.readInt32()
    let _ = d.readInt64()  // id
    let _ = d.readInt64()  // access_hash
    let _ = d.readBytes()  // file_reference
    let _ = d.readInt32()  // date
    let _ = d.readString()  // mime_type
    let _ = d.readInt64()  // size (Layer 214: long)
    // thumbs: flags.0?Vector<PhotoSize>
    if ((flags & 1) != 0) {
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                skipPhotoSize(d)
            }
        }
    }
    // video_thumbs: flags.1?Vector<VideoSize>
    if ((flags & 2) != 0) {
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                skipVideoSize(d)
            }
        }
    }
    let _ = d.readInt32()  // dc_id
    // attributes: Vector<DocumentAttribute>
    let vecConst2 = d.readUInt32()
    if (vecConst2 == TLConstructors.VECTOR) {
        let count2 = d.readInt32()
        for (_i in 0..Int64(count2)) {
            skipDocumentAttribute(d)
        }
    }
}

func skipDocumentAttribute(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    
    if (constructor == 0x6c37c15c) {
        // documentAttributeImageSize w:int h:int
        let _ = d.readInt32()
        let _ = d.readInt32()
        return
    }
    if (constructor == 0x11b58939) {
        // documentAttributeAnimated
        return
    }
    if (constructor == 0x6319d612) {
        // documentAttributeSticker flags:# mask:flags.1?true alt:string stickerset:InputStickerSet mask_coords:flags.0?MaskCoords
        let flags = d.readInt32()
        let _ = d.readString()  // alt
        skipInputStickerSet(d)  // stickerset
        if ((flags & 1) != 0) {
            // MaskCoords: n:int x:double y:double zoom:double
            let _ = d.readInt32()
            let _ = d.readDouble()
            let _ = d.readDouble()
            let _ = d.readDouble()
        }
        return
    }
    if (constructor == 0x43C57C48 || constructor == 0xd38ff1c2) {
        // documentAttributeVideo (0x43C57C48 = Layer 190+, 0xd38ff1c2 = 中间版本)
        // 严格匹配 TelegramHarmony: flags:# duration:double w:int h:int 
        // preload_prefix_size:flags.2?int video_start_ts:flags.4?double video_codec:flags.5?string
        let flags = d.readInt32()
        let _ = d.readDouble()  // duration
        let _ = d.readInt32()   // w
        let _ = d.readInt32()   // h
        if ((flags & 4) != 0) { let _ = d.readInt32() }    // preload_prefix_size - bit 2
        if ((flags & 16) != 0) { let _ = d.readDouble() }  // video_start_ts - bit 4
        if ((flags & 32) != 0) { let _ = d.readString() }  // video_codec - bit 5 (仅 0x43C57C48)
        return
    }
    if (constructor == 0xef02ce6) {
        // documentAttributeVideo (旧版) — duration 是 int 而不是 double
        let flags = d.readInt32()
        let _ = d.readInt32()   // duration (int)
        let _ = d.readInt32()   // w
        let _ = d.readInt32()   // h
        return
    }
    if (constructor == 0x9852f9c6) {
        // documentAttributeAudio flags:# voice:flags.10?true duration:int title:flags.0?string performer:flags.1?string waveform:flags.2?bytes
        let flags = d.readInt32()
        let _ = d.readInt32()  // duration
        if ((flags & 1) != 0) { let _ = d.readString() }  // title
        if ((flags & 2) != 0) { let _ = d.readString() }  // performer
        if ((flags & 4) != 0) { let _ = d.readBytes() }   // waveform
        return
    }
    if (constructor == 0x15590068) {
        // documentAttributeFilename file_name:string
        let _ = d.readString()
        return
    }
    if (constructor == 0x9801d2f7) {
        // documentAttributeHasStickers
        return
    }
    if (constructor == 0xfd149899) {
        // documentAttributeCustomEmoji flags:# free:flags.0?true text_color:flags.1?true alt:string stickerset:InputStickerSet
        let _ = d.readInt32()  // flags
        let _ = d.readString()  // alt
        skipInputStickerSet(d)
        return
    }
    // 未知的 DocumentAttribute 类型 — 无法安全跳过，抛出异常触发恢复
    Hilog.info(0, "CjTelegram", "[skipDocumentAttribute] Unknown constructor: ${constructor}")
    throw IllegalArgumentException("[skipDocumentAttribute] Unknown constructor: ${constructor}")
}

/**
 * Phase Q5: 解析 WebPage 并捕获预览数据到 TLMessage
 * 
 * webPage#e89c45b2 flags:# id:long url:string display_url:string hash:int
 *   type:flags.0?string site_name:flags.1?string title:flags.2?string
 *   description:flags.3?string photo:flags.4?Photo ...
 */
func parseWebPageCapture(d: TLDeserializer, m: TLMessage): Unit {
    let constructor = d.readUInt32()

    if (constructor == 0xeb1477e8) {
        // webPageEmpty
        let flags = d.readInt32()
        let _ = d.readInt64()  // id
        if ((flags & 1) != 0) { m.webPageUrl = d.readString() }
        return
    }
    if (constructor == 0xc586da1c) {
        // webPagePending
        let flags = d.readInt32()
        let _ = d.readInt64()  // id
        if ((flags & 1) != 0) { m.webPageUrl = d.readString() }
        let _ = d.readInt32()  // date
        return
    }
    if (constructor == 0xe89c45b2) {
        // webPage — 捕获 url, site_name, title, description
        let flags = d.readInt32()
        let _ = d.readInt64()  // id
        m.webPageUrl = d.readString()  // url
        let _ = d.readString()  // display_url
        let _ = d.readInt32()  // hash
        if ((flags & 1) != 0) { let _ = d.readString() }  // type
        if ((flags & 2) != 0) { m.webPageSiteName = d.readString() }  // site_name
        if ((flags & 4) != 0) { m.webPageTitle = d.readString() }  // title
        if ((flags & 8) != 0) { m.webPageDescription = d.readString() }  // description
        if ((flags & 16) != 0) {
            // P7B-1: 解析 webPage.photo 并捕获缩略图元数据
            let photoConstructor = d.readUInt32()
            if (photoConstructor == 0x2331b22d) {
                // photoEmpty
                let _ = d.readInt64()
            } else {
                // photo#fb197a65
                let photoFlags = d.readInt32()
                let photoId = d.readInt64()
                let accessHash = d.readInt64()
                let fileRef = d.readBytes()
                let _ = d.readInt32() // date
                // sizes: Vector<PhotoSize> — skip all sizes
                let vecConstP = d.readUInt32()
                if (vecConstP == TLConstructors.VECTOR) {
                    let countP = d.readInt32()
                    for (_i in 0..Int64(countP)) { skipPhotoSize(d) }
                }
                // video_sizes: flags.1?Vector<VideoSize>
                if ((photoFlags & 2) != 0) {
                    let vecConstV = d.readUInt32()
                    if (vecConstV == TLConstructors.VECTOR) {
                        let countV = d.readInt32()
                        for (_i in 0..Int64(countV)) { skipVideoSize(d) }
                    }
                }
                let dcId = d.readInt32()
                m.webPagePhotoId = photoId
                m.webPagePhotoAccessHash = accessHash
                m.webPagePhotoFileReference = fileRef
                m.webPagePhotoDcId = dcId
                Hilog.info(0, "CjTelegram", "[parseWebPage] Photo captured: id=${photoId}, dc=${dcId}")
            }
        }
        if ((flags & 32) != 0) { let _ = d.readString() }  // embed_url
        if ((flags & 32) != 0) { let _ = d.readString() }  // embed_type
        if ((flags & 64) != 0) { let _ = d.readInt32() }  // embed_width
        if ((flags & 64) != 0) { let _ = d.readInt32() }  // embed_height
        if ((flags & 128) != 0) { let _ = d.readInt32() }  // duration
        if ((flags & 256) != 0) { let _ = d.readString() }  // author
        if ((flags & 512) != 0) { skipDocument(d) }  // document
        if ((flags & 1024) != 0) { skipPage(d) }  // cached_page
        if ((flags & 4096) != 0) {
            let vecConst = d.readUInt32()
            if (vecConst == TLConstructors.VECTOR) {
                let count = d.readInt32()
                for (_i in 0..Int64(count)) { skipWebPageAttribute(d) }
            }
        }
        Hilog.info(0, "CjTelegram", "[parseWebPage] Captured: site=${m.webPageSiteName}, title=${m.webPageTitle}")
        return
    }
    if (constructor == 0x7311ca11) {
        // webPageNotModified
        let flags = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readInt32() }
        return
    }
}

/**
 * 跳过 WebPage - 简化版
 */
func skipWebPage(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0xeb1477e8) {
        // webPageEmpty
        let flags = d.readInt32()
        let _ = d.readInt64()  // id
        if ((flags & 1) != 0) { let _ = d.readString() }  // url
        return
    }
    if (constructor == 0xc586da1c) {
        // webPagePending
        let flags = d.readInt32()
        let _ = d.readInt64()  // id
        if ((flags & 1) != 0) { let _ = d.readString() }  // url
        let _ = d.readInt32()  // date
        return
    }
    if (constructor == 0xe89c45b2) {
        // webPage - very complex, try to skip essential fields
        let flags = d.readInt32()
        let _ = d.readInt64()  // id
        let _ = d.readString()  // url
        let _ = d.readString()  // display_url
        let _ = d.readInt32()  // hash
        if ((flags & 1) != 0) { let _ = d.readString() }  // type
        if ((flags & 2) != 0) { let _ = d.readString() }  // site_name
        if ((flags & 4) != 0) { let _ = d.readString() }  // title
        if ((flags & 8) != 0) { let _ = d.readString() }  // description
        if ((flags & 16) != 0) { skipPhoto(d) }  // photo
        if ((flags & 32) != 0) { let _ = d.readString() }  // embed_url
        if ((flags & 32) != 0) { let _ = d.readString() }  // embed_type
        if ((flags & 64) != 0) { let _ = d.readInt32() }  // embed_width
        if ((flags & 64) != 0) { let _ = d.readInt32() }  // embed_height
        if ((flags & 128) != 0) { let _ = d.readInt32() }  // duration
        if ((flags & 256) != 0) { let _ = d.readString() }  // author
        if ((flags & 512) != 0) { skipDocument(d) }  // document
        if ((flags & 1024) != 0) {
            // cached_page: Page
            skipPage(d)
        }
        if ((flags & 4096) != 0) {
            // attributes: Vector<WebPageAttribute>
            let vecConst = d.readUInt32()
            if (vecConst == TLConstructors.VECTOR) {
                let count = d.readInt32()
                for (_i in 0..Int64(count)) {
                    skipWebPageAttribute(d)
                }
            }
        }
        return
    }
    if (constructor == 0x7311ca11) {
        // webPageNotModified flags:# cached_page_views:flags.0?int
        let flags = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readInt32() }
        return
    }
}

/**
 * 跳过 Page - 非常复杂的类型，简化处理
 */
func skipPage(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    let _ = d.readString()  // url
    // blocks: Vector<PageBlock> - very complex, just skip by reading vector
    skipGenericVector(d)
    // photos: Vector<Photo>
    let vecConst = d.readUInt32()
    if (vecConst == TLConstructors.VECTOR) {
        let count = d.readInt32()
        for (_i in 0..Int64(count)) {
            skipPhoto(d)
        }
    }
    // documents: Vector<Document>
    let vecConst2 = d.readUInt32()
    if (vecConst2 == TLConstructors.VECTOR) {
        let count2 = d.readInt32()
        for (_i in 0..Int64(count2)) {
            skipDocument(d)
        }
    }
    if ((flags & 8) != 0) { let _ = d.readInt32() }  // views
}

/**
 * 跳过一个泛型 Vector，每个元素当作 boxed object 尝试跳过
 */
func skipGenericVector(d: TLDeserializer): Unit {
    let vecConst = d.readUInt32()
    if (vecConst == TLConstructors.VECTOR) {
        let count = d.readInt32()
        for (_i in 0..Int64(count)) {
            skipBoxedObject(d)
        }
    }
}

func skipWebPageAttribute(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    // WebPageAttributeTheme/Story - just try to read basic fields
    if (constructor == 0x54b56617) {
        // webPageAttributeTheme
        let flags = d.readInt32()
        if ((flags & 1) != 0) {
            let vecConst = d.readUInt32()
            if (vecConst == TLConstructors.VECTOR) {
                let count = d.readInt32()
                for (_i in 0..Int64(count)) {
                    skipDocument(d)
                }
            }
        }
        if ((flags & 2) != 0) { skipThemeSettings(d) }
        return
    }
    if (constructor == 0x2e94c3e7) {
        // webPageAttributeStory
        let flags = d.readInt32()
        let _ = PeerResponse.deserializeBoxed(d)  // peer
        let _ = d.readInt32()  // id
        if ((flags & 1) != 0) { skipStoryItem(d) }
        return
    }
}

func skipThemeSettings(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    let _ = d.readString()  // base_theme constructor
    let _ = d.readInt32()  // accent_color
    if ((flags & 8) != 0) { let _ = d.readInt32() }  // outbox_accent_color
    if ((flags & 1) != 0) {
        // message_colors: Vector<int>
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                let _ = d.readInt32()
            }
        }
    }
    if ((flags & 2) != 0) { skipWallPaper(d) }
}

func skipWallPaper(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0xe0804116) {
        // wallPaperNoFile
        let flags = d.readInt32()
        let _ = d.readInt64()  // id
        if ((flags & 4) != 0) { skipWallPaperSettings(d) }
        return
    }
    // wallPaper
    let _ = d.readInt64()  // id
    let flags = d.readInt32()
    let _ = d.readInt64()  // access_hash
    let _ = d.readString()  // slug
    skipDocument(d)  // document
    if ((flags & 4) != 0) { skipWallPaperSettings(d) }
}

func skipWallPaperSettings(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    if ((flags & 1) != 0) { let _ = d.readInt32() }  // background_color
    if ((flags & 16) != 0) { let _ = d.readInt32() }  // second_background_color
    if ((flags & 32) != 0) { let _ = d.readInt32() }  // third_background_color
    if ((flags & 64) != 0) { let _ = d.readInt32() }  // fourth_background_color
    if ((flags & 8) != 0) { let _ = d.readInt32() }  // intensity
    if ((flags & 16) != 0) { let _ = d.readInt32() }  // rotation
    if ((flags & 128) != 0) { let _ = d.readString() }  // emoticon
}

func skipGame(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    let _ = d.readInt64()  // id
    let _ = d.readInt64()  // access_hash
    let _ = d.readString()  // short_name
    let _ = d.readString()  // title
    let _ = d.readString()  // description
    skipPhoto(d)  // photo
    if ((flags & 1) != 0) { skipDocument(d) }  // document
}

func skipWebDocument(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x1c570ed1) {
        // webDocument
        let _ = d.readString()  // url
        let _ = d.readInt64()   // access_hash
        let _ = d.readInt32()   // size
        let _ = d.readString()  // mime_type
        // attributes: Vector<DocumentAttribute>
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                skipDocumentAttribute(d)
            }
        }
        return
    }
    if (constructor == 0xf9c8bcc6) {
        // webDocumentNoProxy
        let _ = d.readString()  // url
        let _ = d.readInt32()   // size
        let _ = d.readString()  // mime_type
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                skipDocumentAttribute(d)
            }
        }
        return
    }
}

func skipExtendedMedia(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0xad628cc8) {
        // messageExtendedMediaPreview
        let flags = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readInt32() }  // w
        if ((flags & 1) != 0) { let _ = d.readInt32() }  // h
        if ((flags & 2) != 0) { skipPhotoSize(d) }  // thumb
        if ((flags & 4) != 0) { let _ = d.readInt32() }  // video_duration
        return
    }
    if (constructor == 0xee479c64) {
        // messageExtendedMedia (contains a MessageMedia)
        skipMessageMedia(d)
        return
    }
}

/**
 * Phase Q8: 解析 Poll 对象并捕获数据到 TLMessage
 * 
 * poll#58747571 flags:# id:long closed:flags.0?true public_voters:flags.1?true 
 * multiple_choice:flags.2?true quiz:flags.3?true 
 * question:TextWithEntities answers:Vector<PollAnswer> 
 * close_period:flags.4?int close_date:flags.5?int = Poll;
 */
func parsePollCapture(d: TLDeserializer, msg: TLMessage): Unit {
    let _ = d.readUInt32()  // constructor (poll#58747571)
    msg.pollId = d.readInt64()
    let flags = d.readInt32()
    
    msg.pollClosed = (flags & 1) != 0
    msg.pollMultipleChoice = (flags & 4) != 0
    msg.pollQuiz = (flags & 8) != 0
    
    // question: TextWithEntities (Layer 214)
    let _ = d.readUInt32()  // TextWithEntities constructor
    msg.pollQuestion = d.readString()
    skipMessageEntitiesVector(d)  // entities
    
    // answers: Vector<PollAnswer>
    let vecConst = d.readUInt32()
    if (vecConst == TLConstructors.VECTOR) {
        let count = d.readInt32()
        for (_i in 0..Int64(count)) {
            let opt = TLPollOption()
            let _ = d.readUInt32()  // PollAnswer constructor
            // text: TextWithEntities
            let _ = d.readUInt32()  // TextWithEntities constructor
            opt.text = d.readString()
            skipMessageEntitiesVector(d)  // entities
            opt.optionBytes = d.readBytes()
            msg.pollOptions.add(opt)
        }
    }
    
    if ((flags & 16) != 0) { let _ = d.readInt32() }  // close_period
    if ((flags & 32) != 0) { let _ = d.readInt32() }  // close_date
}

/**
 * Phase Q8: 解析 PollResults 对象并捕获数据到 TLMessage
 * 
 * pollResults#7adf2420 flags:# min:flags.0?true results:flags.1?Vector<PollAnswerVoters> 
 * total_voters:flags.2?int recent_voters:flags.3?Vector<Peer> 
 * solution:flags.4?string solution_entities:flags.4?Vector<MessageEntity> = PollResults;
 */
func parsePollResultsCapture(d: TLDeserializer, msg: TLMessage): Unit {
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    
    // results: Vector<PollAnswerVoters> (flags.1)
    if ((flags & 2) != 0) {
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                // pollAnswerVoters#3b6ddad2 flags:# chosen:flags.0?true correct:flags.1?true option:bytes voters:int
                let _ = d.readUInt32()  // constructor
                let f = d.readInt32()
                let chosen = (f & 1) != 0
                let correct = (f & 2) != 0
                let optBytes = d.readBytes()  // option: bytes
                let voters = d.readInt32()
                
                // 将结果直接匹配到对应的 pollOption
                for (opt in msg.pollOptions) {
                    if (optionBytesMatch(opt.optionBytes, optBytes)) {
                        opt.voters = voters
                        opt.chosen = chosen
                        opt.correct = correct
                        break
                    }
                }
            }
        }
    }
    
    // totalVoters (flags.2)
    if ((flags & 4) != 0) {
        msg.pollTotalVoters = d.readInt32()
    }
    
    // recentVoters (flags.3)
    if ((flags & 8) != 0) {
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                let _ = PeerResponse.deserializeBoxed(d)
            }
        }
    }
    
    // solution (flags.4)
    if ((flags & 16) != 0) {
        msg.pollSolution = d.readString()
    }
    // solution_entities (flags.4)
    if ((flags & 16) != 0) {
        skipMessageEntitiesVector(d)
    }
}

/**
 * Phase Q8: 比较 option bytes 是否相同
 */
func optionBytesMatch(a: Array<Byte>, b: Array<Byte>): Bool {
    if (a.size != b.size) { return false }
    for (i in 0..Int64(a.size)) {
        if (a[i] != b[i]) { return false }
    }
    return true
}

/**
 * Phase Q8: 合并投票结果（占位函数 — 实际合并已在 parsePollResultsCapture 内完成）
 */
func mergePollResults(msg: TLMessage): Unit {
    // 结果已在 parsePollResultsCapture 中直接写入 pollOptions
    // 此函数保留供未来扩展（如计算百分比等）
    Hilog.info(0, "CjTelegram", "[parsePoll] Question: ${msg.pollQuestion}, options: ${msg.pollOptions.size}, totalVoters: ${msg.pollTotalVoters}")
}

func skipPoll(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    let _ = d.readInt64()   // id
    let flags = d.readInt32()
    // question: TextWithEntities (Layer 214)
    let _ = d.readUInt32()  // TextWithEntities constructor
    let _ = d.readString()  // text
    skipMessageEntitiesVector(d)  // entities
    // answers: Vector<PollAnswer>
    let vecConst = d.readUInt32()
    if (vecConst == TLConstructors.VECTOR) {
        let count = d.readInt32()
        for (_i in 0..Int64(count)) {
            skipPollAnswer(d)
        }
    }
    if ((flags & 16) != 0) { let _ = d.readInt32() }  // close_period (flags.4)
    if ((flags & 32) != 0) { let _ = d.readInt32() }  // close_date (flags.5)
}

func skipPollAnswer(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    // text: TextWithEntities  
    let _ = d.readUInt32()  // TextWithEntities constructor
    let _ = d.readString()  // text
    skipMessageEntitiesVector(d)  // entities
    let _ = d.readBytes()  // option (bytes)
}

func skipPollResults(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    if ((flags & 2) != 0) {
        // results: Vector<PollAnswerVoters>
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                let _ = d.readUInt32()  // constructor
                let _ = d.readInt32()   // flags
                let _ = d.readString()  // option
                let _ = d.readInt32()   // voters
            }
        }
    }
    if ((flags & 4) != 0) { let _ = d.readInt32() }  // total_voters
    if ((flags & 8) != 0) {
        // recent_voters: Vector<Peer>
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                let _ = PeerResponse.deserializeBoxed(d)
            }
        }
    }
    if ((flags & 16) != 0) { let _ = d.readString() }  // solution
    if ((flags & 16) != 0) {
        // solution_entities: Vector<MessageEntity>
        skipMessageEntitiesVector(d)
    }
}

func skipStoryItem(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x51e6ee4f) {
        // storyItemDeleted
        let _ = d.readInt32()  // id
        return
    }
    if (constructor == 0xb0edac3e) {
        // storyItemSkipped
        let flags = d.readInt32()
        let _ = d.readInt32()  // id
        let _ = d.readInt32()  // date
        let _ = d.readInt32()  // expire_date
        return
    }
    // storyItem - very complex, simplified skip
    let _ = d.readInt32()  // flags
    let _ = d.readInt32()  // id
    let _ = d.readInt32()  // date
    // ... too complex, bail out
}

/**
 * 跳过 ReplyMarkup
 */
func skipReplyMarkup(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0xa03e5b85) {
        // replyKeyboardHide
        let _ = d.readInt32()  // flags
        return
    }
    if (constructor == 0x86b40b08) {
        // replyKeyboardForceReply flags:# ... placeholder:flags.3?string
        let flags = d.readInt32()
        if ((flags & 8) != 0) { let _ = d.readString() }  // placeholder (flags.3)
        return
    }
    if (constructor == 0x85dd99d1) {
        // replyKeyboardMarkup flags:# ... rows:Vector<KeyboardButtonRow> placeholder:flags.3?string
        let flags = d.readInt32()
        skipKeyboardButtonRows(d)
        if ((flags & 8) != 0) { let _ = d.readString() }  // placeholder
        return
    }
    if (constructor == 0x48a30254) {
        // replyInlineMarkup rows:Vector<KeyboardButtonRow>
        skipKeyboardButtonRows(d)
        return
    }
}

func skipKeyboardButtonRows(d: TLDeserializer): Unit {
    let vecConst = d.readUInt32()
    if (vecConst == TLConstructors.VECTOR) {
        let count = d.readInt32()
        for (_i in 0..Int64(count)) {
            skipKeyboardButtonRow(d)
        }
    }
}

func skipKeyboardButtonRow(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    // buttons: Vector<KeyboardButton>
    let vecConst = d.readUInt32()
    if (vecConst == TLConstructors.VECTOR) {
        let count = d.readInt32()
        for (_i in 0..Int64(count)) {
            skipKeyboardButton(d)
        }
    }
}

func skipKeyboardButton(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    // keyboardButton#a2fa4880 text:string
    if (constructor == 0xa2fa4880) {
        let _ = d.readString()
        return
    }
    // keyboardButtonUrl#258aff05 text:string url:string
    if (constructor == 0x258aff05) {
        let _ = d.readString()
        let _ = d.readString()
        return
    }
    // keyboardButtonCallback#35bbdb6b flags:# requires_password:flags.0?true text:string data:bytes
    if (constructor == 0x35bbdb6b) {
        let _ = d.readInt32()  // flags
        let _ = d.readString()
        let _ = d.readBytes()
        return
    }
    // keyboardButtonRequestPhone#b16a6c29 text:string
    if (constructor == 0xb16a6c29) {
        let _ = d.readString()
        return
    }
    // keyboardButtonRequestGeoLocation#fc796b3f text:string
    if (constructor == 0xfc796b3f) {
        let _ = d.readString()
        return
    }
    // keyboardButtonSwitchInline#93b9fbb5 flags:# text:string query:string
    if (constructor == 0x93b9fbb5) {
        let _ = d.readInt32()
        let _ = d.readString()
        let _ = d.readString()
        return
    }
    // keyboardButtonGame#50f41ccf text:string
    if (constructor == 0x50f41ccf) {
        let _ = d.readString()
        return
    }
    // keyboardButtonBuy#afd93fbb text:string
    if (constructor == 0xafd93fbb) {
        let _ = d.readString()
        return
    }
    // keyboardButtonUrlAuth#10b78d29 flags:# text:string fwd_text:flags.0?string url:string button_id:int
    if (constructor == 0x10b78d29) {
        let flags = d.readInt32()
        let _ = d.readString()
        if ((flags & 1) != 0) { let _ = d.readString() }
        let _ = d.readString()
        let _ = d.readInt32()
        return
    }
    // keyboardButtonRequestPoll#bbc7515d flags:# quiz:flags.0?Bool text:string
    if (constructor == 0xbbc7515d) {
        let flags = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readBool() }
        let _ = d.readString()
        return
    }
    // 其他不常用的按钮类型 - 至少读一个 string（text）
    let _ = d.readString()
}

/**
 * Phase Q11: 解析 MessageEntity Vector 并捕获实体数据
 */
func parseMessageEntitiesCapture(d: TLDeserializer): ArrayList<TLTextEntity> {
    let result = ArrayList<TLTextEntity>()
    let vecConst = d.readUInt32()
    if (vecConst != TLConstructors.VECTOR) { return result }
    let count = d.readInt32()
    for (_i in 0..Int64(count)) {
        let entity = parseMessageEntityCapture(d)
        if (entity.entityType.size > 0) {
            result.add(entity)
        }
    }
    return result
}

/**
 * Phase Q11: 解析单个 MessageEntity 并返回 TLTextEntity
 */
func parseMessageEntityCapture(d: TLDeserializer): TLTextEntity {
    let entity = TLTextEntity()
    let constructor = d.readUInt32()
    
    // 简单类型: offset + length
    if (constructor == 0xbb92ba95) { entity.entityType = "unknown" }
    if (constructor == 0xfa04579d) { entity.entityType = "mention" }
    if (constructor == 0x6f635b0d) { entity.entityType = "hashtag" }
    if (constructor == 0x6cef8ac7) { entity.entityType = "botCommand" }
    if (constructor == 0x6ed02538) { entity.entityType = "url" }
    if (constructor == 0x64e475c2) { entity.entityType = "email" }
    if (constructor == 0xbd610bc9) { entity.entityType = "bold" }
    if (constructor == 0x826f8b60) { entity.entityType = "italic" }
    if (constructor == 0x28a20571) { entity.entityType = "code" }
    if (constructor == 0x9c4e7e8b) { entity.entityType = "cashtag" }
    if (constructor == 0x9b69e34b) { entity.entityType = "underline" }
    if (constructor == 0xbf0693d4) { entity.entityType = "strike" }
    if (constructor == 0x020df5d0) { entity.entityType = "blockquote" }
    if (constructor == 0x32ca960f) { entity.entityType = "bankCard" }
    if (constructor == 0xf1ccaaac) { entity.entityType = "spoiler" }
    
    if (entity.entityType.size > 0) {
        entity.offset = d.readInt32()
        entity.length = d.readInt32()
        return entity
    }
    
    // messageEntityPre: offset + length + language
    if (constructor == 0x73924be0) {
        entity.entityType = "pre"
        entity.offset = d.readInt32()
        entity.length = d.readInt32()
        entity.language = d.readString()
        return entity
    }
    
    // messageEntityTextUrl: offset + length + url
    if (constructor == 0x76a6d327) {
        entity.entityType = "textUrl"
        entity.offset = d.readInt32()
        entity.length = d.readInt32()
        entity.url = d.readString()
        return entity
    }
    
    // messageEntityMentionName: offset + length + user_id
    if (constructor == 0xdc7b1140) {
        entity.entityType = "mentionName"
        entity.offset = d.readInt32()
        entity.length = d.readInt32()
        entity.userId = d.readInt64()
        return entity
    }
    
    // messageEntityCustomEmoji: offset + length + document_id
    if (constructor == 0xc8cf05f8) {
        entity.entityType = "customEmoji"
        entity.offset = d.readInt32()
        entity.length = d.readInt32()
        entity.documentId = d.readInt64()
        return entity
    }
    
    // 未知类型: 读 offset + length 跳过
    entity.entityType = ""
    let _ = d.readInt32()
    let _ = d.readInt32()
    return entity
}

/**
 * 跳过 MessageEntity Vector
 */
func skipMessageEntitiesVector(d: TLDeserializer): Unit {
    let vecConst = d.readUInt32()
    if (vecConst != TLConstructors.VECTOR) { return }
    let count = d.readInt32()
    for (_i in 0..Int64(count)) {
        skipMessageEntity(d)
    }
}

func skipMessageEntity(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    // 大多数 MessageEntity 都有: offset:int length:int
    // 少数有额外字段
    
    // 简单类型：只有 offset + length
    if (constructor == 0xbb92ba95 || // messageEntityUnknown
        constructor == 0xfa04579d || // messageEntityMention
        constructor == 0x6f635b0d || // messageEntityHashtag
        constructor == 0x6cef8ac7 || // messageEntityBotCommand
        constructor == 0x6ed02538 || // messageEntityUrl
        constructor == 0x64e475c2 || // messageEntityEmail
        constructor == 0xbd610bc9 || // messageEntityBold
        constructor == 0x826f8b60 || // messageEntityItalic
        constructor == 0x28a20571 || // messageEntityCode
        constructor == 0x9c4e7e8b || // messageEntityCashtag
        constructor == 0x9b69e34b || // messageEntityUnderline
        constructor == 0xbf0693d4 || // messageEntityStrike
        constructor == 0x020df5d0 || // messageEntityBlockquote
        constructor == 0x32ca960f || // messageEntityBankCard
        constructor == 0xf1ccaaac) { // messageEntitySpoiler (正确构造器)
        let _ = d.readInt32()  // offset
        let _ = d.readInt32()  // length
        return
    }
    
    // messageEntityPre#73924be0 offset:int length:int language:string
    if (constructor == 0x73924be0) {
        let _ = d.readInt32()
        let _ = d.readInt32()
        let _ = d.readString()
        return
    }
    
    // messageEntityTextUrl#76a6d327 offset:int length:int url:string
    if (constructor == 0x76a6d327) {
        let _ = d.readInt32()
        let _ = d.readInt32()
        let _ = d.readString()
        return
    }
    
    // messageEntityMentionName#dc7b1140 offset:int length:int user_id:long
    if (constructor == 0xdc7b1140) {
        let _ = d.readInt32()
        let _ = d.readInt32()
        let _ = d.readInt64()
        return
    }
    
    // messageEntityCustomEmoji#c8cf05f8 offset:int length:int document_id:long
    if (constructor == 0xc8cf05f8) {
        let _ = d.readInt32()
        let _ = d.readInt32()
        let _ = d.readInt64()
        return
    }
    
    // 默认：尝试读 offset + length
    let _ = d.readInt32()
    let _ = d.readInt32()
}

/**
 * 跳过 MessageReplies
 */
func skipMessageReplies(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    let _ = d.readInt32()  // replies
    let _ = d.readInt32()  // replies_pts
    if ((flags & 2) != 0) {
        // recent_repliers: Vector<Peer>
        let vecConst = d.readUInt32()
        if (vecConst == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                let _ = PeerResponse.deserializeBoxed(d)
            }
        }
    }
    if ((flags & 1) != 0) { let _ = d.readInt64() }  // channel_id
    if ((flags & 4) != 0) { let _ = d.readInt32() }  // max_id
    if ((flags & 8) != 0) { let _ = d.readInt32() }  // read_max_id
}

/**
 * Phase Q11: 富文本实体
 * type: bold, italic, code, pre, textUrl, strike, underline, mention, hashtag, url, email, spoiler, blockquote, botCommand, customEmoji
 */
public class TLTextEntity {
    public var entityType: String = ""
    public var offset: Int32 = 0
    public var length: Int32 = 0
    public var url: String = ""        // for textUrl
    public var language: String = ""   // for pre
    public var userId: Int64 = 0       // for mentionName
    public var documentId: Int64 = 0   // for customEmoji
    
    public init() {}
}

/**
 * Phase Q8: 投票选项数据
 * 每个选项包含文本、option 标识、投票人数、是否被当前用户选中、是否为正确答案
 */
public class TLPollOption {
    public var text: String = ""
    public var optionBytes: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var voters: Int32 = 0
    public var chosen: Bool = false
    public var correct: Bool = false

    public init() {}
}

/**
 * TLReactionCount: 单个 Reaction 的解析数据
 * 
 * 对应 TL Schema: reactionCount#a3d1cb80
 * flags:# chosen_order:flags.0?int reaction:Reaction count:int
 */
public class TLReactionCount {
    public var emoji: String = ""
    public var count: Int32 = 0
    public var isChosen: Bool = false  // chosen_order 存在 = 当前用户已选中
    // recent_reactions 中的 peer IDs（用于显示谁回复了该 reaction）
    public var recentPeerIds: ArrayList<Int64> = ArrayList<Int64>()
    
    public init() {}
}

/**
 * 解析 MessageReactions（Phase H6: 从跳过改为解析）
 * 
 * TL Schema: messageReactions#a339f0b
 * flags:# min:flags.0?true can_see_list:flags.2?true reactions_as_tags:flags.3?true
 * results:Vector<ReactionCount> recent_reactions:flags.1?Vector<MessagePeerReaction>
 * top_reactors:flags.4?Vector<MessageReactor>
 */
func parseMessageReactions(d: TLDeserializer): ArrayList<TLReactionCount> {
    let result = ArrayList<TLReactionCount>()
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    // results: Vector<ReactionCount> — 解析！
    let vecConst = d.readUInt32()
    if (vecConst == TLConstructors.VECTOR) {
        let count = d.readInt32()
        for (_i in 0..Int64(count)) {
            let rc = parseReactionCount(d)
            // 只保留有效 emoji 的 reaction（跳过 reactionEmpty 和 reactionCustomEmoji）
            if (rc.emoji.size > 0) {
                result.add(rc)
            }
        }
    }
    // recent_reactions - flags bit 1（解析 peer ID 和 emoji，用于显示"谁回复了"）
    if ((flags & 2) != 0) {
        let vecConst2 = d.readUInt32()
        if (vecConst2 == TLConstructors.VECTOR) {
            let count2 = d.readInt32()
            for (_i in 0..Int64(count2)) {
                // 解析 MessagePeerReaction: flags peer_id date reaction
                let _ = d.readUInt32()  // constructor
                let _peerFlags = d.readInt32()
                let peer = PeerResponse.deserializeBoxed(d)  // peer_id
                let _ = d.readInt32()  // date
                let reactionEmoji = parseReaction(d)  // reaction
                // 将 peerId 添加到对应 emoji 的 TLReactionCount
                for (rc in result) {
                    if (rc.emoji == reactionEmoji) {
                        rc.recentPeerIds.add(peer.id)
                        break
                    }
                }
            }
        }
    }
    // top_reactors - flags bit 4 (Layer 214 新增，匹配 TelegramHarmony)（仍然跳过）
    if ((flags & 16) != 0) {
        let vecConst3 = d.readUInt32()
        if (vecConst3 == TLConstructors.VECTOR) {
            let count3 = d.readInt32()
            for (_i in 0..Int64(count3)) {
                skipMessageReactor(d)
            }
        }
    }
    return result
}

func skipMessageReactor(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    if ((flags & 8) != 0) { let _ = PeerResponse.deserializeBoxed(d) }  // peer_id - bit 3
    let _ = d.readInt32()  // count
}

/**
 * 解析 ReactionCount — 提取 emoji + count + isChosen
 * 
 * TL Schema: reactionCount#a3d1cb80
 * flags:# chosen_order:flags.0?int reaction:Reaction count:int
 */
func parseReactionCount(d: TLDeserializer): TLReactionCount {
    let rc = TLReactionCount()
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    rc.isChosen = (flags & 1) != 0  // chosen_order 存在 = 当前用户选中
    if ((flags & 1) != 0) { let _ = d.readInt32() }  // chosen_order value
    rc.emoji = parseReaction(d)  // reaction → emoji string
    rc.count = d.readInt32()  // count
    return rc
}

/**
 * 解析 Reaction — 返回 emoji 字符串
 * 
 * reactionEmpty#79f5d419 → ""
 * reactionEmoji#1b2286b8 emoticon:string → emoticon
 * reactionCustomEmoji#8935fc73 document_id:long → "[Custom]"
 * reactionPaid#523da4eb → "⭐"
 */
func parseReaction(d: TLDeserializer): String {
    let constructor = d.readUInt32()
    if (constructor == 0x79f5d419) {
        // reactionEmpty
        return ""
    }
    if (constructor == 0x1b2286b8) {
        // reactionEmoji emoticon:string
        return d.readString()
    }
    if (constructor == 0x8935fc73) {
        // reactionCustomEmoji document_id:long
        let _ = d.readInt64()
        return "[Custom]"
    }
    if (constructor == 0x523da4eb) {
        // reactionPaid (无额外字段)
        return "⭐"
    }
    // 未知 reaction 类型，安全跳过
    Hilog.info(0, "CjTelegram", "[TLDialogs] Unknown reaction constructor: ${constructor}")
    return ""
}

/**
 * 跳过 Reaction（用于 skipMessagePeerReaction 等不需要解析的场景）
 */
func skipReaction(d: TLDeserializer): Unit {
    let _ = parseReaction(d)
}

func skipMessagePeerReaction(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    let _ = PeerResponse.deserializeBoxed(d)  // peer_id
    let _ = d.readInt32()  // date
    skipReaction(d)  // reaction
}

/**
 * 跳过 FactCheck
 */
func skipFactCheck(d: TLDeserializer): Unit {
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    if ((flags & 1) != 0) {
        // text: TextWithEntities
        let _ = d.readUInt32()  // constructor
        let _ = d.readString()  // text
        skipMessageEntitiesVector(d)  // entities
    }
    let _ = d.readInt64()  // hash
}

// ==================== 会话列表响应 ====================

public class MessagesDialogsResponse {
    public var dialogs: ArrayList<TLDialog> = ArrayList<TLDialog>()
    public var messages: ArrayList<TLMessage> = ArrayList<TLMessage>()
    public var chats: ArrayList<ChatResponse> = ArrayList<ChatResponse>()
    public var users: ArrayList<UserResponse> = ArrayList<UserResponse>()
    public var count: Int32 = 0

    public static func deserialize(data: Array<Byte>): MessagesDialogsResponse {
        let r = MessagesDialogsResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()

        Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Constructor: ${constructor}")

        // messages.dialogsNotModified#f0e3e596
        if (constructor == 0xf0e3e596) {
            r.count = d.readInt32()
            Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Not modified, count=${r.count}")
            return r
        }

        // messages.dialogs#15ba6c40 or messages.dialogsSlice#71e094f3
        if (constructor == 0x71e094f3) {
            r.count = d.readInt32()
            Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Slice, count=${r.count}")
        }

        // dialogs vector
        let _ = d.readUInt32() // vector constructor
        let dialogsCount = d.readInt32()
        Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Parsing ${dialogsCount} dialogs...")
        var dialogsFailed = false
        for (_i in 0..Int64(dialogsCount)) {
            try {
                r.dialogs.add(TLDialog.deserializeBoxed(d))
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Error parsing dialog ${_i}: ${e}")
                dialogsFailed = true
                break
            }
        }

        // messages vector — 匹配 TelegramHarmony: break 后继续解析
        var messagesFailed = false
        if (!dialogsFailed) {
            let msgsVecId = d.readUInt32()
            let msgsCount = d.readInt32()
            Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Parsing ${msgsCount} messages...")
            for (_i in 0..Int64(msgsCount)) {
                try {
                    r.messages.add(TLMessage.deserializeBoxed(d))
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Error parsing message ${_i}: ${e}")
                    messagesFailed = true
                    break
                }
            }
        } else {
            messagesFailed = true
        }

        // 如果消息解析失败，尝试扫描恢复 chats/users vectors
        if (messagesFailed) {
            Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Messages failed, attempting scan recovery for chats/users...")
            scanRecoverChatsAndUsers(d, data, r.chats, r.users)
            return r
        }

        // chats vector
        var chatsFailed = false
        let chatsVecId = d.readUInt32()
        let chatsCount = d.readInt32()
        Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Parsing ${chatsCount} chats...")
        for (_i in 0..Int64(chatsCount)) {
            try {
                r.chats.add(ChatResponse.deserializeBoxed(d))
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Error parsing chat ${_i}: ${e}")
                chatsFailed = true
                break
            }
        }

        if (chatsFailed) {
            Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Chats failed, attempting scan recovery for users...")
            scanRecoverUsers(d, data, r.users)
            return r
        }

        // users vector
        let usersVecId = d.readUInt32()
        let usersCount = d.readInt32()
        Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Parsing ${usersCount} users...")
        for (_i in 0..Int64(usersCount)) {
            try {
                r.users.add(UserResponse.deserializeBoxed(d))
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Error parsing user ${_i}: ${e}")
                break
            }
        }

        Hilog.info(0, "CjTelegram", "[MessagesDialogsResponse] Parsing complete: ${r.dialogs.size} dialogs, ${r.messages.size} messages, ${r.chats.size} chats, ${r.users.size} users")
        return r
    }
}

func isKnownUserConstructor(ctor: UInt32): Bool {
    return ctor == 0xd3bc4b7a || ctor == 0x215c4438 || ctor == 0x20b1422 || ctor == 0x317a5722
}

func isKnownChatConstructor(ctor: UInt32): Bool {
    return ctor == 0x29562865 || ctor == 0x41cbf256 || ctor == 0x6592a1a7 ||
           ctor == 0xfe685355 || ctor == 0x1c32b11c || ctor == 0x17d493d5
}

/**
 * 扫描恢复：在数据中搜索 VECTOR 标记 (0x1cb5c415) 来找到 chats 和 users vectors
 * 策略：收集所有 vector 标记位置，从末尾向前扫描，通过 peek 第一个元素的 constructor
 * 来判断是 users 还是 chats vector，避免将消息内部的 vector 误认为 chats/users
 */
func scanRecoverChatsAndUsers(d: TLDeserializer, data: Array<Byte>,
    chatsList: ArrayList<ChatResponse>, usersList: ArrayList<UserResponse>): Unit {
    let vectorPositions = ArrayList<Int64>()
    var scanPos: Int64 = 0
    while (scanPos < Int64(data.size) - 12) {
        if (UInt8(data[scanPos]) == 0x15 && UInt8(data[scanPos + 1]) == 0xc4 &&
            UInt8(data[scanPos + 2]) == 0xb5 && UInt8(data[scanPos + 3]) == 0x1c) {
            vectorPositions.add(scanPos)
        }
        scanPos++
    }

    Hilog.info(0, "CjTelegram", "[ScanRecover] Found ${vectorPositions.size} vector markers, scanning backwards...")

    var foundUsers = false
    var foundChats = false

    var idx = vectorPositions.size - 1
    while (idx >= 0 && (!foundUsers || !foundChats)) {
        let pos = vectorPositions[idx]
        let count = (Int64(UInt8(data[pos + 4]))) |
                    (Int64(UInt8(data[pos + 5])) << 8) |
                    (Int64(UInt8(data[pos + 6])) << 16) |
                    (Int64(UInt8(data[pos + 7])) << 24)

        if (count > 0 && count < 500 && pos + 12 <= Int64(data.size)) {
            let firstCtor = UInt32(UInt8(data[pos + 8])) |
                           (UInt32(UInt8(data[pos + 9])) << 8) |
                           (UInt32(UInt8(data[pos + 10])) << 16) |
                           (UInt32(UInt8(data[pos + 11])) << 24)

            if (!foundUsers && isKnownUserConstructor(firstCtor)) {
                Hilog.info(0, "CjTelegram", "[ScanRecover] Users vector at pos ${pos}, count=${count}, ctor=${firstCtor}")
                d.setOffset(pos + 8)
                let tempUsers = ArrayList<UserResponse>()
                for (_i in 0..count) {
                    try {
                        tempUsers.add(UserResponse.deserializeBoxed(d))
                    } catch (e: Exception) {
                        Hilog.info(0, "CjTelegram", "[ScanRecover] User parse stopped at ${_i}: ${e}")
                        break
                    }
                }
                if (tempUsers.size > 0) {
                    for (u in tempUsers) { usersList.add(u) }
                    Hilog.info(0, "CjTelegram", "[ScanRecover] Recovered ${tempUsers.size} users")
                    foundUsers = true
                }
            } else if (!foundChats && isKnownChatConstructor(firstCtor)) {
                Hilog.info(0, "CjTelegram", "[ScanRecover] Chats vector at pos ${pos}, count=${count}, ctor=${firstCtor}")
                d.setOffset(pos + 8)
                let tempChats = ArrayList<ChatResponse>()
                for (_i in 0..count) {
                    try {
                        tempChats.add(ChatResponse.deserializeBoxed(d))
                    } catch (e: Exception) {
                        Hilog.info(0, "CjTelegram", "[ScanRecover] Chat parse stopped at ${_i}: ${e}")
                        break
                    }
                }
                if (tempChats.size > 0) {
                    for (c in tempChats) { chatsList.add(c) }
                    Hilog.info(0, "CjTelegram", "[ScanRecover] Recovered ${tempChats.size} chats")
                    foundChats = true
                }
            }
        }
        idx -= 1
    }

    Hilog.info(0, "CjTelegram", "[ScanRecover] Complete: ${chatsList.size} chats, ${usersList.size} users")
}

/**
 * 扫描恢复：仅恢复 users vector（从末尾向前扫描，通过 constructor 验证）
 */
func scanRecoverUsers(d: TLDeserializer, data: Array<Byte>, usersList: ArrayList<UserResponse>): Unit {
    let vectorPositions = ArrayList<Int64>()
    var scanPos: Int64 = 0
    while (scanPos < Int64(data.size) - 12) {
        if (UInt8(data[scanPos]) == 0x15 && UInt8(data[scanPos + 1]) == 0xc4 &&
            UInt8(data[scanPos + 2]) == 0xb5 && UInt8(data[scanPos + 3]) == 0x1c) {
            vectorPositions.add(scanPos)
        }
        scanPos++
    }

    var idx = vectorPositions.size - 1
    while (idx >= 0) {
        let pos = vectorPositions[idx]
        let count = (Int64(UInt8(data[pos + 4]))) |
                    (Int64(UInt8(data[pos + 5])) << 8) |
                    (Int64(UInt8(data[pos + 6])) << 16) |
                    (Int64(UInt8(data[pos + 7])) << 24)

        if (count > 0 && count < 500 && pos + 12 <= Int64(data.size)) {
            let firstCtor = UInt32(UInt8(data[pos + 8])) |
                           (UInt32(UInt8(data[pos + 9])) << 8) |
                           (UInt32(UInt8(data[pos + 10])) << 16) |
                           (UInt32(UInt8(data[pos + 11])) << 24)

            if (isKnownUserConstructor(firstCtor)) {
                Hilog.info(0, "CjTelegram", "[ScanRecover] Users vector at pos ${pos}, count=${count}")
                d.setOffset(pos + 8)
                let tempUsers = ArrayList<UserResponse>()
                for (_i in 0..count) {
                    try {
                        tempUsers.add(UserResponse.deserializeBoxed(d))
                    } catch (e: Exception) { break }
                }
                if (tempUsers.size > 0) {
                    for (u in tempUsers) { usersList.add(u) }
                    Hilog.info(0, "CjTelegram", "[ScanRecover] Recovered ${tempUsers.size} users")
                    return
                }
            }
        }
        idx -= 1
    }
    Hilog.info(0, "CjTelegram", "[ScanRecover] No users vector found")
}

// ==================== 消息历史响应 ====================

public class MessagesHistoryResponse {
    public var messages: ArrayList<TLMessage> = ArrayList<TLMessage>()
    public var chats: ArrayList<ChatResponse> = ArrayList<ChatResponse>()
    public var users: ArrayList<UserResponse> = ArrayList<UserResponse>()
    public var count: Int32 = 0
    public var pts: Int32 = 0

    public static func deserialize(data: Array<Byte>): MessagesHistoryResponse {
        let r = MessagesHistoryResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        var isChannelMessages = false

        Hilog.info(0, "CjTelegram", "[MessagesHistoryResponse] Constructor: ${constructor}")

        // messages.messagesNotModified#74535f21 - 没有新消息
        if (constructor == 0x74535f21) {
            r.count = d.readInt32()
            Hilog.info(0, "CjTelegram", "[MessagesHistoryResponse] Messages not modified, count=${r.count}")
            return r
        }

        // messages.messagesSlice#762b263d (Layer 214) - 有 search_flood 字段
        if (constructor == 0x762b263d) {
            let flags = d.readInt32()
            r.count = d.readInt32()
            if ((flags & 1) != 0) { let _ = d.readInt32() } // next_rate - bit 0
            if ((flags & 4) != 0) { let _ = d.readInt32() } // offset_id_offset - bit 2
            if ((flags & 8) != 0) { skipSearchPostsFlood(d) } // search_flood - bit 3
        }

        // messages.messagesSlice#5f206716 (另一版本，带 search_flood)
        if (constructor == 0x5f206716) {
            let flags = d.readInt32()
            r.count = d.readInt32()
            if ((flags & 1) != 0) { let _ = d.readInt32() } // next_rate - bit 0
            if ((flags & 4) != 0) { let _ = d.readInt32() } // offset_id_offset - bit 2
            if ((flags & 8) != 0) { skipSearchPostsFlood(d) } // search_flood - bit 3
        }

        // messages.messagesSlice#3a54685e (旧版本，无 search_flood)
        if (constructor == 0x3a54685e) {
            let flags = d.readInt32()
            r.count = d.readInt32()
            if ((flags & 1) != 0) { let _ = d.readInt32() } // next_rate - bit 0
            if ((flags & 4) != 0) { let _ = d.readInt32() } // offset_id_offset - bit 2
        }

        // messages.channelMessages#c776ba4e - 严格匹配 TelegramHarmony
        // 注意：字段顺序是 flags, pts, count, offset_id_offset!
        if (constructor == 0xc776ba4e) {
            isChannelMessages = true
            let flags = d.readInt32()
            r.pts = d.readInt32()  // pts 在 count 前面！
            r.count = d.readInt32()
            if ((flags & 4) != 0) { let _ = d.readInt32() } // offset_id_offset - bit 2
        }

        // messages vector
        var messagesFailed = false
        let msgsVecId = d.readUInt32()
        let msgsCount = d.readInt32()
        Hilog.info(0, "CjTelegram", "[MessagesHistoryResponse] Parsing ${msgsCount} messages...")
        for (_i in 0..Int64(msgsCount)) {
            try {
                r.messages.add(TLMessage.deserializeBoxed(d))
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[MessagesHistoryResponse] Error parsing message ${_i}: ${e}")
                messagesFailed = true
                break
            }
        }

        // 如果消息解析失败，尝试扫描恢复
        if (messagesFailed) {
            Hilog.info(0, "CjTelegram", "[MessagesHistoryResponse] Messages failed, attempting scan recovery...")
            scanRecoverChatsAndUsers(d, data, r.chats, r.users)
            return r
        }

        // channelMessages 有 topics 向量（必须跳过）
        if (isChannelMessages) {
            let topicsVecId = d.readUInt32()
            if (topicsVecId == TLConstructors.VECTOR) {
                let topicsCount = d.readInt32()
                Hilog.info(0, "CjTelegram", "[MessagesHistoryResponse] Skipping ${topicsCount} topics")
                for (_i in 0..Int64(topicsCount)) {
                    skipForumTopic(d)
                }
            }
        }

        // chats vector
        let chatsVecId = d.readUInt32()
        let chatsCount = d.readInt32()
        Hilog.info(0, "CjTelegram", "[MessagesHistoryResponse] Parsing ${chatsCount} chats...")
        for (_i in 0..Int64(chatsCount)) {
            try {
                r.chats.add(ChatResponse.deserializeBoxed(d))
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[MessagesHistoryResponse] Error parsing chat ${_i}: ${e}")
                break
            }
        }

        // users vector
        let usersVecId = d.readUInt32()
        let usersCount = d.readInt32()
        Hilog.info(0, "CjTelegram", "[MessagesHistoryResponse] Parsing ${usersCount} users...")
        for (_i in 0..Int64(usersCount)) {
            try {
                r.users.add(UserResponse.deserializeBoxed(d))
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[MessagesHistoryResponse] Error parsing user ${_i}: ${e}")
                break
            }
        }

        Hilog.info(0, "CjTelegram", "[MessagesHistoryResponse] Parsing complete: ${r.messages.size} msgs, ${r.chats.size} chats, ${r.users.size} users")
        return r
    }
}
