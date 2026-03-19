package ohos_app_cangjie_entry.models

import kit.ArkUI.*

/**
 * 聊天数据模型
 * 对应 iOS ChatListUI 的 Chat 数据结构
 * 
 * iOS 文件参考:
 * - submodules/ChatListUI/Sources/ChatListItem.swift
 * 
 * 纯数据类，不使用 @Observed（数据模型在后台线程创建，@Publish 会触发主线程检查异常）
 * UI 更新通过 ViewModel 层 @Publish chatList 整体替换驱动
 */
public class Chat {
    public var id: Int64 = 0
    public var name: String = ""
    public var lastMessage: String = ""
    public var time: String = ""
    public var unreadCount: Int64 = 0
    public var avatarText: String = ""
    public var avatarColor: Int64 = 0x317AFF
    public var isPinned: Bool = false
    public var isMuted: Bool = false
    public var isGroup: Bool = false
    public var peerType: String = "user"
    
    // ==================== Phase C: 频道/群组增强字段 ====================
    public var isChannel: Bool = false
    public var isMegagroup: Bool = false
    public var participantsCount: Int64 = 0
    public var username: String = ""
    public var lastMessageType: String = "text"
    public var lastMessageViews: Int64 = 0
    
    // ==================== Phase E: 聊天列表增强字段 ====================
    public var draftText: String = ""
    public var isOnline: Bool = false
    public var lastMessageOutgoing: Bool = false
    public var lastMessageRead: Bool = true
    public var lastMessageTimestamp: Int64 = 0

    // ==================== Phase L: 真实头像字段 ====================
    public var avatarLocalPath: String = ""
}

/**
 * Phase S3: 管理员成员数据模型
 */
public class AdminMemberData <: ToString {
    public var userId: Int64 = 0
    public var userAccessHash: Int64 = 0
    public var firstName: String = ""
    public var lastName: String = ""
    public var rank: String = ""
    public var adminFlags: Int32 = 0
    public var isCreator: Bool = false
    public var canEdit: Bool = false
    public var promotedBy: Int64 = 0
    public var date: Int32 = 0

    public func toString(): String {
        return "${this.userId}_${this.adminFlags}_${this.rank}"
    }

    public func getDisplayName(): String {
        if (this.lastName.size > 0) {
            return "${this.firstName} ${this.lastName}"
        }
        return this.firstName
    }

    public func getRoleLabel(): String {
        if (this.isCreator) { return "Owner" }
        if (this.rank.size > 0) { return this.rank }
        return "Admin"
    }

    public func hasPermission(bit: Int32): Bool {
        return (this.adminFlags & bit) != 0
    }
}

/**
 * Phase S1: 邀请链接数据模型
 * 存储从 messages.getExportedChatInvites 返回的链接信息
 */
public class InviteLinkData <: ToString {
    public var link: String = ""
    public var adminId: Int64 = 0
    public var date: Int32 = 0
    public var expireDate: Int32 = 0
    public var usageLimit: Int32 = 0
    public var usageCount: Int32 = 0
    public var isRevoked: Bool = false
    public var isPermanent: Bool = false
    public var title: String = ""

    public func toString(): String {
        return "${this.link}_${this.isRevoked}_${this.usageCount}"
    }
}

/**
 * ChatEntry：Chat 的轻量包装，实现 ToString 接口
 * 
 * 为什么需要？
 * - Chat 是纯数据类，不实现 ToString 接口
 * - ForEach 默认 keyGenerator（来自 arkui/custom_view.cj）：
 *     case realDataStr: ToString => idx.toString() + "_" + realDataStr.toString()
 *     case _ => idx.toString()    ← 不实现 ToString 时只用 index 作 key
 * - 只用 index 作 key → 数据变化但列表长度不变时 key 相同 → 组件复用不更新
 * 
 * ChatEntry 实现 ToString，toString() 包含会变化的字段（id, unreadCount, lastMessage, time），
 * 使 ForEach 在数据变化时生成不同的 key → 销毁旧组件 → 创建新组件 → UI 正确更新
 */
public class ChatEntry <: ToString {
    public let chat: Chat

    public init(chat: Chat) {
        this.chat = chat
    }

    public func toString(): String {
        return "${this.chat.id}_${this.chat.unreadCount}_${this.chat.lastMessage}_${this.chat.time}_${this.chat.isPinned}_${this.chat.isMuted}_${this.chat.draftText}_${this.chat.avatarLocalPath}"
    }
}
