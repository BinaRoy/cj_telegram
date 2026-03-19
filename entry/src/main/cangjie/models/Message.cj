package ohos_app_cangjie_entry.models

import kit.ArkUI.*
import std.collection.ArrayList

/**
 * 消息数据模型（Phase A1 增强版）
 * 
 * 对应 TelegramHarmony 的 core/models/Message.ets
 * 
 * 纯数据类，不使用 @Observed（在后台线程创建，@Publish 会触发主线程检查异常）
 * UI 更新通过 ChatRoomViewModel 的 @Publish messages 整体替换驱动
 */
public class Message {
    // ==================== 基础字段 ====================
    public var id: Int64 = 0
    public var content: String = ""
    public var time: String = ""
    public var rawTimestamp: Int64 = 0
    public var isSent: Bool = false
    public var status: String = "sent"
    public var senderId: Int64 = 0
    public var senderName: String = ""
    
    // ==================== A1: 消息类型 ====================
    public var messageType: String = "text"
    public var mediaDescription: String = ""
    
    // ==================== A1: 回复相关 ====================
    public var replyToMsgId: Int64 = 0
    public var replyToText: String = ""
    public var replyToSenderName: String = ""
    
    // ==================== A1: 转发相关 ====================
    public var forwardFromName: String = ""
    
    // ==================== A1: 状态标记 ====================
    public var isEdited: Bool = false
    public var isPinned: Bool = false
    
    // ==================== A1: 频道信息 ====================
    public var views: Int64 = 0
    
    // ==================== 照片相关 ====================
    public var photoId: Int64 = 0
    public var photoAccessHash: Int64 = 0
    public var photoFileReference: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var photoDcId: Int32 = 0
    public var photoWidth: Int32 = 0
    public var photoHeight: Int32 = 0
    public var photoFileSize: Int32 = 0
    public var strippedThumb: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var photoLocalPath: String = ""
    
    // ==================== Phase H: 文档/视频/语音/文件元数据 ====================
    public var documentId: Int64 = 0
    public var documentAccessHash: Int64 = 0
    public var documentFileReference: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var documentDcId: Int32 = 0
    public var documentSize: Int64 = 0
    public var documentMimeType: String = ""
    public var documentFileName: String = ""
    public var videoDuration: Int32 = 0
    public var videoWidth: Int32 = 0
    public var videoHeight: Int32 = 0
    public var audioDuration: Int32 = 0
    public var audioTitle: String = ""
    public var audioPerformer: String = ""
    public var audioWaveform: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var stickerAlt: String = ""
    public var webPageUrl: String = ""
    public var webPageSiteName: String = ""
    public var webPageTitle: String = ""
    public var webPageDescription: String = ""
    public var webPagePhotoId: Int64 = 0
    public var webPagePhotoAccessHash: Int64 = 0
    public var webPagePhotoFileReference: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var webPagePhotoDcId: Int32 = 0
    public var webPagePhotoLocalPath: String = ""
    public var documentLocalPath: String = ""
    
    // ==================== Phase I6/Q11: 富文本实体 ====================
    public var textEntities: String = ""
    public var textEntityList: ArrayList<TextEntityData> = ArrayList<TextEntityData>()
    public var isFileDownloading: Bool = false
    
    // ==================== Phase P5-13: 位置消息 ====================
    
    public var locationLat: Float64 = 0.0
    public var locationLng: Float64 = 0.0
    public var isLiveLocation: Bool = false
    public var liveLocationPeriod: Int32 = 0
    
    // ==================== Phase Q8: 投票相关 ====================
    
    public var pollId: Int64 = 0
    public var pollQuestion: String = ""
    public var pollClosed: Bool = false
    public var pollQuiz: Bool = false
    public var pollMultipleChoice: Bool = false
    public var pollTotalVoters: Int32 = 0
    public var pollSolution: String = ""
    public var pollOptions: ArrayList<PollOptionData> = ArrayList<PollOptionData>()

    // ==================== Phase T3: 通话消息相关 ====================
    
    public var isCallMessage: Bool = false
    public var callDuration: Int32 = 0
    public var callReason: String = ""  // "missed", "hangup", "busy", "disconnect", ""
    
    // ==================== Phase P6-3: 消息分组显示 ====================
    
    // 分组位置标记（由 ChatRoomViewModel.computeGroupPositions 计算）
    public var isFirstInGroup: Bool = true     // 分组中第一条（显示头像/用户名）
    public var isLastInGroup: Bool = true      // 分组中最后一条（显示时间戳）
    public var isMiddleInGroup: Bool = false   // 中间消息（隐藏头像/时间）
    public var isSingleMessage: Bool = true    // 独立消息（前后都不同 sender）
    // 与前一条消息是否跨日期（用于日期分隔线）
    public var showDateSeparator: Bool = false
    public var dateSeparatorText: String = ""
    
    // ==================== Reactions 相关 ====================
    
    public var reactions: ArrayList<ReactionData> = ArrayList<ReactionData>()
}

/**
 * Phase Q8: PollOptionData — 投票选项的展示数据
 * 
 * 包含：
 * - text: 选项文字
 * - voters: 投票人数
 * - chosen: 当前用户是否已选该选项
 * - correct: 是否为正确答案（仅 quiz 模式）
 * - percentage: 投票百分比（0-100）
 */
/**
 * Phase Q11: 富文本实体数据
 * type: bold, italic, code, pre, textUrl, strike, underline, mention, hashtag, url, email, spoiler, blockquote
 */
public class TextEntityData {
    public var entityType: String = ""
    public var offset: Int32 = 0
    public var length: Int32 = 0
    public var url: String = ""
    
    public init() {}
}

public class PollOptionData {
    public var text: String = ""
    public var voters: Int32 = 0
    public var chosen: Bool = false
    public var correct: Bool = false
    public var percentage: Int32 = 0
    public var optionData: Array<Byte> = Array<Byte>(0, repeat: 0)

    public init() {}
}

/**
 * ReactionData：单个 Reaction 的展示数据
 * 
 * 对应 TelegramHarmony MessageReactions.ets 的 Reaction interface
 * 
 * 包含:
 * - emoji: 反应的 emoji 表情（如 "👍", "❤️"）
 * - count: 该反应的总数量
 * - isSelected: 当前用户是否选中了该反应
 */
public class ReactionData {
    public var emoji: String = ""
    public var count: Int64 = 0
    public var isSelected: Bool = false
    // 回复者的首字母缩写（如 "HY" 代表 "Hao Yuan"），空字符串表示无数据
    public var peerInitials: String = ""
    
    public init() {}
    
    public init(emoji!: String, count!: Int64, isSelected!: Bool) {
        this.emoji = emoji
        this.count = count
        this.isSelected = isSelected
    }
    
    public init(emoji!: String, count!: Int64, isSelected!: Bool, peerInitials!: String) {
        this.emoji = emoji
        this.count = count
        this.isSelected = isSelected
        this.peerInitials = peerInitials
    }
}

/**
 * MessageEntry：Message 的轻量包装，实现 ToString 接口
 * 用于 ChatRoomPage ForEach 的 key 生成
 */
public class MessageEntry <: ToString {
    public let message: Message

    public init(message: Message) {
        this.message = message
    }

    public func toString(): String {
        // 包含 reactions 信息以检测 reaction 变化（含 peerInitials 以检测回复者变化）
        var reactionsKey = ""
        for (r in this.message.reactions) {
            reactionsKey = reactionsKey + "${r.emoji}${r.count}${r.isSelected}${r.peerInitials}"
        }
        return "${this.message.id}_${this.message.content}_${this.message.status}_${this.message.isEdited}_${this.message.photoLocalPath}_${this.message.documentLocalPath}_${reactionsKey}_${this.message.isFirstInGroup}_${this.message.isLastInGroup}"
    }
}
